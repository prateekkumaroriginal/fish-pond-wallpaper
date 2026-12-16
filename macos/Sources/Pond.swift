// Keeps one pond on each display while the settings and the power allow it, pauses them while they
// can't be seen, and keeps the pages in step with the settings. The macOS stand-in for
// extension/extension.js.

import AppKit

final class Pond {
    static let changed = Notification.Name("KoiPondStateChanged")

    let settings = Settings.shared
    let power = Power()
    private let pointer = Pointer()
    private let pages: [String: URL]
    private var shownScene = ""
    private(set) var windows: [PondWindow] = []
    private var locked = false
    private var asleep = false
    private var away = false
    private var coverTimer: Timer?

    init(pages: [String: URL]) {
        self.pages = pages
        pointer.ponds = { [weak self] in self?.windows ?? [] }

        let center = NotificationCenter.default
        center.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in self?.update() }
        center.addObserver(forName: Power.changed, object: nil, queue: .main) { [weak self] _ in self?.update() }
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.rebuild()
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) {
            [weak self] _ in self?.asleep = true; self?.sendState()
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) {
            [weak self] _ in self?.asleep = false; self?.sendState()
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) {
            [weak self] _ in self?.away = true; self?.sendState()
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) {
            [weak self] _ in self?.away = false; self?.sendState()
        }

        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) {
            [weak self] _ in self?.locked = true; self?.sendState()
        }
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) {
            [weak self] _ in self?.locked = false; self?.sendState()
        }

        update()

        if PondWindow.debug {
            Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                for pond in self?.windows ?? [] {
                    pond.report { print("koi-pond: display \(pond.displayID) occluded \(pond.isOccluded) \($0)") }
                }
            }
        }
    }

    /// Why the pond isn't running, for the menu; nil while it is.
    var stoppedBecause: String? {
        if !settings.enabled { return nil }
        return power.reasonToStop(settings)
    }

    var running: Bool { !windows.isEmpty }

    /// The pond the menu reports on: the one on the main display.
    var main: PondWindow? {
        windows.first { $0.displayID == NSScreen.main?.displayID } ?? windows.first
    }

    func feed() {
        // Feeding every display's pond at once is what one click on "Feed koi" should look like.
        windows.forEach { $0.feed() }
    }

    func comet() {
        windows.forEach { $0.comet() }
    }

    // MARK: Starting and stopping

    private func update() {
        let shouldRun = settings.enabled && power.reasonToStop(settings) == nil
        if shouldRun && (wantedScreens().map(\.displayID) != windows.map(\.displayID) || shownScene != settings.scene) {
            rebuild()
        } else if !shouldRun && running {
            tearDown()
        } else {
            sendState()
        }
        NotificationCenter.default.post(name: Pond.changed, object: self)
    }

    private func wantedScreens() -> [NSScreen] {
        let screens = NSScreen.screens
        if settings.allDisplays { return screens }
        return Array(screens.prefix(1))
    }

    private func rebuild() {
        tearDown()
        guard settings.enabled && power.reasonToStop(settings) == nil else { return }
        shownScene = settings.scene
        guard let pageURL = pages[shownScene] else { return }
        for screen in wantedScreens() {
            let pond = PondWindow(screen: screen, pageURL: pageURL)
            pond.onOcclusion = { [weak self] in self?.sendState() }
            pond.onLoad = { [weak self] in self?.sendState(force: true) }
            pond.onReady = { [weak self] in self?.sendState() }
            pond.onSettings = { [weak self] in self?.fromPage($0) }
            pond.show()
            windows.append(pond)
        }
        pointer.start()
        coverTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.checkCovered() }
        NotificationCenter.default.post(name: Pond.changed, object: self)
    }

    private func tearDown() {
        coverTimer?.invalidate()
        coverTimer = nil
        pointer.stop()
        windows.forEach { $0.close() }
        windows.removeAll()
    }

    /// macOS rarely counts a desktop-level window as occluded, so, as the GNOME extension pauses
    /// under a maximized window, this pauses a display that one app window covers whole: a zoomed or
    /// full-screen window, or one dragged to fill the screen.
    private func checkCovered() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return }
        let rects: [CGRect] = list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) >= 0.99,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        var changed = false
        for pond in windows {
            // The whole display, in window-list coordinates. The menu bar lets the pond show through
            // and the Dock leaves it showing around its sides, so a window has to cover those too.
            let area = pond.screen.frame
            let spot = CGRect(x: area.minX, y: top - area.maxY, width: area.width, height: area.height).insetBy(dx: 2, dy: 2)
            let covered = rects.contains { $0.contains(spot) }
            if covered != pond.covered { pond.covered = covered; changed = true }
        }
        if changed { sendState() }
    }

    // MARK: Keeping the pages in step

    private func sendState(force: Bool = false) {
        let fps = power.fps(settings)
        for pond in windows {
            // A pond covered before its first frame still draws that frame, so it has water to show.
            let pause = locked || asleep || away || (settings.pauseWhenCovered && pond.isReady && pond.isOccluded)
            pond.apply(pause: pause, fps: fps, settings: settings, force: force)
        }
    }

    /// A change made on the page itself, to be remembered and shown on the other displays.
    private func fromPage(_ info: [String: Any]) {
        let follow = info["follow"] as? Bool ?? settings.followClock
        let lapse = info["lapse"] as? Bool ?? settings.timelapse
        if follow != settings.followClock { settings.followClock = follow }
        if lapse != settings.timelapse { settings.timelapse = lapse }
        if let rain = info["rain"] as? Bool, rain != settings.rain { settings.rain = rain }
        if let sound = info["sound"] as? Bool, sound != settings.sound { settings.sound = sound }
        if let hour = (info["hour"] as? NSNumber)?.doubleValue, abs(hour - settings.hour) > 0.004 {
            settings.hour = hour
        }
    }
}
