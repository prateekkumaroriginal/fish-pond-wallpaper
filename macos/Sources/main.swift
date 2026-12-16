// Fish Pond Wallpaper for macOS: the live koi pond from the GNOME extension, as the macOS desktop.
//
//   Fish Pond Wallpaper.app                 runs as a menu bar app, the pond under the desktop icons
//   Fish Pond Wallpaper.app/…/KoiPond --self-test
//                                opens the page in a small window, prints the renderer's report once
//                                the water has drawn, and exits (0 if WebGL came up)

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pond: Pond?
    private var menu: StatusMenu?
    private var taskbar: Taskbar?
    private var test: PondWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let pondPage = Bundle.main.url(forResource: "pond", withExtension: "html"),
              let orbitPage = Bundle.main.url(forResource: "orbit", withExtension: "html") else {
            FileHandle.standardError.write("Fish Pond Wallpaper: pond.html or orbit.html is missing from the app bundle\n".data(using: .utf8)!)
            exit(1)
        }
        let pages = ["pond": pondPage, "orbit": orbitPage]
        if CommandLine.arguments.contains("--self-test") {
            // `--self-test pond` tests the pond; otherwise the wallpaper that is chosen.
            selfTest(CommandLine.arguments.contains("pond") ? pondPage : pages[Settings.shared.scene]!)
            return
        }
        let pond = Pond(pages: pages)
        self.pond = pond
        let menu = StatusMenu(pond: pond)
        self.menu = menu
        taskbar = Taskbar(statusMenu: menu)
        // The menu bar fish can hide behind the notch, so the settings open on the first launch, and
        // again whenever the app is opened while it is already running.
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            menu.openSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The Dock comes back as it was.
        taskbar?.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        menu?.openSettings()
        return false
    }

    private func selfTest(_ page: URL) {
        guard let screen = NSScreen.main else { exit(1) }
        let frame = NSRect(x: screen.frame.midX - 320, y: screen.frame.midY - 200, width: 640, height: 400)
        let window = PondWindow(screen: screen, pageURL: page, testFrame: frame)
        window.onLoad = { window.apply(pause: false, fps: 60, settings: .shared, force: true) }
        window.onReady = {
            // Let it swim for a moment, feed the fish, then report.
            window.feed()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                window.report { line in
                    print("koi-pond: \(line)")
                    exit(line.contains("\"ready\":\"true\"") ? 0 : 2)
                }
            }
        }
        window.show()
        NSApp.activate(ignoringOtherApps: true)
        test = window
        if PondWindow.debug {
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                print("koi-pond: window visible \(window.window.isVisible) occlusion \(window.window.occlusionState.rawValue) frame \(window.window.frame) number \(window.window.windowNumber)")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
            print("koi-pond: the water never drew")
            exit(3)
        }
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(CommandLine.arguments.contains("--self-test") ? .regular : .accessory)
app.run()
