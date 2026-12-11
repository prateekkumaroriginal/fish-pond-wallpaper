// Koi Pond as a screen saver: the same page as the wallpaper (pond.html), full screen and on its own.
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

    private func setUp() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(red: 0x0c / 255, green: 0x17 / 255, blue: 0x1d / 255, alpha: 1).cgColor
        // The page draws its own frames; the saver's own animation timer only has to stay out of the way.
        animationTimeInterval = 1

        guard let page = Bundle(for: KoiPondSaverView.self).url(forResource: "pond", withExtension: "html") else { return }
        pageURL = page
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true
        let web = WKWebView(frame: bounds, configuration: config)
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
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

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loaded = false
        if let pageURL { webView.loadFileURL(pageURL, allowingReadAccessTo: pageURL.deletingLastPathComponent()) }
    }

    private func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPMBatteryPowerKey
    }
}
