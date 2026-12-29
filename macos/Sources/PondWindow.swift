// One display's pond: a borderless window just above the desktop picture and below the Finder's
// desktop icons, showing pond.html (or another scene's page) in a WKWebView. The macOS stand-in for
// extension/renderer/renderer.js.
//
// The window takes no mouse events of its own. Like the GNOME extension, the app watches the pointer
// and forwards it through the page's bridge (scripts/bridge.js): pondPointer, pondLeave, pondPause,
// pondFps, pondVolume and pondSettings. The page reports the changes it makes to the settings
// through the `pond` script message handler, as it does under WebKitGTK.

import AppKit
import WebKit

final class PondWindow: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let debug = ProcessInfo.processInfo.environment["KOI_POND_DEBUG"] != nil
    let screen: NSScreen
    let displayID: CGDirectDisplayID
    let window: NSWindow
    private let view: WKWebView
    private let pageURL: URL
    private var loaded = false
    private var ready = false
    private var occluded = false
    private var lastScript = ""

    /// Called with each settings change the page reports.
    var onSettings: (([String: Any]) -> Void)?
    /// Called when the page's occlusion changes, so the app can resend the pause state.
    var onOcclusion: (() -> Void)?
    /// Called when the page has loaded, before the water has drawn: the page needs its state to start.
    var onLoad: (() -> Void)?
    /// Called once the water has drawn.
    var onReady: (() -> Void)?

    /// Hidden behind other windows: macOS says so, or one window covers the whole display.
    var isOccluded: Bool { occluded || covered }
    /// Set by the app, which checks once a second whether one window covers this display.
    var covered = false
    var isReady: Bool { ready }

    init(screen: NSScreen, pageURL: URL, testFrame: NSRect? = nil) {
        self.screen = screen
        self.displayID = screen.displayID
        self.pageURL = pageURL

        let frame = testFrame ?? screen.frame
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.isOpaque = true
        window.backgroundColor = NSColor(red: 0x0c / 255, green: 0x17 / 255, blue: 0x1d / 255, alpha: 1)
        window.title = "Fish Pond Wallpaper"
        if testFrame == nil {
            // Above the desktop picture, below the desktop icons and every app window.
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
            window.ignoresMouseEvents = true
        } else {
            // The test window has to be seen for WebKit to draw it.
            window.level = .floating
        }
        // No fading the window in: WebKit takes a transparent window for a hidden one and never draws.
        // The page fades the water in over the window's own water colour instead.

        let config = WKWebViewConfiguration()
        // Sound is switched on from the menu, which the page cannot tell from a script, so it may play
        // without a click of its own.
        config.mediaTypesRequiringUserActionForPlayback = []
        config.suppressesIncrementalRendering = true
        let content = WKUserContentController()
        config.userContentController = content
        view = WKWebView(frame: NSRect(origin: .zero, size: frame.size), configuration: config)
        view.autoresizingMask = [.width, .height]
        view.setValue(false, forKey: "drawsBackground")
        view.allowsBackForwardNavigationGestures = false
        view.allowsMagnification = false

        super.init()

        content.add(WeakHandler(self), name: "pond")
        view.navigationDelegate = self
        window.contentView = view
        view.loadFileURL(pageURL, allowingReadAccessTo: pageURL.deletingLastPathComponent())

        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged),
            name: NSWindow.didChangeOcclusionStateNotification, object: window)
    }

    func show() {
        window.orderFront(nil)
    }

    func close() {
        NotificationCenter.default.removeObserver(self)
        view.configuration.userContentController.removeScriptMessageHandler(forName: "pond")
        view.navigationDelegate = nil
        view.stopLoading()
        window.orderOut(nil)
        window.contentView = nil
        window.close()
    }

    // MARK: Talking to the page

    func run(_ script: String, completion: ((Any?) -> Void)? = nil) {
        guard loaded else { return }
        view.evaluateJavaScript(script) { result, error in
            if let error, PondWindow.debug { print("koi-pond: \(script.prefix(60))… \(error)") }
            completion?(result)
        }
    }

    /// Pointer over the desktop, in the page's own pixels (points, top-left origin).
    func pointer(x: CGFloat, y: CGFloat, down: Bool, middle: Bool) {
        run("pondPointer(\(Int(x.rounded())),\(Int(y.rounded())),\(down),\(middle))")
    }

    func leave() {
        run("pondLeave()")
    }

    func feed() {
        run("pondAction('feed')")
    }

    func comet() {
        run("pondAction('comet')")
    }

    /// The state the page should be in: paused or not, the frame-rate cap, the volume, and the sky,
    /// rain and sound. Sent again only when something changed, since pondSettings reopens the page's state.
    func apply(pause: Bool, fps: Int, settings: Settings, force: Bool = false) {
        let script = "pondPause(\(pause));pondFps(\(fps));pondVolume(\(settings.volume));" +
            "pondSettings(\(settings.followClock),\(settings.timelapse),\(settings.hour),\(settings.rain),\(settings.sound))"
        guard force || script != lastScript else { return }
        lastScript = script
        run(script)
    }

    /// How the fish are doing, for the menu: pellets eaten, how full they are, and the sky's hour.
    func status(_ completion: @escaping (_ fed: Int, _ satiety: Double, _ hour: Double) -> Void) {
        run("JSON.stringify({fed:pond.fed,sat:pond.school.length?pond.school.reduce((s,k)=>s+k.sat,0)/pond.school.length:1,hour:sky.hour})") { result in
            guard let text = result as? String, let data = text.data(using: .utf8),
                  let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            completion((info["fed"] as? NSNumber)?.intValue ?? 0,
                       (info["sat"] as? NSNumber)?.doubleValue ?? 1,
                       (info["hour"] as? NSNumber)?.doubleValue ?? 0)
        }
    }

    /// The renderer's debug line: whether WebGL came up, the frame rate, the sky and the fish. A page with
    /// no sky or fish of its own (foxglove.html, cloudsound.html, the lab scenes) gives the rest from its pondReport().
    func report(_ completion: @escaping (String) -> Void) {
        run("JSON.stringify(Object.assign({visible:document.visibilityState,ready:document.querySelector('.water').dataset.ready,fallback:document.querySelector('#desktop').dataset.fallback,size:[innerWidth,innerHeight,devicePixelRatio]},typeof pondReport==='function'?pondReport():{gl:pondGL.renderer,rate:Math.round(frameRate),paused:loop.paused,fps:loop.fpsCap,sky:[sky.mode,+sky.hour.toFixed(1),sky.rain],fish:pond.school.length,fry:pond.fry.length,pellets:pond.pellets.length,fed:pond.fed}))") { result in
            completion(result as? String ?? "no report")
        }
    }

    // MARK: Waiting for the water to draw

    private func waitForWater() {
        run("document.querySelector('.water').dataset.ready==='true'||document.querySelector('#desktop').dataset.fallback==='true'") { [weak self] result in
            guard let self else { return }
            if (result as? Bool) == true {
                self.ready = true
                self.onReady?()
            } else {
                if PondWindow.debug { self.report { print("koi-pond: waiting \($0)") } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.waitForWater() }
            }
        }
    }

    @objc private func occlusionChanged() {
        let now = !window.occlusionState.contains(.visible)
        guard now != occluded else { return }
        occluded = now
        onOcclusion?()
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if PondWindow.debug { print("koi-pond: loaded") }
        loaded = true
        lastScript = ""
        onLoad?()
        waitForWater()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // The page is one local file; nothing navigates away from it.
        if PondWindow.debug { print("koi-pond: navigate \(action.request.url?.absoluteString ?? "-")") }
        decisionHandler(action.request.url?.standardizedFileURL == pageURL.standardizedFileURL ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if PondWindow.debug { print("koi-pond: \(error)") }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if PondWindow.debug { print("koi-pond: \(error)") }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if PondWindow.debug { print("koi-pond: web content process ended") }
        loaded = false
        ready = false
        webView.loadFileURL(pageURL, allowingReadAccessTo: pageURL.deletingLastPathComponent())
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let text = message.body as? String, let data = text.data(using: .utf8),
              let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let settings = info["settings"] as? [String: Any] {
            onSettings?(settings)
        }
    }
}

/// WKUserContentController keeps its handlers alive; this keeps it from keeping the window alive.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
