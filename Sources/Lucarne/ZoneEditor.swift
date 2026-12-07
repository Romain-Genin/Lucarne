import AppKit
import Carbon
import QuartzCore

/// Éditeur plein écran de la zone de partage : dessiner, déplacer, redimensionner.
final class ZoneEditorController {
    private var overlays: [(window: OverlayWindow, view: ZoneEditorView)] = []
    var onCommit: ((CGRect) -> Void)?

    var isVisible: Bool { !overlays.isEmpty }

    func show(current: CGRect) {
        guard !isVisible else { return }
        var activeIndex = 0
        for (index, screen) in ScreenMath.screens.enumerated() {
            let window = OverlayWindow.make(for: screen)
            let view = ZoneEditorView(screen: screen)
            view.controller = self
            let center = CGPoint(x: current.midX, y: current.midY)
            if !current.isEmpty && screen.frame.contains(center) {
                view.zone = current.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
                activeIndex = index
            }
            window.contentView = view
            overlays.append((window: window, view: view))
        }

        NSApp.activate(ignoringOtherApps: true)
        for overlay in overlays { overlay.window.orderFrontRegardless() }
        focus(index: activeIndex)

        let windows = overlays.map { $0.window }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            for window in windows { window.animator().alphaValue = 1 }
        }, completionHandler: nil)
    }

    private func focus(index: Int) {
        guard overlays.indices.contains(index) else { return }
        for (i, overlay) in overlays.enumerated() { overlay.view.isActive = (i == index) }
        let overlay = overlays[index]
        overlay.window.makeKeyAndOrderFront(nil)
        overlay.window.makeFirstResponder(overlay.view)
    }

    func activate(_ view: ZoneEditorView) {
        guard let index = overlays.firstIndex(where: { $0.view === view }) else { return }
        focus(index: index)
    }

    /// Un seul écran porte la zone : celui sur lequel on vient de la dessiner
    func claim(_ view: ZoneEditorView) {
        for overlay in overlays where overlay.view !== view { overlay.view.zone = nil }
    }

    func commit() {
        guard let overlay = overlays.first(where: { $0.view.zone != nil }),
              var zone = overlay.view.zone else {
            cancel()
            return
        }
        // Taille minimale raisonnable pour un partage
        let minWidth: CGFloat = 480
        let minHeight: CGFloat = 270
        if zone.width < minWidth || zone.height < minHeight {
            zone = CGRect(x: zone.midX - max(zone.width, minWidth) / 2,
                          y: zone.midY - max(zone.height, minHeight) / 2,
                          width: max(zone.width, minWidth),
                          height: max(zone.height, minHeight))
        }
        let frame = overlay.view.displayScreen.frame
        let global = zone.offsetBy(dx: frame.minX, dy: frame.minY)
        close()
        onCommit?(global)
    }

    func cancel() {
        close()
    }

    private func close() {
        let windows = overlays.map { $0.window }
        overlays.removeAll()
        for window in windows { window.ignoresMouseEvents = true }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            for window in windows { window.animator().alphaValue = 0 }
        }, completionHandler: {
            for window in windows { window.orderOut(nil) }
        })
    }
}

final class ZoneEditorView: NSView {
    weak var controller: ZoneEditorController?
    let displayScreen: NSScreen

    /// Zone en coordonnées de la vue (nil si elle n'est pas sur cet écran)
    var zone: CGRect? = nil {
        didSet { needsDisplay = true }
    }
    var isActive = false {
        didSet {
            needsDisplay = true
            doneButton.isHidden = !isActive
            cancelButton.isHidden = !isActive
        }
    }

    private enum DragMode {
        case idle
        case move(offset: CGPoint)
        case draw(anchor: CGPoint)
    }
    private var mode: DragMode = .idle

    private let doneButton = NSButton(title: "Valider la zone", target: nil, action: nil)
    private let cancelButton = NSButton(title: "Annuler", target: nil, action: nil)

    init(screen: NSScreen) {
        self.displayScreen = screen
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        doneButton.target = self
        doneButton.action = #selector(doneClicked)
        doneButton.keyEquivalent = "\r"
        doneButton.bezelStyle = .rounded
        doneButton.controlSize = .large
        cancelButton.target = self
        cancelButton.action = #selector(cancelClicked)
        cancelButton.keyEquivalent = "\u{1b}"
        cancelButton.bezelStyle = .rounded
        cancelButton.controlSize = .large
        doneButton.sizeToFit()
        cancelButton.sizeToFit()

        let area = usableRect
        let total = doneButton.frame.width + 12 + cancelButton.frame.width
        let y = area.minY + 76
        cancelButton.setFrameOrigin(CGPoint(x: (area.midX - total / 2).rounded(), y: y))
        doneButton.setFrameOrigin(CGPoint(x: cancelButton.frame.maxX + 12, y: y))
        addSubview(cancelButton)
        addSubview(doneButton)
        doneButton.isHidden = true
        cancelButton.isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Zone utile (sans barre des menus ni Dock), en coordonnées de la vue
    private var usableRect: CGRect {
        let visible = displayScreen.visibleFrame
        let full = displayScreen.frame
        return CGRect(x: visible.minX - full.minX, y: visible.minY - full.minY,
                      width: visible.width, height: visible.height)
    }

    @objc private func doneClicked() {
        controller?.commit()
    }

    @objc private func cancelClicked() {
        controller?.cancel()
    }

    // MARK: Dessin

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill(using: .copy)

        // Voile sombre partout sauf dans la zone
        let veil = NSBezierPath(rect: bounds)
        if let zone = zone {
            veil.appendRoundedRect(zone, xRadius: 6, yRadius: 6)
            veil.windingRule = .evenOdd
        }
        NSColor.black.withAlphaComponent(isActive ? 0.55 : 0.4).setFill()
        veil.fill()

        if let zone = zone {
            let border = NSBezierPath(roundedRect: zone, xRadius: 6, yRadius: 6)
            border.lineWidth = 3
            NSColor.systemRed.setStroke()
            border.stroke()

            // Poignées aux coins
            for corner in [CGPoint(x: zone.minX, y: zone.minY), CGPoint(x: zone.maxX, y: zone.minY),
                           CGPoint(x: zone.minX, y: zone.maxY), CGPoint(x: zone.maxX, y: zone.maxY)] {
                let handle = NSBezierPath(ovalIn: CGRect(x: corner.x - 6, y: corner.y - 6, width: 12, height: 12))
                NSColor.white.setFill()
                handle.fill()
                NSColor.systemRed.setStroke()
                handle.lineWidth = 2
                handle.stroke()
            }
            drawSizeLabel(for: zone)
        } else {
            drawCenteredMessage("Cliquez-glissez pour placer la zone sur cet écran")
        }

        if isActive {
            drawHintBar([
                (nil, "Glissez pour dessiner la zone"),
                ("⇧", "forme libre"),
                ("↕", "molette : taille"),
                ("C", "centrer"),
                ("F", "16:9 pleine hauteur"),
            ], in: usableRect)
        }
    }

