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
    static let lockScreenFollows = "lock-screen-follows"
}

/// The wallpapers, each one page in the app's resources (`<rawValue>.html`), in the order the menus list them,
/// with what each one does, so the menus show only the controls that apply to it.
enum Scene: String, CaseIterable {
    case orbit, pond, foxglove, cloudsound, reef, wood, tunnel, volcano, planet, rain, lake, dragon, pipe

    var title: String {
        switch self {
        case .orbit: "Void Strike Orbit"
        case .pond: "Koi Pond"
        case .foxglove: "Foxglove"
        case .cloudsound: "Cloudsound"
        case .reef: "Coral Reef"
        case .wood: "Lantern Wood"
        case .tunnel: "Wind Tunnel"
        case .volcano: "Volcano"
        case .planet: "Pocket Planet"
        case .rain: "Rain Window"
        case .lake: "Mountain Lake"
        case .dragon: "Smoke Dragon"
        case .pipe: "Pipe Dreams"
        }
    }
    /// The koi eat: the appetite line and Feed Koi.
    var feeds: Bool { self == .pond }
    /// Send a Comet.
    var comets: Bool { self == .orbit }
    /// The sky follows the hour held, the clock or a timelapse. Foxglove keeps its own day.
    var hasLight: Bool { self == .orbit || self == .pond || isLab }
    var hasRain: Bool { self == .pond }
    /// Sound and the volume.
    var hasSound: Bool { self == .pond || isLab }
    /// Built from the wallpaper lab in the notes repo (scripts/build-lab-page.py).
    private var isLab: Bool { [.reef, .wood, .tunnel, .volcano, .planet, .rain, .lake, .dragon, .pipe].contains(self) }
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
            Key.lockScreenFollows: true,
        ])
    }

    var enabled: Bool { get { bool(Key.enabled) } set { set(newValue, Key.enabled) } }
    /// Which wallpaper shows, by its page's name (see Scene); anything unknown shows the orbit.
    var scene: String {
        get { current.rawValue }
        set { set(newValue, Key.scene) }
    }
    var current: Scene { Scene(rawValue: defaults.string(forKey: Key.scene) ?? "") ?? .orbit }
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

    /// Put the scene's lock-screen video in the aerial slot and choose that aerial for the desktop and the
    /// screen saver (see LockScreenSync).
    var lockScreenFollows: Bool { get { bool(Key.lockScreenFollows) } set { set(newValue, Key.lockScreenFollows) } }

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
