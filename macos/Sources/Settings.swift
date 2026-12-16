// The pond's settings, kept in the app's user defaults. They are the GNOME extension's settings
// (extension/schemas), under the same names, less the ones that belong to GNOME's own desktop.

import Foundation

enum Key {
    static let enabled = "enabled"
    static let scene = "scene"
    static let followClock = "follow-clock"
    static let timelapse = "timelapse"
    static let hour = "hour"
    static let rain = "rain"
    static let sound = "sound"
    static let volume = "volume"
    static let runOnBattery = "run-on-battery"
    static let runPluggedIn = "run-plugged-in"
    static let runInLowPower = "run-in-low-power"
    static let batteryFps = "battery-fps"
    static let pluggedInFps = "plugged-in-fps"
    static let allDisplays = "all-displays"
    static let pauseWhenCovered = "pause-when-covered"
    static let taskbar = "taskbar"
    static let taskbarHide = "taskbar-hide"
    static let taskbarReorder = "taskbar-reorder"
    static let taskbarLeap = "taskbar-leap"
    static let taskbarWithSwitcher = "taskbar-with-switcher"
    static let pinned = "taskbar-pinned"
    static let runningOrder = "taskbar-running-order"
}

final class Settings {
    static let shared = Settings()
    static let changed = Notification.Name("KoiPondSettingsChanged")

    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            Key.enabled: true,
            Key.scene: "orbit",
            Key.followClock: false,
            Key.timelapse: false,
            Key.hour: 10.4,
            Key.rain: false,
            Key.sound: false,
            Key.volume: 1.0,
            Key.runOnBattery: true,
            Key.runPluggedIn: true,
            Key.runInLowPower: false,
            Key.batteryFps: 30,
            Key.pluggedInFps: 60,
            Key.allDisplays: true,
            Key.pauseWhenCovered: true,
            Key.taskbar: true,
            Key.taskbarHide: "windows",
            Key.taskbarReorder: true,
            Key.taskbarLeap: true,
            Key.taskbarWithSwitcher: true,
        ])
    }

    var enabled: Bool { get { bool(Key.enabled) } set { set(newValue, Key.enabled) } }
    /// Which wallpaper shows: "orbit" (the Void Strike title screen) or "pond" (the koi pond).
    var scene: String {
        get { defaults.string(forKey: Key.scene) == "pond" ? "pond" : "orbit" }
        set { set(newValue, Key.scene) }
    }
    var isOrbit: Bool { scene == "orbit" }
    var followClock: Bool { get { bool(Key.followClock) } set { set(newValue, Key.followClock) } }
    var timelapse: Bool { get { bool(Key.timelapse) } set { set(newValue, Key.timelapse) } }
    var hour: Double {
        get { defaults.double(forKey: Key.hour) }
        set { set(min(max(newValue, 0), 23.95), Key.hour) }
    }
    var rain: Bool { get { bool(Key.rain) } set { set(newValue, Key.rain) } }
    var sound: Bool { get { bool(Key.sound) } set { set(newValue, Key.sound) } }
    var volume: Double {
        get { defaults.double(forKey: Key.volume) }
        set { set(min(max(newValue, 0), 1), Key.volume) }
    }
    var runOnBattery: Bool { get { bool(Key.runOnBattery) } set { set(newValue, Key.runOnBattery) } }
    var runPluggedIn: Bool { get { bool(Key.runPluggedIn) } set { set(newValue, Key.runPluggedIn) } }
    var runInLowPower: Bool { get { bool(Key.runInLowPower) } set { set(newValue, Key.runInLowPower) } }
    var batteryFps: Int { get { defaults.integer(forKey: Key.batteryFps) } set { set(newValue, Key.batteryFps) } }
    var pluggedInFps: Int { get { defaults.integer(forKey: Key.pluggedInFps) } set { set(newValue, Key.pluggedInFps) } }
    var allDisplays: Bool { get { bool(Key.allDisplays) } set { set(newValue, Key.allDisplays) } }
    var pauseWhenCovered: Bool { get { bool(Key.pauseWhenCovered) } set { set(newValue, Key.pauseWhenCovered) } }

    // The taskbar.
    var taskbar: Bool { get { bool(Key.taskbar) } set { set(newValue, Key.taskbar) } }
    /// When the taskbar hides: "windows" (where a window reaches into its place), "always" or "never".
    var taskbarHide: String {
        get { defaults.string(forKey: Key.taskbarHide) ?? "windows" }
        set { set(newValue, Key.taskbarHide) }
    }
    var taskbarReorder: Bool { get { bool(Key.taskbarReorder) } set { set(newValue, Key.taskbarReorder) } }
    var taskbarLeap: Bool { get { bool(Key.taskbarLeap) } set { set(newValue, Key.taskbarLeap) } }
    var taskbarWithSwitcher: Bool {
        get { bool(Key.taskbarWithSwitcher) }
        set { set(newValue, Key.taskbarWithSwitcher) }
    }
    /// The pinned apps' bundle identifiers, in order; nil until the taskbar first starts.
    var pinned: [String]? {
        get { defaults.stringArray(forKey: Key.pinned) }
        set { defaults.set(newValue, forKey: Key.pinned); announce() }
    }
    /// The order the user dragged the running, unpinned apps into.
    var runningOrder: [String] {
        get { defaults.stringArray(forKey: Key.runningOrder) ?? [] }
        set { defaults.set(newValue, forKey: Key.runningOrder) }
    }

    /// The light, as the menu shows it: one hour held, the real clock, or a timelapse.
    enum Light { case still, clock, lapse }
    var light: Light {
        get { timelapse ? .lapse : followClock ? .clock : .still }
        set {
            defaults.set(newValue == .clock, forKey: Key.followClock)
            defaults.set(newValue == .lapse, forKey: Key.timelapse)
            announce()
        }
    }

    private func bool(_ key: String) -> Bool { defaults.bool(forKey: key) }

    private func set(_ value: Any, _ key: String) {
        if let old = defaults.object(forKey: key) as? NSObject, let new = value as? NSObject, old == new { return }
        defaults.set(value, forKey: key)
        announce()
    }

    private func announce() {
        NotificationCenter.default.post(name: Settings.changed, object: self)
    }
}
