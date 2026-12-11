// An app's windows and its New Window command, through the Accessibility API. macOS asks the user to
// allow this once (System Settings › Privacy & Security › Accessibility). Without it the taskbar's
// menus still work per app: show, hide, pin and quit.

import AppKit
import ApplicationServices

enum Windows {
    static var allowed: Bool { AXIsProcessTrusted() }

    /// Asks macOS to show the permission prompt, once per launch.
    private static var asked = false
    static func askOnce() {
        guard !allowed, !asked else { return }
        asked = true
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    struct Window {
        let element: AXUIElement
        let title: String
        let minimized: Bool
        let main: Bool
    }

    static func list(_ app: NSRunningApplication) -> [Window] {
        guard allowed else { return [] }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        let mainWindow: AXUIElement? = value(owner, kAXMainWindowAttribute)
        let windows: [AXUIElement] = value(owner, kAXWindowsAttribute) ?? []
        return windows.compactMap { window in
            let role: String? = value(window, kAXSubroleAttribute)
            guard role == nil || role == kAXStandardWindowSubrole as String || role == kAXDialogSubrole as String else { return nil }
            let title: String = value(window, kAXTitleAttribute) ?? ""
            let minimized: Bool = value(window, kAXMinimizedAttribute) ?? false
            return Window(element: window, title: title.isEmpty ? app.localizedName ?? "Window" : title,
                          minimized: minimized, main: mainWindow.map { CFEqual($0, window) } ?? false)
        }
    }

    static func raise(_ window: Window, of app: NSRunningApplication) {
        if window.minimized {
            AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        app.unhide()
        app.activate()
    }

    /// Presses the app's own New Window command (the File menu item on ⌘N), if it has one.
    @discardableResult
    static func newWindow(_ app: NSRunningApplication) -> Bool {
        guard allowed else { return false }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        guard let bar: AXUIElement = value(owner, kAXMenuBarAttribute) else { return false }
        guard let item = find(in: bar, depth: 0) else { return false }
        app.activate()
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }

    private static func find(in element: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth < 4, let children: [AXUIElement] = value(element, kAXChildrenAttribute) else { return nil }
        for child in children {
            let key: String? = value(child, kAXMenuItemCmdCharAttribute)
            let modifiers: Int? = value(child, kAXMenuItemCmdModifiersAttribute)
            let enabled: Bool = value(child, kAXEnabledAttribute) ?? true
            if key?.uppercased() == "N", modifiers == 0, enabled { return child }
            if let found = find(in: child, depth: depth + 1) { return found }
        }
        return nil
    }

    private static func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result as? T
    }
}
