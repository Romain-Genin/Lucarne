import AppKit

/// Tant que les touches choisies (⌥⌘ par défaut) sont maintenues, la zone apparaît avec des poignées :
/// on la glisse pour la déplacer, on tire un bord ou un coin pour la redimensionner.
///
/// Les touches sont lues en continu (`NSEvent.modifierFlags`), ce qui ne demande aucune autorisation.
/// Le panneau est « non activant » : cliquer dedans n'active pas Lucarne et ne change pas
/// l'application au premier plan.
final class ZoneHandleController {
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var panel: NSPanel?
    private var handleView: ZoneHandleView?
    private var heldSince: Date?

    func start() {
        guard timer == nil else { return }
        // Sans cela, la mise en veille des apps inactives (App Nap) ralentirait la détection des touches
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                         reason: "Détection des touches pour ajuster la zone")
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        if handleView?.isDragging == true { return } // on termine d'abord le glissement

        let zone = ShareZone.shared
        let flags = NSEvent.modifierFlags.intersection([.command, .option, .control, .shift])
        let held = zone.handleEnabled
            && !zone.rect.isEmpty
            && flags.subtracting(.shift) == zone.handleModifier.flags

        if held {
            if heldSince == nil { heldSince = Date() }
            // Petit délai : un raccourci clavier rapide (⌥⌘H…) ne fait pas clignoter la zone
            if panel == nil, let since = heldSince, Date().timeIntervalSince(since) > 0.15 {
                show()
            }
        } else {
            heldSince = nil
            if panel != nil { hide() }
        }
    }

    private func show() {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let view = ZoneHandleView(frame: .zero)
        view.controller = self
        panel.contentView = view
        panel.setFrame(ZoneHandleView.panelFrame(for: ShareZone.shared.rect), display: true)
        panel.orderFrontRegardless()

        self.panel = panel
        handleView = view
        ShareZone.shared.isAdjusting = true
    }

    private func hide() {
        panel?.orderOut(nil)
        panel = nil
        handleView = nil
        ShareZone.shared.isAdjusting = false
    }

    /// Appelé pendant le glissement (`final: false`) puis au relâchement (`final: true`)
    func update(rect: CGRect, final: Bool) {
        panel?.setFrame(ZoneHandleView.panelFrame(for: rect), display: true)
        ShareZone.shared.setRect(rect, persist: final)
    }
}

final class ZoneHandleView: NSView {
    enum Handle {
        case move, left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight
    }

    /// Marge autour de la zone, pour pouvoir attraper les bords de l'extérieur
    static let margin: CGFloat = 14
    static let minSize = CGSize(width: 320, height: 180)

    weak var controller: ZoneHandleController?
    private(set) var isDragging = false
    private var activeHandle: Handle = .move
    private var startRect: CGRect = .zero
    private var startMouse: CGPoint = .zero

    static func panelFrame(for zone: CGRect) -> CGRect {
        zone.insetBy(dx: -margin, dy: -margin)
    }