    private func drawSizeLabel(for zone: CGRect) {
        let ratio = zone.width / max(zone.height, 1)
        let ratioText = abs(ratio - 16.0 / 9.0) < 0.02 ? "16:9" : String(format: "%.2f:1", ratio)
        let text = "\(Int(zone.width)) × \(Int(zone.height))  ·  \(ratioText)"
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: NSColor.white,
        ])
        let size = string.size()
        let pill = CGRect(x: zone.midX - size.width / 2 - 14, y: zone.midY - size.height / 2 - 7,
                          width: size.width + 28, height: size.height + 14)
        guard pill.width < zone.width - 10, pill.height < zone.height - 10 else { return }
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        string.draw(at: CGPoint(x: pill.minX + 14, y: pill.minY + 7))
    }

    private func drawCenteredMessage(_ text: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 18, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.75),
            .paragraphStyle: paragraph,
        ])
        let area = usableRect
        let size = string.size()
        string.draw(in: CGRect(x: area.minX, y: area.midY - size.height / 2, width: area.width, height: size.height + 4))
    }

    // MARK: Souris

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        controller?.activate(self)
        if let zone = zone, zone.contains(p) {
            mode = .move(offset: CGPoint(x: p.x - zone.minX, y: p.y - zone.minY))
        } else {
            mode = .draw(anchor: p)
        }
        if event.clickCount == 2 { controller?.commit() }
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        switch mode {
        case .move(let offset):
            guard var z = zone else { return }
            z.origin = CGPoint(x: clamp(p.x - offset.x, 0, max(0, bounds.width - z.width)),
                               y: clamp(p.y - offset.y, 0, max(0, bounds.height - z.height)))
            zone = z
        case .draw(let anchor):
            let free = event.modifierFlags.contains(.shift)
            let r = ZoneEditorView.rect(from: anchor, to: p, free: free).intersection(bounds)
            if r.width >= 40 && r.height >= 30 {
                controller?.claim(self)
                zone = r
            }
        case .idle:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        mode = .idle
    }

    override func rightMouseDown(with event: NSEvent) {
        controller?.cancel()
    }

    /// Molette / trackpad : agrandit ou réduit la zone autour de son centre
    override func scrollWheel(with event: NSEvent) {
        guard var z = zone else { return }
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 10
        let factor = max(0.5, min(1.5, 1 + delta * 0.004))
        let width = clamp(z.width * factor, 320, bounds.width)
        let height = width * z.height / max(z.width, 1)
        guard height <= bounds.height else { return }
        z = CGRect(x: z.midX - width / 2, y: z.midY - height / 2, width: width, height: height)
        z.origin.x = clamp(z.origin.x, 0, max(0, bounds.width - z.width))
        z.origin.y = clamp(z.origin.y, 0, max(0, bounds.height - z.height))
        zone = z
    }

    // MARK: Clavier

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape:
            controller?.cancel()
        case kVK_Return, kVK_ANSI_KeypadEnter:
            controller?.commit()
        case kVK_ANSI_C:
            controller?.claim(self)
            let area = usableRect
            let current = zone ?? CGRect(x: 0, y: 0, width: area.height * 16 / 9, height: area.height)
            zone = CGRect(x: area.midX - current.width / 2, y: area.midY - current.height / 2,
                          width: current.width, height: current.height).integral
        case kVK_ANSI_F:
            controller?.claim(self)
            let preset = ShareZone.presetRect(.center, on: displayScreen)
            zone = preset.offsetBy(dx: -displayScreen.frame.minX, dy: -displayScreen.frame.minY)
        default:
            super.keyDown(with: event)
        }
    }

    /// Rectangle entre deux points, contraint en 16:9 sauf si `free`
    static func rect(from a: CGPoint, to b: CGPoint, free: Bool) -> CGRect {
        var dx = b.x - a.x
        var dy = b.y - a.y
        if !free {
            let ratio: CGFloat = 16.0 / 9.0
            if abs(dx) / ratio > abs(dy) {
                dy = (dy < 0 ? -1 : 1) * abs(dx) / ratio
            } else {
                dx = (dx < 0 ? -1 : 1) * abs(dy) * ratio
            }
        }
        return CGRect(x: min(a.x, a.x + dx), y: min(a.y, a.y + dy), width: abs(dx), height: abs(dy)).integral
    }
}
