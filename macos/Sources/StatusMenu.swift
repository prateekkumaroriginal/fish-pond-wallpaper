// The fish in the menu bar: the macOS stand-in for both the Quick Settings toggle and the Pond window
// on GNOME. It turns the pond on and off, shows how the fish are doing, feeds them, and holds the
// light, the rain and the sound.

import AppKit

final class StatusMenu: NSObject, NSMenuDelegate {
    private let pond: Pond
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private var settingsWindow: SettingsWindow?

    private let toggle = NSMenuItem(title: "Fish Pond Wallpaper", action: #selector(toggleEnabled), keyEquivalent: "")
    private let taskbar = NSMenuItem(title: "Pond Taskbar Instead of the Dock", action: #selector(toggleTaskbar), keyEquivalent: "")
    private let lockScreen = NSMenuItem(title: "Lock Screen Follows Wallpaper", action: #selector(toggleLockScreen),
                                        keyEquivalent: "")
    private var onClose: (() -> Void)?
    private let reason = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let appetite = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let feed = NSMenuItem(title: "Feed Koi", action: #selector(feedKoi), keyEquivalent: "")
    /// One item per wallpaper, ticked on the one showing.
    private let scenes: [NSMenuItem] = Scene.allCases.map { scene in
        let entry = NSMenuItem(title: scene.title, action: #selector(showScene(_:)), keyEquivalent: "")
        entry.representedObject = scene.rawValue
        return entry
    }
    private let comet = NSMenuItem(title: "Send a Comet", action: #selector(sendComet), keyEquivalent: "")
    // Each group of a scene's own controls has its separator, hidden with the group.
    private let actionSeparator = NSMenuItem.separator()
    private let lightSeparator = NSMenuItem.separator()
    private let weatherSeparator = NSMenuItem.separator()
    private let clock = NSMenuItem(title: "Follow My Clock", action: #selector(followClock), keyEquivalent: "")
    private let lapse = NSMenuItem(title: "Timelapse", action: #selector(timelapse), keyEquivalent: "")
    private let rain = NSMenuItem(title: "Rain", action: #selector(toggleRain), keyEquivalent: "")
    private let sound = NSMenuItem(title: "Sound", action: #selector(toggleSound), keyEquivalent: "")
    private let hourSlider = SliderItem(title: "Time of day", range: 0...23.95)
    private let volumeSlider = SliderItem(title: "Volume", range: 0...1)

    init(pond: Pond) {
        self.pond = pond
        super.init()

        if let button = item.button {
            let image = NSImage(systemSymbolName: "fish", accessibilityDescription: "Fish Pond Wallpaper")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Fish Pond Wallpaper"
        }

        menu.delegate = self
        menu.autoenablesItems = false
        reason.isEnabled = false
        appetite.isEnabled = false
        hourSlider.onChange = { [weak pond] value in
            guard let settings = pond?.settings else { return }
            if settings.light != .still { settings.light = .still }
            settings.hour = value
        }
        hourSlider.format = { value in
            let minutes = Int((value * 60).rounded())
            return String(format: "%d:%02d", minutes / 60 % 24, minutes % 60)
        }
        volumeSlider.onChange = { [weak pond] value in pond?.settings.volume = value }
        volumeSlider.format = { "\(Int(($0 * 100).rounded()))%" }

        for entry in [toggle, reason, .separator()] + scenes + [actionSeparator, appetite, feed, comet, lightSeparator,
                      hourSlider.item, clock, lapse, weatherSeparator, rain, sound, volumeSlider.item, .separator(), lockScreen,
                      taskbar] {
            add(entry)
        }
        add(NSMenuItem(title: "Pond Settings…", action: #selector(openSettings), keyEquivalent: ","))
        add(.separator())
        add(NSMenuItem(title: "Quit Fish Pond Wallpaper", action: #selector(quit), keyEquivalent: "q"))
        item.menu = menu

        NotificationCenter.default.addObserver(forName: Pond.changed, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    private func add(_ entry: NSMenuItem) {
        if entry.action != nil && entry.target == nil { entry.target = self }
        menu.addItem(entry)
    }

    // MARK: Showing the state

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        appetite.title = "Appetite: …"
        // Only the pond, the orbit and the lab scenes answer what the status reads.
        let scene = pond.settings.current
        guard scene.feeds || scene.hasLight else { return }
        pond.main?.status { [weak self] fed, satiety, hour in
            guard let self else { return }
            let mood = satiety < 0.35 ? "Hungry" : satiety < 0.8 ? "Content" : "Full"
            self.appetite.title = "\(mood) · \(fed) pellet\(fed == 1 ? "" : "s") eaten"
            if self.pond.settings.light != .still { self.hourSlider.value = hour }
        }
    }

    private func refresh() {
        let settings = pond.settings
        toggle.state = settings.enabled ? .on : .off
        taskbar.state = settings.taskbar ? .on : .off
        lockScreen.state = settings.lockScreenFollows ? .on : .off
        let why = pond.stoppedBecause
        reason.title = why ?? ""
        reason.isHidden = why == nil
        let live = pond.running
        let scene = settings.current
        for entry in scenes { entry.state = entry.representedObject as? String == scene.rawValue ? .on : .off }
        // Only the controls the scene showing has: the koi eat, the orbit has comets, the orbit, the pond and
        // the lab scenes follow the light, the pond and the lab scenes have sound, and only the pond has rain.
        actionSeparator.isHidden = !scene.feeds && !scene.comets
        appetite.isHidden = !live || !scene.feeds
        feed.isHidden = !scene.feeds
        feed.isEnabled = live
        comet.isHidden = !scene.comets
        comet.isEnabled = live
        for entry in [lightSeparator, hourSlider.item, clock, lapse] { entry.isHidden = !scene.hasLight }
        rain.isHidden = !scene.hasRain
        for entry in [weatherSeparator, sound, volumeSlider.item] { entry.isHidden = !scene.hasSound }
        clock.state = settings.light == .clock ? .on : .off
        lapse.state = settings.light == .lapse ? .on : .off
        rain.state = settings.rain ? .on : .off
        sound.state = settings.sound ? .on : .off
        if settings.light == .still { hourSlider.value = settings.hour }
        volumeSlider.value = settings.volume
        volumeSlider.isEnabled = settings.sound
        item.button?.appearsDisabled = !live
    }

    // MARK: Actions

    @objc private func toggleEnabled() { pond.settings.enabled.toggle() }
    @objc private func toggleTaskbar() { pond.settings.taskbar.toggle() }
    @objc private func toggleLockScreen() { pond.settings.lockScreenFollows.toggle() }

    /// Shows the same menu from the taskbar's fish button; `onClose` runs once it is closed.
    func popUp(from view: NSView, at point: NSPoint, onClose: @escaping () -> Void) {
        self.onClose = onClose
        menuNeedsUpdate(menu)
        menu.appearance = NSAppearance(named: .darkAqua)
        menu.popUp(positioning: nil, at: point, in: view)
        menu.appearance = nil
    }

    func menuDidClose(_ menu: NSMenu) {
        onClose?()
        onClose = nil
    }
    @objc private func feedKoi() { pond.feed() }
    @objc private func showScene(_ sender: NSMenuItem) {
        if let scene = sender.representedObject as? String { pond.settings.scene = scene }
    }
    @objc private func sendComet() { pond.comet() }
    @objc private func followClock() { pond.settings.light = pond.settings.light == .clock ? .still : .clock }
    @objc private func timelapse() { pond.settings.light = pond.settings.light == .lapse ? .still : .lapse }
    @objc private func toggleRain() { pond.settings.rain.toggle() }
    @objc private func toggleSound() { pond.settings.sound.toggle() }

    @objc func openSettings() {
        if settingsWindow == nil { settingsWindow = SettingsWindow(pond: pond) }
        settingsWindow?.show()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

/// A menu item holding a labelled slider, its value shown on the right.
final class SliderItem: NSObject {
    let item = NSMenuItem()
    var onChange: ((Double) -> Void)?
    var format: (Double) -> String = { String(format: "%.2f", $0) }
    private let slider: NSSlider
    private let label = NSTextField(labelWithString: "")
    private let readout = NSTextField(labelWithString: "")

    var value: Double {
        get { slider.doubleValue }
        set { slider.doubleValue = newValue; readout.stringValue = format(newValue) }
    }
    var isEnabled: Bool {
        get { slider.isEnabled }
        set { slider.isEnabled = newValue; label.textColor = newValue ? .labelColor : .disabledControlTextColor }
    }

    init(title: String, range: ClosedRange<Double>) {
        slider = NSSlider(value: range.lowerBound, minValue: range.lowerBound, maxValue: range.upperBound,
                          target: nil, action: nil)
        super.init()
        slider.target = self
        slider.action = #selector(moved)
        slider.isContinuous = true
        label.stringValue = title
        label.font = .menuFont(ofSize: 0)
        readout.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        readout.textColor = .secondaryLabelColor
        readout.alignment = .right

        let view = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 46))
        for part in [label, readout, slider] as [NSView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            label.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            readout.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            readout.firstBaselineAnchor.constraint(equalTo: label.firstBaselineAnchor),
            slider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            slider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            slider.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 2),
        ])
        item.view = view
    }

    @objc private func moved() {
        readout.stringValue = format(slider.doubleValue)
        onChange?(slider.doubleValue)
    }
}
