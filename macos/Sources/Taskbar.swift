// The pond's taskbar for macOS, after extension/taskbar.js: a pill floating at the bottom of the main
// display with the pinned and running apps, then the fish button.
//
//   pinned and running apps | fish
//
// Click an app to open it or bring it forward, click it again to hide it, middle-click for a new
// window, right-click for its menu. Drag an app sideways to move it: pinned apps among the pinned,
// running ones among the rest. An open app has a dot under it; for the app in front the dot is drawn
// out into a line and light comes up from the foot of its button. The fish button opens the pond's
// menu, and a right click on it the settings.
//
// Where a window reaches into its place the bar slides away, and comes back while the pointer rests
// on the bottom edge of the screen; the settings can have it hide always or never. Control and 1 to 9
// open the pinned apps, and the app's icon hops on the bar, or leaps out of the foot of the screen
// while the bar is out of view (Leap.swift). While the bar is on, the Dock is kept out of the way.

import AppKit

private final class BarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class Taskbar: NSObject, NSMenuDelegate {
    private static let padding: CGFloat = 6, spacing: CGFloat = 8, foot: CGFloat = 8
    private static let margin: CGFloat = 24        // room around the pill for its shadow
    private static let iconSize: CGFloat = 24

    private let settings = Settings.shared
    private let statusMenu: StatusMenu
    private var panel: BarPanel?
    private let pill = NSView()
    private let glass = NSVisualEffectView()
    private var buttons: [TaskButton] = []
    private var entries: [String: Entry] = [:]
    private var fish: TaskButton?
    private var hotkeys: Hotkeys?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var tip: NSPanel?
    private var tipTimer: Timer?

    // Hiding.
    private var shown = true
    private var edgeSince: CFTimeInterval?
    private var leftSince: CFTimeInterval?
    private var revealed = false
    private var menuOpen = false
    private var draggingButton: TaskButton?
    private var dragStart: CGFloat = 0

    private struct Entry {
        let id: String
        let url: URL?
        var app: NSRunningApplication?
        let pinned: Bool
        var name: String { app?.localizedName ?? url.map { FileManager.default.displayName(atPath: $0.path) }?
            .replacingOccurrences(of: ".app", with: "") ?? id }
        var icon: NSImage? {
            app?.icon ?? url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
    }

    init(statusMenu: StatusMenu) {
        self.statusMenu = statusMenu
        super.init()
        NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in
            self?.update()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.place(animated: false) }
        // If the app stopped without putting the Dock back, the Dock comes back now.
        if !settings.taskbar { DockHider.restore() }
        update()
    }

    var isOn: Bool { panel != nil }

    private var starting = false

    private func update() {
        // Starting writes the pinned apps, which comes back here as a settings change.
        guard !starting else { return }
        if settings.taskbar && panel == nil { start() }
        else if !settings.taskbar && panel != nil { stop() }
        guard panel != nil else { return }
        if settings.taskbarLeap && hotkeys == nil {
            hotkeys = Hotkeys { [weak self] number in self?.shortcut(number) }
        } else if !settings.taskbarLeap, let hotkeys {
            hotkeys.stop()
            self.hotkeys = nil
        }
        rebuild()
    }

    // MARK: Starting and stopping

