// Fish Pond Wallpaper as a screen saver: the same page as the wallpaper (pond.html), full screen and on its own.
// macOS keeps third-party drawing off the lock screen, but a screen saver runs over it, so this is
// how the moving pond reaches it. Any input ends a screen saver, so nothing is forwarded to the page:
// the fish swim, the light follows the clock, and the pond stays quiet.

import AppKit
import IOKit.ps
import ScreenSaver
import WebKit

@objc(KoiPondSaverView)
final class KoiPondSaverView: ScreenSaverView, WKNavigationDelegate {
    private var view: WKWebView?
    private var loaded = false
    private var pageURL: URL?

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    /// Problems, written to koi-pond-saver.log in the screen saver host's temporary folder
    /// (~/Library/Containers/com.apple.ScreenSaver.Engine.legacyScreenSaver/Data/tmp).
    private func note(_ text: String) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("koi-pond-saver.log")
        let line = "\(Date()) #\(ObjectIdentifier(self).hashValue % 1000) \(text)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(line.data(using: .utf8)!); try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func setUp() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(red: 0x0c / 255, green: 0x17 / 255, blue: 0x1d / 255, alpha: 1).cgColor
        // The page draws its own frames; the saver's own animation timer only has to stay out of the way.
        animationTimeInterval = 1

        // The saver shows the Void Strike orbit, as the wallpaper does unless it is switched to the pond.
        let bundle = Bundle(for: KoiPondSaverView.self)
        guard let page = bundle.url(forResource: "orbit", withExtension: "html")
                ?? bundle.url(forResource: "pond", withExtension: "html") else {
            note("no pond.html"); return
        }
        pageURL = page
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true
        let web = WKWebView(frame: bounds, configuration: config)
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        // The screen saver host shows the saver through a window that macOS never reports as visible,
        // and WebKit stops drawing a page in an occluded window. WebKit can be told not to look.
        let ignoreOcclusion = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        if web.responds(to: ignoreOcclusion) {
            web.perform(ignoreOcclusion, with: false)
        } else {
            note("WebKit can't ignore occlusion")
        }
        addSubview(web)
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        view = web

        // Since macOS 14 the screen saver host often keeps a saver alive after it is dismissed, without
        // calling stopAnimation. It does announce the stop, so the pond pauses on that.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(willStop),
            name: Notification.Name("com.apple.screensaver.willstop"), object: nil)
    }

    private func run(_ script: String) {
        guard loaded else { return }
        view?.evaluateJavaScript(script, completionHandler: nil)
    }

    private func start() {
        // The light follows the clock, rain and sound stay off. On battery the pond draws 30 frames a
        // second, as the wallpaper does by default.
        let fps = onBattery() ? 30 : 60
        run("pondPause(false);pondFps(\(fps));pondSettings(true,false,10.4,false,false)")
    }

    override func startAnimation() {
        super.startAnimation()
        start()
    }

    override func stopAnimation() {
        super.stopAnimation()
        run("pondPause(true)")
    }

    @objc private func willStop() {
        run("pondPause(true)")
    }

    override func animateOneFrame() {}

    override var hasConfigureSheet: Bool { false }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        start()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.request.url?.standardizedFileURL == pageURL?.standardizedFileURL ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        note("load failed \(error)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        note("web content process ended")
        loaded = false
        if let pageURL { webView.loadFileURL(pageURL, allowingReadAccessTo: pageURL.deletingLastPathComponent()) }
    }

    private func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPMBatteryPowerKey
    }
}
