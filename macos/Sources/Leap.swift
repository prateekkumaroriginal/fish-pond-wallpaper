// The launch leap, after extension/leap.js: with the taskbar out of view, an app's icon goes straight
// up out of the foot of the screen and falls back in, drawn out by its speed. Where it lands a ring
// spreads on the edge and drops are flung up.

import AppKit

final class Leap: NSView {
    // Sizes in points, times in seconds, as leap.js has them.
    private static let width: CGFloat = 320, height: CGFloat = 190
    private static let leapTime = 0.7, splash = 0.63, ringTime = 0.8
    private static let apex: CGFloat = 46, taller: CGFloat = 0.22, narrower: CGFloat = 0.12
    private static let ringStart: CGFloat = 14, ringEnd: CGFloat = 116
    private static let drops: [(CGFloat, CGFloat)] = [(-70, 150), (-34, 205), (6, 230), (40, 190), (78, 140)]
    private static let gravity: CGFloat = 900
    private static let mint = NSColor(red: 0xa1 / 255, green: 0xed / 255, blue: 0xca / 255, alpha: 1)
    private static let deep = NSColor(red: 0x0a / 255, green: 0x33 / 255, blue: 0x2c / 255, alpha: 1)

    private static var current: NSWindow?

    private let icon: NSImage
    private let foot: CGFloat
    private var start = CACurrentMediaTime()
    private var timer: Timer?

    /// Leaps `icon` (32 pt) at `x` across the foot of `screen`. `foot` is how far above the edge the
    /// bar keeps the icon, from where the leap's height is counted.
    static func run(icon: NSImage, x: CGFloat, screen: NSScreen, foot: CGFloat) {
        current?.close()
        let frame = NSRect(x: x - width / 2, y: screen.frame.minY, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let view = Leap(icon: icon, foot: foot, frame: NSRect(origin: .zero, size: frame.size))
        window.contentView = view
        window.orderFrontRegardless()
        current = window
        view.begin()
    }

    private init(icon: NSImage, foot: CGFloat, frame: NSRect) {
        self.icon = icon
        self.foot = foot
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var length: Double {
        Leap.splash + max(Leap.ringTime, Leap.drops.map { 2 * Double($0.1 / Leap.gravity) }.max() ?? 0)
    }

    private func begin() {
        start = CACurrentMediaTime()
        timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            if CACurrentMediaTime() - self.start > self.length {
                self.timer?.invalidate()
                self.window?.close()
                if Leap.current === self.window { Leap.current = nil }
            } else {
                self.needsDisplay = true
            }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    override func draw(_ dirty: NSRect) {
        let t = CACurrentMediaTime() - start
        let middle = bounds.midX
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        // The icon: a thrown thing's height, drawn out the faster it goes.
        if t < Leap.leapTime {
            let size: CGFloat = 32
            let part = reduce ? 0.5 : CGFloat(t / Leap.leapTime)
            let speed = abs(1 - 2 * part)
            let below = size * (1 + Leap.taller / 2) + foot
            let rise = -below + (Leap.apex + below) * 4 * part * (1 - part)
            let w = size * (1 - Leap.narrower * speed), h = size * (1 + Leap.taller * speed)
            let rect = NSRect(x: middle - w / 2, y: foot + rise + (size - h) / 2, width: w, height: h)
            let shadow = NSShadow()
            shadow.shadowColor = NSColor(red: 3 / 255, green: 27 / 255, blue: 26 / 255, alpha: 0.9)
            shadow.shadowBlurRadius = 3
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            NSGraphicsContext.saveGraphicsState()
            shadow.set()
            icon.draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()
        }
        guard !reduce else { return }

        // The ring, spreading on the edge where it lands.
        let done = CGFloat((t - Leap.splash) / Leap.ringTime)
        if done >= 0 && done <= 1 {
            let across = Leap.ringStart + (Leap.ringEnd - Leap.ringStart) * (1 - (1 - done) * (1 - done))
            let ring = NSRect(x: middle - across / 2, y: -across / 2, width: across, height: across)
            let path = NSBezierPath(ovalIn: ring.insetBy(dx: across * 0.045, dy: across * 0.045))
            let fade = 0.95 * (1 - done)
            Leap.deep.withAlphaComponent(0.4 * fade).setStroke()
            path.lineWidth = 10.2 * across / Leap.ringEnd
            path.stroke()
            Leap.mint.withAlphaComponent(fade).setStroke()
            path.lineWidth = 4.4 * across / Leap.ringEnd
            path.stroke()
        }

        // The drops.
        let time = CGFloat(t - Leap.splash)
        for (across, up) in Leap.drops {
            let flight = 2 * up / Leap.gravity
            guard time >= 0 && time <= flight else { continue }
            let x = middle + across * time, y = up * time - Leap.gravity / 2 * time * time
            let drop = NSBezierPath(ovalIn: NSRect(x: x - 3.5, y: y - 3.5, width: 7, height: 7))
            Leap.mint.withAlphaComponent(1 - 0.6 * time / flight).setFill()
            drop.fill()
            Leap.deep.withAlphaComponent(0.45).setStroke()
            drop.lineWidth = 1
            drop.stroke()
        }
    }
}
