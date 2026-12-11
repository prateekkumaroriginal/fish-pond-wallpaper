// Forwards the pointer to the pond under it. The Finder's desktop icons window sits above the pond and
// takes the real clicks, so, as the GNOME extension does, this polls the pointer, checks that it is over
// bare desktop, and hands it to the page. Polling needs none of the privacy permissions that an event
// tap or a global key monitor would.
//
// A press that starts on the desktop belongs to the pond until it is let go, even if the pointer
// strays over a window. A press that starts on a window never reaches the pond.

import AppKit

final class Pointer {
    private var timer: Timer?
    private var last: (point: NSPoint, buttons: Int)?
    private var inside: PondWindow?
    private var captured: PondWindow?
    private var blocked = false

    /// The ponds to forward to. Read on every tick, so the app can swap them freely.
    var ponds: () -> [PondWindow] = { [] }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        reset()
    }

    /// Forget the pointer, so the next tick sends it again (after the ponds change).
    func reset() {
        inside?.leave()
        inside = nil
        captured = nil
        blocked = false
        last = nil
    }

    private func tick() {
        let point = NSEvent.mouseLocation
        let buttons = NSEvent.pressedMouseButtons
        if let last, last.point == point, last.buttons == buttons { return }
        last = (point, buttons)

        let down = buttons & 1 != 0
        let middle = buttons & 4 != 0
        let any = down || middle

        // A press that began on the pond stays with it until every button is up.
        if let pond = captured {
            send(pond, point, down: down, middle: middle)
            if !any { captured = nil }
            return
        }
        if blocked {
            if !any { blocked = false } else { return }
        }

        let pond = ponds().first { $0.screen.frame.contains(point) }
        let bare = pond != nil && isBareDesktop(point, ponds: Set(ponds().map { $0.window.windowNumber }))
        if !bare {
            if any { blocked = true }
            if let inside { inside.leave(); self.inside = nil }
            return
        }
        guard let pond else { return }
        if inside !== pond {
            inside?.leave()
            inside = pond
        }
        send(pond, point, down: down, middle: middle)
        if PondWindow.debug && (any || inside == nil) { print("koi-pond: pointer \(point) down \(down) middle \(middle)") }
        if any { captured = pond }
    }

    private func send(_ pond: PondWindow, _ point: NSPoint, down: Bool, middle: Bool) {
        let frame = pond.screen.frame
        pond.pointer(x: point.x - frame.minX, y: frame.maxY - point.y, down: down, middle: middle)
    }

    /// Whether nothing but the desktop (the picture, the pond and the desktop icons) is under the point.
    private func isBareDesktop(_ point: NSPoint, ponds: Set<Int>) -> Bool {
        // Window bounds are in global display coordinates: top-left origin on the main display.
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let spot = CGPoint(x: point.x, y: top - point.y)
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return false }
        for info in list {
            if let number = info[kCGWindowNumber as String] as? Int, ponds.contains(number) { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { continue }
            guard let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { continue }
            // While the desktop is revealed (a click on the wallpaper, F11, the trackpad's spread),
            // the Dock lays an invisible window over each whole display. It isn't an app in the way.
            if info[kCGWindowOwnerName as String] as? String == "Dock",
               NSScreen.screens.contains(where: { $0.frame.size == rect.size }) { continue }
            if rect.contains(spot) { return false }
        }
        return true
    }
}
