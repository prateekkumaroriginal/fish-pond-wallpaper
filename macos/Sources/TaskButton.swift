// One button on the pond's taskbar, after the .koi-task rules of extension/stylesheet.css: a rounded
// face that lights up under the pointer, an icon, the mark under an open app (a dot, drawn out into a
// line for the app in front) and the light that comes up from the foot of the button in front.

import AppKit

enum Ink {
    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }
    static let bar = rgb(6, 41, 37, 0.53)
    static let barEdge = rgb(205, 246, 232, 0.40)
    static let barShadow = rgb(3, 27, 26, 0.64)
    static let face = rgb(28, 70, 61, 0.39)
    static let faceLit = rgb(67, 124, 104, 0.74)
    static let faceEdge = rgb(178, 237, 212, 0.18)
    static let mint = rgb(0xa1, 0xed, 0xca)
    static let text = NSColor(srgbRed: 0xec / 255, green: 1, blue: 0xf7 / 255, alpha: 1)
    static let quit = NSColor(srgbRed: 1, green: 0xb4 / 255, blue: 0x8c / 255, alpha: 1)
}

final class TaskButton: NSView {
    enum State { case closed, open, front }

    static let size = NSSize(width: 40, height: 39)
    private static let lines: [State: (CGFloat, Float)] = [.closed: (0, 0), .open: (4, 0.8), .front: (18, 1)]

    let id: String
    var name: String { didSet { tip = name } }
    var onClick: ((Int) -> Void)?
    var onDrag: ((TaskButton, CGFloat) -> Void)?
    var onDrop: ((TaskButton) -> Void)?
    var canDrag = false
    var tip: String
    var onHover: ((TaskButton, Bool) -> Void)?

    private let body = CALayer()
    private let face = CALayer()
    private let glow = CAGradientLayer()
    private let icon = CALayer()
    private let dot = CALayer()
    private var hovered = false
    private var pressed = false
    private var dragging = false
    private var pressPoint = NSPoint.zero
    private(set) var state: State = .closed
    var forceLit = false { didSet { paint() } }

    init(id: String, name: String, image: NSImage?, iconSize: CGFloat) {
        self.id = id
        self.name = name
        self.tip = name
        super.init(frame: NSRect(origin: .zero, size: TaskButton.size))
        wantsLayer = true
        let bounds = CGRect(origin: .zero, size: TaskButton.size)

        body.frame = bounds
        layer?.addSublayer(body)

        face.frame = bounds
        face.cornerRadius = bounds.height / 2
        face.borderWidth = 1
        face.borderColor = Ink.faceEdge
        face.backgroundColor = Ink.face
        face.masksToBounds = true
        body.addSublayer(face)

        let sheen = CAGradientLayer()
        sheen.frame = bounds
        sheen.colors = [Ink.rgb(3, 25, 25, 0.25), Ink.rgb(220, 255, 250, 0),
                        Ink.rgb(220, 255, 250, 0.08), Ink.rgb(255, 255, 255, 0.26)]
        sheen.locations = [0, 0.48, 0.87, 1]
        sheen.startPoint = CGPoint(x: 0.5, y: 0)
        sheen.endPoint = CGPoint(x: 0.5, y: 1)
        face.addSublayer(sheen)

        glow.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 28)
        glow.colors = [Ink.rgb(161, 237, 202, 0.6), Ink.rgb(161, 237, 202, 0)]
        glow.startPoint = CGPoint(x: 0.5, y: 0)
        glow.endPoint = CGPoint(x: 0.5, y: 1)
        glow.opacity = 0
        face.addSublayer(glow)

        icon.frame = CGRect(x: (bounds.width - iconSize) / 2, y: (bounds.height - iconSize) / 2, width: iconSize, height: iconSize)
        icon.shadowColor = Ink.rgb(0, 14, 14)
        icon.shadowOpacity = 0.48
        icon.shadowRadius = 1.5
        icon.shadowOffset = CGSize(width: 0, height: -1)
        icon.contentsGravity = .resizeAspect
        body.addSublayer(icon)
        setImage(image)

        dot.frame = CGRect(x: bounds.midX, y: 2, width: 0, height: 2)
        dot.cornerRadius = 1
        dot.backgroundColor = Ink.mint
        dot.opacity = 0
        body.addSublayer(dot)

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        [body, face, glow, icon, dot].forEach { $0.contentsScale = scale }
    }

    func setImage(_ image: NSImage?) {
        guard let image else { icon.contents = nil; return }
        let scale = window?.backingScaleFactor ?? 2
        icon.contents = image.layerContents(forContentsScale: scale)
        icon.contentsScale = scale
    }

    /// Whether the light in the button's foot is up (the app is in front, or the fish's menu is open).
    func setGlow(_ on: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.22)
        glow.opacity = on ? 1 : 0
        CATransaction.commit()
    }

    func setState(_ new: State, animated: Bool) {
        guard new != state else { return }
        let grows = (TaskButton.lines[new]?.0 ?? 0) > (TaskButton.lines[state]?.0 ?? 0)
        state = new
        let (width, opacity) = TaskButton.lines[new] ?? (0, 0)
        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.22 : 0)
        CATransaction.setAnimationTimingFunction(grows
            ? CAMediaTimingFunction(controlPoints: 0.34, 1.56, 0.64, 1)   // a little past, and back
            : CAMediaTimingFunction(name: .easeOut))
        dot.frame = CGRect(x: (TaskButton.size.width - width) / 2, y: 2, width: width, height: 2)
        dot.opacity = opacity
        glow.opacity = new == .front ? 1 : 0
        CATransaction.commit()
    }

    /// The button hops, to say a shortcut was taken.
    func hop() {
        let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hop.values = [0, 10, 0, 3, 0, 0.8, 0]
        hop.keyTimes = [0, 0.22, 0.5, 0.66, 0.82, 0.92, 1]
        hop.duration = 0.54
        body.add(hop, forKey: "hop")
    }

    private func paint() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        face.backgroundColor = hovered || pressed || dragging || forceLit ? Ink.faceLit : Ink.face
        let scale: CGFloat = pressed && !dragging ? 0.92 : 1
        body.transform = CATransform3DMakeScale(scale, scale, 1)
        CATransaction.commit()
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        paint()
        onHover?(self, true)
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        paint()
        onHover?(self, false)
    }

    override func mouseDown(with event: NSEvent) {
        pressed = true
        dragging = false
        pressPoint = event.locationInWindow
        onHover?(self, false)
        paint()
    }

    override func mouseDragged(with event: NSEvent) {
        let dx = event.locationInWindow.x - pressPoint.x
        if !dragging && canDrag && abs(dx) > 8 {
            dragging = true
            paint()
        }
        if dragging { onDrag?(self, dx) }
    }

    override func mouseUp(with event: NSEvent) {
        let wasDragging = dragging
        pressed = false
        dragging = false
        paint()
        if wasDragging {
            onDrop?(self)
        } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick?(1)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onHover?(self, false)
        onClick?(3)
    }

    override func otherMouseDown(with event: NSEvent) {
        pressed = true
        paint()
    }

    override func otherMouseUp(with event: NSEvent) {
        pressed = false
        paint()
        if event.buttonNumber == 2, bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?(2) }
    }
}