    private var zoneRect: CGRect {
        bounds.insetBy(dx: ZoneHandleView.margin, dy: ZoneHandleView.margin)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self,
                                       userInfo: nil))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Dessin

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill(using: .copy)

        let zone = zoneRect
        let body = NSBezierPath(roundedRect: zone, xRadius: 6, yRadius: 6)
        NSColor.systemRed.withAlphaComponent(isDragging ? 0.16 : 0.1).setFill()
        body.fill()
        body.lineWidth = 3
        NSColor.systemRed.setStroke()
        body.stroke()

        // Poignées : coins (ronds) et milieux des bords (pilules)
        let corners = [CGPoint(x: zone.minX, y: zone.minY), CGPoint(x: zone.maxX, y: zone.minY),
                       CGPoint(x: zone.minX, y: zone.maxY), CGPoint(x: zone.maxX, y: zone.maxY)]
        for c in corners {
            drawHandle(CGRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14), radius: 7)
        }
        drawHandle(CGRect(x: zone.midX - 18, y: zone.minY - 4, width: 36, height: 8), radius: 4)
        drawHandle(CGRect(x: zone.midX - 18, y: zone.maxY - 4, width: 36, height: 8), radius: 4)
        drawHandle(CGRect(x: zone.minX - 4, y: zone.midY - 18, width: 8, height: 36), radius: 4)
        drawHandle(CGRect(x: zone.maxX - 4, y: zone.midY - 18, width: 8, height: 36), radius: 4)

        drawLabel(in: zone)
    }

    private func drawHandle(_ rect: CGRect, radius: CGFloat) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSColor.white.setFill()
        path.fill()
        path.lineWidth = 2
        NSColor.systemRed.setStroke()
        path.stroke()
    }

    private func drawLabel(in zone: CGRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let text = NSMutableAttributedString(string: "\(Int(zone.width)) × \(Int(zone.height))\n", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
        ])
        text.append(NSAttributedString(string: "Glissez pour déplacer · bords et coins pour redimensionner · ⇧ forme libre", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.85),
            .paragraphStyle: paragraph,
        ]))
        let maxWidth = min(zone.width - 40, 520)
        guard maxWidth > 120 else { return }
        let size = text.boundingRect(with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin], context: nil).size
        let pill = CGRect(x: zone.midX - maxWidth / 2 - 14, y: zone.midY - size.height / 2 - 10,
                          width: maxWidth + 28, height: size.height + 20)
        guard pill.height < zone.height - 20 else { return }
        NSColor.black.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 12, yRadius: 12).fill()
        text.draw(with: CGRect(x: pill.minX + 14, y: pill.minY + 10, width: maxWidth, height: size.height),
                  options: [.usesLineFragmentOrigin], context: nil)
    }

    // MARK: Souris

    private func handle(at p: CGPoint) -> Handle {
        let z = zoneRect
        let corner: CGFloat = 22
        let edge: CGFloat = 14
        if hypot(p.x - z.minX, p.y - z.maxY) < corner { return .topLeft }
        if hypot(p.x - z.maxX, p.y - z.maxY) < corner { return .topRight }
        if hypot(p.x - z.minX, p.y - z.minY) < corner { return .bottomLeft }
        if hypot(p.x - z.maxX, p.y - z.minY) < corner { return .bottomRight }
        if abs(p.x - z.minX) < edge { return .left }
        if abs(p.x - z.maxX) < edge { return .right }
        if abs(p.y - z.maxY) < edge { return .top }
        if abs(p.y - z.minY) < edge { return .bottom }
        return .move
    }

    private func cursor(for handle: Handle) -> NSCursor {
        switch handle {
        case .move: return isDragging ? .closedHand : .openHand
        case .left, .right: return .resizeLeftRight
        case .top, .bottom: return .resizeUpDown
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .crosshair
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard !isDragging else { return }
        cursor(for: handle(at: convert(event.locationInWindow, from: nil))).set()
    }

    override func mouseDown(with event: NSEvent) {
        activeHandle = handle(at: convert(event.locationInWindow, from: nil))
        startRect = ShareZone.shared.rect
        startMouse = NSEvent.mouseLocation
        isDragging = true
        cursor(for: activeHandle).set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let mouse = NSEvent.mouseLocation
        var rect = ZoneHandleView.adjusted(startRect, handle: activeHandle,
                                           dx: mouse.x - startMouse.x, dy: mouse.y - startMouse.y,
                                           free: event.modifierFlags.contains(.shift))
        // La zone reste dans l'écran sous le pointeur (on peut la faire passer d'un écran à l'autre)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            let f = screen.frame
            rect.size.width = min(rect.width, f.width)
            rect.size.height = min(rect.height, f.height)
            rect.origin.x = clamp(rect.origin.x, f.minX, f.maxX - rect.width)
            rect.origin.y = clamp(rect.origin.y, f.minY, f.maxY - rect.height)
        }
        controller?.update(rect: rect, final: false)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        controller?.update(rect: ShareZone.shared.rect, final: true)
        needsDisplay = true
    }

    /// Nouveau cadre après un glissement (coordonnées Cocoa, y vers le haut).
    /// Sans `free`, la zone garde le format 16:9.
    static func adjusted(_ r: CGRect, handle: Handle, dx: CGFloat, dy: CGFloat, free: Bool) -> CGRect {
        if handle == .move { return r.offsetBy(dx: dx, dy: dy).integral }

        var minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY
        switch handle {
        case .left: minX += dx
        case .right: maxX += dx
        case .top: maxY += dy
        case .bottom: minY += dy
        case .topLeft: minX += dx; maxY += dy
        case .topRight: maxX += dx; maxY += dy
        case .bottomLeft: minX += dx; minY += dy
        case .bottomRight: maxX += dx; minY += dy
        case .move: break
        }

        // Taille minimale, en gardant fixe le bord opposé
        let movesLeft = [Handle.left, .topLeft, .bottomLeft].contains(handle)
        let movesBottom = [Handle.bottom, .bottomLeft, .bottomRight].contains(handle)
        if maxX - minX < minSize.width {
            if movesLeft { minX = maxX - minSize.width } else { maxX = minX + minSize.width }
        }
        if maxY - minY < minSize.height {
            if movesBottom { minY = maxY - minSize.height } else { maxY = minY + minSize.height }
        }
        var out = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        guard !free else { return out.integral }

        let ratio: CGFloat = 16.0 / 9.0
        switch handle {
        case .left, .right:
            let height = out.width / ratio
            out = CGRect(x: out.minX, y: r.midY - height / 2, width: out.width, height: height)
        case .top, .bottom:
            let width = out.height * ratio
            out = CGRect(x: r.midX - width / 2, y: out.minY, width: width, height: out.height)
        case .topLeft, .topRight:
            // le bord bas reste fixe
            out.size.height = out.width / ratio
            out.origin.y = r.minY
        case .bottomLeft, .bottomRight:
            // le bord haut reste fixe
            out.size.height = out.width / ratio
            out.origin.y = r.maxY - out.height
        case .move:
            break
        }
        return out.integral
    }
}
