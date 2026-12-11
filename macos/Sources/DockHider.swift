// Keeps the macOS Dock out of the way while the pond's taskbar is on. Apps can't remove the Dock, so
// this sets it to hide itself and wait so long before coming back that it never does, the way the
// GNOME extension switches the Ubuntu dock off. The Dock's own settings are kept first and put back
// when the taskbar goes or the app quits, and on the next launch if the app never got to.

import Foundation

enum DockHider {
    private static let dock = "com.apple.dock" as CFString
    private static let saved = "dock-saved"
    private static let delay: Double = 1000

    static var isHiding: Bool { UserDefaults.standard.dictionary(forKey: saved) != nil }

    static func hide() {
        guard !isHiding else { return }
        var before: [String: Any] = [:]
        if let value = CFPreferencesCopyAppValue("autohide" as CFString, dock) { before["autohide"] = value }
        if let value = CFPreferencesCopyAppValue("autohide-delay" as CFString, dock) { before["autohide-delay"] = value }
        // An empty record still says the Dock is ours to put back.
        UserDefaults.standard.set(before, forKey: saved)
        CFPreferencesSetAppValue("autohide" as CFString, true as CFBoolean, dock)
        CFPreferencesSetAppValue("autohide-delay" as CFString, delay as CFNumber, dock)
        restartDock()
    }

    static func restore() {
        guard let before = UserDefaults.standard.dictionary(forKey: saved) else { return }
        for key in ["autohide", "autohide-delay"] {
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