    private func start() {
        starting = true
        defer { starting = false }
        if settings.pinned == nil { settings.pinned = DockHider.dockApps() }
        let panel = BarPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        // Just above the Dock, should it ever come up.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.title = "Fish Pond Wallpaper Taskbar"

        let content = NSView()
        content.wantsLayer = true
        panel.contentView = content

        // Keep the blur clipped to the capsule without clipping its cast shadow.
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 28
        glass.layer?.masksToBounds = true
        content.addSubview(glass)

        pill.wantsLayer = true
        pill.layer?.backgroundColor = Ink.bar
        pill.layer?.borderColor = Ink.barEdge
        pill.layer?.borderWidth = 1
        pill.layer?.cornerRadius = 28
        pill.layer?.shadowColor = Ink.barShadow
        pill.layer?.shadowOpacity = 1
        pill.layer?.shadowRadius = 18
        pill.layer?.shadowOffset = CGSize(width: 0, height: -7)
        content.addSubview(pill)

        let fish = TaskButton(id: "fish", name: "Fish Pond Wallpaper", image: Taskbar.fishImage(), iconSize: 20)
        fish.onClick = { [weak self] which in
            guard let self, let fish = self.fish else { return }
            if which == 3 { self.statusMenu.openSettings() } else { self.openPondMenu(from: fish) }
        }
        fish.onHover = { [weak self] button, on in self?.hover(button, on) }
        pill.addSubview(fish)
        self.fish = fish

        self.panel = panel
        DockHider.hide()

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.rebuild() })
        }
        timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.watch() }
        RunLoop.main.add(timer!, forMode: .common)

        rebuild()
        place(animated: false)
        panel.orderFrontRegardless()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers.removeAll()
        hotkeys?.stop()
        hotkeys = nil
        hideTip()
        buttons.forEach { $0.removeFromSuperview() }
        buttons.removeAll()
        fish?.removeFromSuperview()
        fish = nil
        glass.removeFromSuperview()
        pill.removeFromSuperview()
        panel?.orderOut(nil)
        panel = nil
        DockHider.restore()
    }

    // MARK: The apps

    private func currentEntries() -> [Entry] {
        let own = Bundle.main.bundleIdentifier
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != own && !$0.isTerminated
        }
        func key(_ app: NSRunningApplication) -> String { app.bundleIdentifier ?? "pid-\(app.processIdentifier)" }
        var byKey: [String: NSRunningApplication] = [:]
        for app in running where byKey[key(app)] == nil { byKey[key(app)] = app }

        let pinnedIDs = settings.pinned ?? []
        var result: [Entry] = pinnedIDs.compactMap { id in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            guard url != nil || byKey[id] != nil else { return nil }
            return Entry(id: id, url: url ?? byKey[id]?.bundleURL, app: byKey[id], pinned: true)
        }
        let order = settings.runningOrder
        let others = running.map(key).filter { !pinnedIDs.contains($0) }
        var seen = Set<String>()
        let sorted = others.filter { seen.insert($0).inserted }.sorted { a, b in
            (order.firstIndex(of: a) ?? Int.max) < (order.firstIndex(of: b) ?? Int.max)
        }
        result += sorted.map { Entry(id: $0, url: byKey[$0]?.bundleURL, app: byKey[$0], pinned: false) }
        return result
    }

    private func rebuild() {
        guard panel != nil else { return }
        let list = currentEntries()
        entries = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        var old = Dictionary(uniqueKeysWithValues: buttons.map { ($0.id, $0) })
        var fresh: [TaskButton] = []
        for entry in list {
            if let button = old.removeValue(forKey: entry.id) {
                button.name = entry.name
                fresh.append(button)
                continue
            }
            let button = TaskButton(id: entry.id, name: entry.name, image: entry.icon, iconSize: Taskbar.iconSize)
            button.onClick = { [weak self, weak button] which in
                guard let self, let button else { return }
                self.click(button, which)
            }
            button.onHover = { [weak self] button, on in self?.hover(button, on) }
            button.onDrag = { [weak self] button, dx in self?.drag(button, dx) }
            button.onDrop = { [weak self] button in self?.drop(button) }
            pill.addSubview(button)
            fresh.append(button)
        }
        old.values.forEach { $0.removeFromSuperview() }
        buttons = fresh
        buttons.forEach { $0.canDrag = settings.taskbarReorder }
        syncStates(animated: true)
        place(animated: true)
    }

    private func syncStates(animated: Bool) {
        let front = NSWorkspace.shared.frontmostApplication
        for button in buttons {
            guard let app = entries[button.id]?.app, !app.isTerminated else {
                button.setState(.closed, animated: animated)
                continue
            }
            let inFront = app == front && !app.isHidden
            button.setState(inFront ? .front : .open, animated: animated)
        }
    }

    // MARK: Placing the bar

    private var screen: NSScreen? { NSScreen.screens.first }

    private var pillSize: NSSize {
        let count = CGFloat(buttons.count + 1)
        let width = Taskbar.padding * 2 + count * TaskButton.size.width + (count - 1) * Taskbar.spacing
        return NSSize(width: width, height: Taskbar.padding * 2 + TaskButton.size.height)
    }

    /// Lays the buttons out in the pill and puts the bar at the foot of the main display.
    private func place(animated: Bool) {
        guard let panel, let screen else { return }
        let size = pillSize
        let m = Taskbar.margin
        let frame = NSRect(x: screen.frame.midX - size.width / 2 - m,
                           y: shown ? screen.frame.minY + Taskbar.foot - m : screen.frame.minY - size.height - m - 4,
                           width: size.width + 2 * m, height: size.height + 2 * m)
        panel.setFrame(frame, display: true, animate: false)
        panel.alphaValue = shown ? 1 : 0
        pill.frame = NSRect(x: m, y: m, width: size.width, height: size.height)
        glass.frame = pill.frame
        layoutButtons(animated: animated, except: draggingButton)
    }

    private func slot(_ index: Int) -> CGFloat {
        Taskbar.padding + CGFloat(index) * (TaskButton.size.width + Taskbar.spacing)
    }

    private func layoutButtons(animated: Bool, except held: TaskButton?) {
        let all = buttons + [fish].compactMap { $0 }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.14 : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (index, button) in all.enumerated() where button !== held {
                let origin = NSPoint(x: slot(index), y: Taskbar.padding)
                if animated && button.frame.origin != .zero {
                    button.animator().setFrameOrigin(origin)
                } else {
                    button.setFrameOrigin(origin)
                }
            }
        }
    }

    // MARK: Clicks

    private func click(_ button: TaskButton, _ which: Int) {
        guard let entry = entries[button.id] else { return }
        hideTip()
        switch which {
        case 1: activate(entry)
        case 2: newWindow(entry)
        default: showMenu(for: entry, from: button)
        }
    }

    private func open(_ url: URL?) {
        guard let url else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    /// Like the Dock: open it, bring it forward (opening a window if it has none), or hide it if it is
    /// already in front.
    private func activate(_ entry: Entry) {
        guard let app = entry.app, !app.isTerminated else { open(entry.url); return }
        if app == NSWorkspace.shared.frontmostApplication && !app.isHidden {
            app.hide()
        } else {
            app.unhide()
            open(entry.url ?? app.bundleURL)
        }
    }

    private func newWindow(_ entry: Entry) {
        guard let app = entry.app, !app.isTerminated else { open(entry.url); return }
        if !Windows.newWindow(app) {
            Windows.askOnce()
            open(entry.url ?? app.bundleURL)
        }
    }

    private func showMenu(for entry: Entry, from button: TaskButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.appearance = NSAppearance(named: .darkAqua)
        menu.delegate = self

        let windows = entry.app.map(Windows.list) ?? []
        let head = NSMenuItem()
        let title = NSMutableAttributedString(string: entry.name, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        if entry.app != nil && Windows.allowed {
            title.append(NSAttributedString(string: "   \(windows.count) window\(windows.count == 1 ? "" : "s")",
                                            attributes: [.font: NSFont.systemFont(ofSize: 11),
                                                         .foregroundColor: NSColor.secondaryLabelColor]))
        }
        head.attributedTitle = title
        head.isEnabled = false
        menu.addItem(head)

        if let app = entry.app {
            if Windows.allowed {
                for window in windows {
                    let item = action(window.minimized ? "\(window.title)  (minimized)" : window.title) {
                        Windows.raise(window, of: app)
                    }
                    item.state = window.main ? .on : .off
                    menu.addItem(item)
                }
            } else {
                menu.addItem(action("Show Its Windows…") {
                    Windows.askOnce()
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                })
            }
        }
        menu.addItem(.separator())
        menu.addItem(action("New Window") { [weak self] in self?.newWindow(entry) })
        if let app = entry.app {
            menu.addItem(action(app.isHidden ? "Show" : "Hide") {
                if app.isHidden { app.unhide(); app.activate() } else { app.hide() }
            })
        }
        menu.addItem(action(entry.pinned ? "Unpin from Taskbar" : "Pin to Taskbar") { [weak self] in
            guard let self else { return }
            var pinned = self.settings.pinned ?? []
            if entry.pinned { pinned.removeAll { $0 == entry.id } } else if !pinned.contains(entry.id) { pinned.append(entry.id) }
            self.settings.pinned = pinned
        })
        if let app = entry.app {
            menu.addItem(.separator())
            let quit = action("Quit") { app.terminate() }
            quit.attributedTitle = NSAttributedString(string: "Quit", attributes: [.foregroundColor: Ink.quit,
                                                                                    .font: NSFont.menuFont(ofSize: 0)])
            menu.addItem(quit)
        }
        button.forceLit = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 10), in: button)
        button.forceLit = false
    }

    private func action(_ title: String, _ body: @escaping () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: "")
        let target = MenuAction(body)
        item.target = target
        item.representedObject = target   // keeps it alive as long as the item
        return item
    }

    private func openPondMenu(from fish: TaskButton) {
        hideTip()
        fish.setGlow(true)
        statusMenu.popUp(from: fish, at: NSPoint(x: 0, y: fish.bounds.height + 10)) { [weak fish] in fish?.setGlow(false) }
    }

    func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
    func menuDidClose(_ menu: NSMenu) { menuOpen = false }

    // MARK: Dragging

    private func group(of button: TaskButton) -> [TaskButton] {
        let pinned = entries[button.id]?.pinned ?? false
        return buttons.filter { (entries[$0.id]?.pinned ?? false) == pinned }
    }

    private func drag(_ button: TaskButton, _ dx: CGFloat) {
        if draggingButton !== button {
            draggingButton = button
            dragStart = button.frame.minX
            hideTip()
        }
        let peers = group(of: button)
        guard let first = peers.first.flatMap({ buttons.firstIndex(of: $0) }),
              let last = peers.last.flatMap({ buttons.firstIndex(of: $0) }) else { return }
        let x = min(max(dragStart + dx, slot(first)), slot(last))
        button.setFrameOrigin(NSPoint(x: x, y: Taskbar.padding))
        // The slot under the button's middle is where it goes; the others shift to make room.
        let target = min(max(Int(((x - Taskbar.padding) / (TaskButton.size.width + Taskbar.spacing)).rounded()), first), last)
        if let now = buttons.firstIndex(of: button), now != target {
            buttons.remove(at: now)
            buttons.insert(button, at: target)
            layoutButtons(animated: true, except: button)
        }
    }

    private func drop(_ button: TaskButton) {
        draggingButton = nil
        layoutButtons(animated: true, except: nil)
        let pinned = buttons.filter { entries[$0.id]?.pinned ?? false }.map(\.id)
        let others = buttons.filter { !(entries[$0.id]?.pinned ?? false) }.map(\.id)
        if entries[button.id]?.pinned ?? false {
            settings.pinned = pinned
        } else {
            settings.runningOrder = others
        }
    }

    // MARK: Tips

    private func hover(_ button: TaskButton, _ on: Bool) {
        tipTimer?.invalidate()
        if !on || draggingButton != nil { hideTip(); return }
        tipTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self, weak button] _ in
            guard let self, let button, self.shown else { return }
            self.showTip(button.tip, over: button)
        }
    }

    private func showTip(_ text: String, over button: TaskButton) {
        hideTip()
        guard let window = button.window else { return }
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12)
        label.textColor = Ink.text
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 22, height: label.frame.height + 10)
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let frame = NSRect(x: anchor.midX - size.width / 2, y: anchor.maxY + 14, width: size.width, height: size.height)
        let tip = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        tip.isOpaque = false
        tip.backgroundColor = .clear
        tip.ignoresMouseEvents = true
        tip.level = .statusBar
        tip.hasShadow = false
        let back = NSView(frame: NSRect(origin: .zero, size: size))
        back.wantsLayer = true
        back.layer?.backgroundColor = Ink.rgb(10, 51, 44, 0.94)
        back.layer?.borderColor = Ink.rgb(164, 232, 203, 0.33)
        back.layer?.borderWidth = 1
        back.layer?.cornerRadius = size.height / 2
        label.frame.origin = NSPoint(x: 11, y: 5)
        back.addSubview(label)
        tip.contentView = back
        tip.orderFrontRegardless()
        self.tip = tip
    }

    private func hideTip() {
        tipTimer?.invalidate()
        tip?.orderOut(nil)
        tip = nil
    }

    // MARK: Hiding under windows

    /// Ten times a second: is a window in the bar's place, and is the pointer asking for the bar?
    private func watch() {
        guard let panel, let screen else { return }
        syncStates(animated: true)
        let now = CACurrentMediaTime()
        let mode = settings.taskbarHide
        let size = pillSize
        let place = NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.minY + Taskbar.foot,
                           width: size.width, height: size.height)

        // The pointer resting on the foot of the screen brings the bar up; leaving it lets it go.
        let pointer = NSEvent.mouseLocation
        let atEdge = pointer.y <= screen.frame.minY + 1 && pointer.x >= screen.frame.minX && pointer.x <= screen.frame.maxX
        if atEdge {
            if edgeSince == nil { edgeSince = now }
            if now - (edgeSince ?? now) >= 0.09 { revealed = true }
        } else {
            edgeSince = nil
        }
        if revealed {
            if place.insetBy(dx: -12, dy: -12).contains(pointer) || atEdge {
                leftSince = nil
            } else {
                if leftSince == nil { leftSince = now }
                if now - (leftSince ?? now) >= 0.35 { revealed = false; leftSince = nil }
            }
        }

        let covered: Bool
        switch mode {
        case "always": covered = true
        case "never": covered = false
        default: covered = windowIn(place, screen: screen, panel: panel)
        }
        let switching = settings.taskbarWithSwitcher && switcherShowing(screen: screen)
        let show = !covered || revealed || menuOpen || draggingButton != nil || switching
        if show != shown { slide(show) }
    }

    /// Whether the ⌘Tab switcher is up. macOS doesn't say, but while it is, the Dock lays an invisible
    /// window over the whole display and Command is held. The Dock's window alone also means the
    /// desktop is revealed or Mission Control is open; with Command up it is the switcher closing.
    private func switcherShowing(screen: NSScreen) -> Bool {
        guard NSEvent.modifierFlags.contains(.command) else { return false }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        return list.contains { info in
            guard info[kCGWindowOwnerName as String] as? String == "Dock",
                  (info[kCGWindowLayer as String] as? Int) == Int(CGWindowLevelForKey(.dockWindow)),
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return false }
            return rect.size == screen.frame.size
        }
    }

    private func windowIn(_ place: NSRect, screen: NSScreen, panel: NSPanel) -> Bool {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let spot = CGRect(x: place.minX, y: top - place.maxY, width: place.width, height: place.height)
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return false }
        let own = ProcessInfo.processInfo.processIdentifier
        return list.contains { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != own,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return false }
            return rect.intersects(spot)
        }
    }

    private func slide(_ show: Bool) {
        guard let panel, let screen else { return }
        shown = show
        if !show { hideTip() }
        let size = pillSize, m = Taskbar.margin
        let y = show ? screen.frame.minY + Taskbar.foot - m : screen.frame.minY - size.height - m - 4
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: show ? .easeOut : .easeIn)
            // A window's frame animates as a whole; its origin alone doesn't.
            panel.animator().setFrame(NSRect(origin: NSPoint(x: panel.frame.minX, y: y), size: panel.frame.size),
                                      display: true)
            panel.animator().alphaValue = show ? 1 : 0
        }
    }

    // MARK: Shortcuts and the leap

    private func shortcut(_ number: Int) {
        let pinned = buttons.filter { entries[$0.id]?.pinned ?? false }
        guard number <= pinned.count, let entry = entries[pinned[number - 1].id] else { return }
        let button = pinned[number - 1]
        if let app = entry.app, !app.isTerminated {
            app.unhide()
            open(entry.url ?? app.bundleURL)
        } else {
            open(entry.url)
        }
        if shown {
            button.hop()
        } else if let screen, let window = button.window, let icon = entry.icon {
            let x = window.convertToScreen(button.convert(button.bounds, to: nil)).midX
            Leap.run(icon: icon, x: x, screen: screen,
                     foot: Taskbar.foot + Taskbar.padding + (TaskButton.size.height - 32) / 2)
        }
    }

    // MARK: The fish

    private static func fishImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "bar-pond", withExtension: "svg"), let image = NSImage(contentsOf: url) {
            return image
        }
        let symbol = NSImage(systemSymbolName: "fish", accessibilityDescription: "Fish Pond Wallpaper")?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .regular)
                .applying(.init(paletteColors: [NSColor(srgbRed: 0xdf / 255, green: 0xf9 / 255, blue: 0xed / 255, alpha: 1)])))
        return symbol
    }
}

private final class MenuAction: NSObject {
    let body: () -> Void
    init(_ body: @escaping () -> Void) { self.body = body }
    @objc func run() { body() }
}
