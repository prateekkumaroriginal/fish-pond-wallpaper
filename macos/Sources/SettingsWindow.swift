// The settings window: the pond's power settings, the displays it covers, and opening at login.
// The macOS stand-in for the Pond and Power pages of extension/prefs.js.

import AppKit
import ServiceManagement

final class SettingsWindow: NSObject, NSWindowDelegate {
    private let pond: Pond
    private let window: NSWindow
    private var controls: [() -> Void] = []

    init(pond: Pond) {
        self.pond = pond
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 10),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Fish Pond Wallpaper Settings"
        window.isReleasedWhenClosed = false
        super.init()
        window.delegate = self

        let s = pond.settings
        let rates = [60, 30, 15]
        let stack = SettingsStack(views: [
            heading("Pond", symbol: "fish"),
            check("Show the wallpaper", { s.enabled }, { s.enabled = $0 }),
            row(label("Wallpaper"), popup(Scene.allCases.map(\.title),
                                          { Scene.allCases.firstIndex(of: s.current) ?? 0 },
                                          { s.scene = Scene.allCases[$0].rawValue })),
            check("Cover every display", { s.allDisplays }, { s.allDisplays = $0 }),
            check("Open at login", { SMAppService.mainApp.status == .enabled }, { on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    NSAlert(error: error).runModal()
                }
            }),
            heading("Lock screen", symbol: "lock"),
            check("Lock screen follows the wallpaper", { s.lockScreenFollows }, { s.lockScreenFollows = $0 }),
            note("The lock screen plays only Apple’s aerials, so the scene’s video (from ~/Library/Application Support/Fish Pond Wallpaper/Lock Videos) takes the place of the Tahoe Day aerial, which is set as the desktop wallpaper and the screen saver. A scene without a video yet leaves everything as it is until its video appears. Turning this off stops the syncing; it does not put Apple’s video back."),
            heading("Light and weather", symbol: "cloud.sun"),
            row(label("Light"), popup(["One time of day", "Follow my clock", "Timelapse"],
                                      { [.still: 0, .clock: 1, .lapse: 2][s.light] ?? 0 },
                                      { s.light = [.still, .clock, .lapse][$0] })),
            row(label("Time of day"), slider(0...23.95, { s.hour }, { s.light = .still; s.hour = $0 }, { hour in
                let minutes = Int((hour * 60).rounded())
                return String(format: "%d:%02d", minutes / 60 % 24, minutes % 60)
            })),
            check("Rain", { s.rain }, { s.rain = $0 }),
            check("Sound", { s.sound }, { s.sound = $0 }),
            row(label("Volume"), slider(0...1, { s.volume }, { s.volume = $0 }, { "\(Int(($0 * 100).rounded()))%" })),
            heading("Power", symbol: "bolt"),
            row(check("Run on battery", { s.runOnBattery }, { s.runOnBattery = $0 }),
                popup(rates.map { "\($0) fps" }, { rates.firstIndex(of: s.batteryFps) ?? 1 }, { s.batteryFps = rates[$0] })),
            row(check("Run when plugged in", { s.runPluggedIn }, { s.runPluggedIn = $0 }),
                popup(rates.map { "\($0) fps" }, { rates.firstIndex(of: s.pluggedInFps) ?? 0 }, { s.pluggedInFps = rates[$0] })),
            check("Run in Low Power Mode", { s.runInLowPower }, { s.runInLowPower = $0 }),
            check("Pause while windows hide the pond", { s.pauseWhenCovered }, { s.pauseWhenCovered = $0 }),
            note("While the pond may not run, the normal wallpaper shows. It always pauses while its display is asleep or locked; with the box above ticked, also while a full-screen app or one window covering the whole display hides it."),
            heading("Taskbar", symbol: "dock.rectangle"),
            check("Pond taskbar instead of the Dock", { s.taskbar }, { s.taskbar = $0 }),
            row(label("Hide it"), popup(["Under windows", "Always", "Never"],
                                        { ["windows": 0, "always": 1, "never": 2][s.taskbarHide] ?? 0 },
                                        { s.taskbarHide = ["windows", "always", "never"][$0] })),
            check("Drag apps to reorder them", { s.taskbarReorder }, { s.taskbarReorder = $0 }),
            check("Show it while switching apps (⌘Tab)", { s.taskbarWithSwitcher }, { s.taskbarWithSwitcher = $0 }),
            check("Launch leap: Control+1…9 open the pinned apps", { s.taskbarLeap }, { s.taskbarLeap = $0 }),
            row(check("Window lists in the app menus", { Windows.allowed }, { _ in
                Windows.askOnce()
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            })),
            note("While the taskbar is on, the Dock is set to hide and stay hidden; switching the taskbar off or quitting puts it back. Window lists and New Window need Fish Pond Wallpaper allowed under Privacy & Security › Accessibility. A hidden taskbar comes back while the pointer rests on the bottom edge of the screen."),
            heading("Desktop", symbol: "desktopcomputer"),
            note("Clicking the desktop drops food, but macOS may also slide every window away. To keep them in place, set System Settings › Desktop & Dock › “Click wallpaper to reveal desktop” to “Only in Stage Manager”."),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.widthAnchor.constraint(equalToConstant: 420).isActive = true
        let backdrop = NSVisualEffectView()
        backdrop.material = .sidebar
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(scroll)
        scroll.documentView = stack
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            scroll.topAnchor.constraint(equalTo: backdrop.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor)
        ])
        window.contentView = backdrop
        let available = NSScreen.main?.visibleFrame.height ?? 800
        window.setContentSize(NSSize(width: 444, height: min(740, available - 80)))

        NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in
            self?.controls.forEach { $0() }
        }
    }

    func show() {
        controls.forEach { $0() }
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Building the controls

    private func heading(_ text: String, symbol: String) -> NSView {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = .systemTeal
        icon.widthAnchor.constraint(equalToConstant: 20).isActive = true
        let header = row(icon, label)
        header.edgeInsets = NSEdgeInsets(top: 6, left: 0, bottom: 2, right: 0)
        return header
    }

    private func note(_ text: String) -> NSView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = .secondaryLabelColor
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.preferredMaxLayoutWidth = 380
        return label
    }

    private func label(_ text: String) -> NSView {
        let label = NSTextField(labelWithString: text)
        label.widthAnchor.constraint(equalToConstant: 90).isActive = true
        return label
    }

    private func slider(_ range: ClosedRange<Double>, _ get: @escaping () -> Double,
                        _ set: @escaping (Double) -> Void, _ format: @escaping (Double) -> String) -> NSView {
        let slider = NSSlider(value: range.lowerBound, minValue: range.lowerBound, maxValue: range.upperBound,
                              target: nil, action: nil)
        slider.isContinuous = true
        slider.widthAnchor.constraint(equalToConstant: 200).isActive = true
        let readout = NSTextField(labelWithString: "")
        readout.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        readout.textColor = .secondaryLabelColor
        let action = Action {
            readout.stringValue = format(slider.doubleValue)
            set(slider.doubleValue)
        }
        slider.target = action
        slider.action = #selector(Action.run)
        objc_setAssociatedObject(slider, &Action.key, action, .OBJC_ASSOCIATION_RETAIN)
        controls.append {
            slider.doubleValue = get()
            readout.stringValue = format(get())
        }
        return row(slider, readout)
    }

    private func row(_ views: NSView...) -> NSStackView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.spacing = 12
        return row
    }

    private func check(_ title: String, _ get: @escaping () -> Bool, _ set: @escaping (Bool) -> Void) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        let action = Action { set(button.state == .on) }
        button.target = action
        button.action = #selector(Action.run)
        objc_setAssociatedObject(button, &Action.key, action, .OBJC_ASSOCIATION_RETAIN)
        controls.append { button.state = get() ? .on : .off }
        return button
    }

    private func popup(_ titles: [String], _ get: @escaping () -> Int, _ set: @escaping (Int) -> Void) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.addItems(withTitles: titles)
        let action = Action { set(button.indexOfSelectedItem) }
        button.target = action
        button.action = #selector(Action.run)
        objc_setAssociatedObject(button, &Action.key, action, .OBJC_ASSOCIATION_RETAIN)
        controls.append { button.selectItem(at: get()) }
        return button
    }
}

private final class Action: NSObject {
    nonisolated(unsafe) static var key = 0
    let body: () -> Void
    init(_ body: @escaping () -> Void) { self.body = body }
    @objc func run() { body() }
}

private final class SettingsStack: NSStackView {
    override var isFlipped: Bool { true }
}
