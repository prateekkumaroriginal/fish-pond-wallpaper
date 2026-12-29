import AppKit

#if compiler(>=6.2)
/// Use the system's Control Centre material without making the taskbar the key window.
@available(macOS 26, *)
final class TaskbarGlass: NSView {
    private static let acquireAppearance = NSSelectorFromString("acquireKeyAppearance")
    private static let controlCenter = 9
    private let backdrop = NSView()

    init(radius: CGFloat) {
        super.init(frame: .zero)
        let surface = NSGlassEffectView()
        surface.style = .clear
        surface.cornerRadius = radius
        surface.contentView = NSView()
        surface.autoresizingMask = [.width, .height]

        // Tahoe numbers AppKit variants differently from SwiftUI. Verify clear's
        // index before opting into the private Control Centre variant.
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 26,
              NSPanel.instancesRespond(to: Self.acquireAppearance),
              surface.responds(to: NSSelectorFromString("set_variant:")),
              surface.responds(to: NSSelectorFromString("_variant")),
              surface.responds(to: NSSelectorFromString("set_adaptiveAppearance:")),
              surface.value(forKey: "_variant") as? Int == 2,
              let blur = Self.makeBlur() else {
            addSubview(surface)
            return
        }

        wantsLayer = true
        clipsToBounds = true
        backdrop.wantsLayer = true
        backdrop.autoresizingMask = [.width, .height]
        backdrop.layer?.cornerRadius = radius
        backdrop.layer?.cornerCurve = .continuous
        backdrop.layer?.masksToBounds = true
        backdrop.layer?.addSublayer(blur)
        let dim = CALayer()
        dim.backgroundColor = CGColor(gray: 0, alpha: 0.1)
        dim.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        backdrop.layer?.addSublayer(dim)
        addSubview(backdrop)
        updateAccessibility()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updateAccessibility(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)

        let group = NSGlassEffectContainerView()
        group.autoresizingMask = [.width, .height]
        group.spacing = 0
        let controls = NSView()
        group.contentView = controls
        addSubview(group)

        // The shortest control sets the group's lens depth. Keep Control Centre's
        // 28 pt reference size outside the clip so the visible capsule stays 51 pt tall.
        let reference = NSGlassEffectView(frame: NSRect(x: -44, y: 0, width: 28, height: 28))
        reference.cornerRadius = 14
        reference.setAccessibilityElement(false)
        for control in [surface, reference] {
            control.setValue(Self.controlCenter, forKey: "_variant")
            // SwiftUI's controlCenter leaves luminance tracking off. AppKit normally
            // enables it, which changes the rim and the refracted backdrop.
            control.setValue(1, forKey: "_adaptiveAppearance")
            controls.addSubview(control)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window, backdrop.superview != nil, window.styleMask.contains(.nonactivatingPanel) {
            window.perform(Self.acquireAppearance)
        }
    }

    @objc private func updateAccessibility(_ notification: Notification? = nil) {
        let workspace = NSWorkspace.shared
        backdrop.isHidden = workspace.accessibilityDisplayShouldReduceTransparency ||
            workspace.accessibilityDisplayShouldIncreaseContrast
    }

    // Control Centre blurs the backdrop separately from the glass. Limit that pass
    // to the bar so it never dims or softens the desktop outside the capsule.
    private static func makeBlur() -> CALayer? {
        let make = NSSelectorFromString("filterWithType:")
        guard let layerType = NSClassFromString("CABackdropLayer") as? CALayer.Type,
              layerType.instancesRespond(to: NSSelectorFromString("setWindowServerAware:")),
              let filterType = NSClassFromString("CAFilter") as? NSObject.Type,
              filterType.responds(to: make),
              let blur = filterType.perform(make, with: "variableBlur")?.takeUnretainedValue() as? NSObject,
              blur.responds(to: NSSelectorFromString("inputKeys")),
              let keys = blur.value(forKey: "inputKeys") as? [String],
              ["inputRadius", "inputNormalizeEdges", "inputSourceSublayerName"].allSatisfy(keys.contains)
        else { return nil }

        let layer = layerType.init()
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.setValue(true, forKey: "windowServerAware")
        let mask = CALayer()
        mask.name = "mask"
        mask.backgroundColor = CGColor.black
        mask.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.addSublayer(mask)
        blur.setValue(1.5, forKey: "inputRadius")
        blur.setValue(true, forKey: "inputNormalizeEdges")
        blur.setValue(mask.name, forKey: "inputSourceSublayerName")
        layer.filters = [blur]
        return layer
    }
}
#endif
