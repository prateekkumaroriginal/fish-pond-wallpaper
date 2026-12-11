// Keeps the macOS Dock out of the way while the pond's taskbar is on, the way the GNOME extension
// switches the Ubuntu dock off. Apps can't remove the Dock, so this moves it to the left edge, away
// from the taskbar, and sets it to hide, to wait very long before showing, and to slide in so slowly
// that it never gets anywhere. A delay alone isn't enough: a firm push against the edge skips it.
// The Dock's own settings are kept first and put back when the taskbar goes or the app quits, and on
// the next launch if the app never got to.

import Foundation

enum DockHider {
    private static let dock = "com.apple.dock" as CFString
    private static let saved = "dock-saved"
    /// The Dock's settings this changes, and what it sets them to.
    private static let changes: [(String, CFPropertyList)] = [
        ("autohide", true as CFBoolean),
        ("autohide-delay", 1000.0 as CFNumber),
        ("autohide-time-modifier", 1000.0 as CFNumber),
        ("orientation", "left" as CFString),
    ]

    static var isHiding: Bool { UserDefaults.standard.dictionary(forKey: saved) != nil }

    static func hide() {
        // What the Dock had is kept only the first time: after that the Dock shows our settings.
        // An empty record still says the Dock is ours to put back.
        if !isHiding {
            var before: [String: Any] = [:]
            for (key, _) in changes {
                if let value = CFPreferencesCopyAppValue(key as CFString, dock) { before[key] = value }
            }
            UserDefaults.standard.set(before, forKey: saved)
        }
        let already = changes.allSatisfy { key, value in
            CFPreferencesCopyAppValue(key as CFString, dock).map { CFEqual($0, value) } ?? false
        }
        guard !already else { return }
        for (key, value) in changes { CFPreferencesSetAppValue(key as CFString, value, dock) }
        restartDock()
    }

    static func restore() {
        guard let before = UserDefaults.standard.dictionary(forKey: saved) else { return }
        for (key, _) in changes {
            CFPreferencesSetAppValue(key as CFString, before[key] as CFPropertyList?, dock)
        }
        UserDefaults.standard.removeObject(forKey: saved)
        restartDock()
    }

    private static func restartDock() {
        CFPreferencesAppSynchronize(dock)
        let killall = Process()
        killall.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killall.arguments = ["Dock"]
        try? killall.run()
        killall.waitUntilExit()
    }

    /// The apps pinned to the Dock, as bundle identifiers, Finder first as the Dock shows it.
    static func dockApps() -> [String] {
        let tiles = CFPreferencesCopyAppValue("persistent-apps" as CFString, dock) as? [[String: Any]] ?? []
        let apps = tiles.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
        return ["com.apple.finder"] + apps.filter { $0 != "com.apple.finder" }
    }
}
