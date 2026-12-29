// One button on the pond's taskbar, after the .koi-task rules of extension/stylesheet.css: a rounded
// face that lights up under the pointer, an icon, the mark under an open app (a dot, drawn out into a
// line for the app in front).

import AppKit

enum Ink {
    static func white(_ alpha: CGFloat) -> CGColor { CGColor(gray: 1, alpha: alpha) }
    // Control Centre's recessed tile and circular control fills, over a single sheet of glass.
    static let face = white(0.08)
    static let faceLit = white(0.25)

    static func shadow() -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        return shadow
    }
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
        face.backgroundColor = Ink.face
        body.addSublayer(face)

        icon.frame = CGRect(x: (bounds.width - iconSize) / 2, y: (bounds.height - iconSize) / 2, width: iconSize, height: iconSize)
        icon.shadowColor = CGColor.black
        icon.shadowOpacity = 0.48
        icon.shadowRadius = 1.5
        icon.shadowOffset = CGSize(width: 0, height: -1)
        icon.contentsGravity = .resizeAspect
        body.addSublayer(icon)
        setImage(image)

        dot.frame = CGRect(x: bounds.midX, y: 2, width: 0, height: 2)
        dot.cornerRadius = 1
        dot.backgroundColor = Ink.white(1)
        dot.shadowColor = CGColor.black
        dot.shadowOpacity = 0.85
        dot.shadowOffset = .zero
        dot.shadowRadius = 1.5
        dot.opacity = 0
        body.addSublayer(dot)

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        [body, face, icon, dot].forEach { $0.contentsScale = scale }
    }

    func setImage(_ image: NSImage?) {
        guard let image else { icon.contents = nil; return }
        let scale = window?.backingScaleFactor ?? 2
        icon.contents = image.layerContents(forContentsScale: scale)
        icon.contentsScale = scale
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
        updateFace()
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

    private func updateFace() {
        let active = state == .front || forceLit
        if pressed || dragging {
            face.backgroundColor = Ink.white(0.46)
        } else if hovered {
            face.backgroundColor = active ? Ink.white(0.36) : Ink.faceLit
        } else {
            face.backgroundColor = active ? Ink.faceLit : Ink.face
        }
    }

    private func paint() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        updateFace()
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
