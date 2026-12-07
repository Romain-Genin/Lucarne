import AppKit

/// Fenêtre transparente plein écran (éditeur de zone).
final class OverlayWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    static func make(for screen: NSScreen) -> OverlayWindow {
        let window = OverlayWindow(contentRect: screen.frame, styleMask: [.borderless],
                                   backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.acceptsMouseMovedEvents = true
        window.isMovable = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.alphaValue = 0
        return window
    }
}

/// Vue qui ne capte pas la souris
class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Barre d'aide (touches dessinées comme sur un clavier + texte), centrée en bas de `area`
func drawHintBar(_ items: [(key: String?, text: String)], in area: CGRect) {
    let textAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.85),
    ]
    let keyAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
        .foregroundColor: NSColor.white,
    ]
    let pieces: [(key: NSAttributedString?, text: NSAttributedString)] = items.map { item in
        (key: item.key.map { NSAttributedString(string: $0, attributes: keyAttributes) },
         text: NSAttributedString(string: item.text, attributes: textAttributes))
    }

    let keyHeight: CGFloat = 20
    let keyPadding: CGFloat = 6
    let keyTextSpacing: CGFloat = 6
    let itemSpacing: CGFloat = 18
    func keyWidth(_ key: NSAttributedString) -> CGFloat { max(key.size().width + keyPadding * 2, keyHeight) }

    var total: CGFloat = 0
    for (i, piece) in pieces.enumerated() {
        if let key = piece.key { total += keyWidth(key) + keyTextSpacing }
        total += piece.text.size().width
        if i < pieces.count - 1 { total += itemSpacing }
    }

    let height: CGFloat = 36
    let bar = CGRect(x: (area.midX - total / 2 - 18).rounded(), y: area.minY + 22, width: total + 36, height: height)
    let barPath = NSBezierPath(roundedRect: bar, xRadius: height / 2, yRadius: height / 2)
    NSColor.black.withAlphaComponent(0.6).setFill()
    barPath.fill()
    NSColor.white.withAlphaComponent(0.12).setStroke()
    barPath.lineWidth = 1
    barPath.stroke()

    var x = bar.minX + 18
    for piece in pieces {
        if let key = piece.key {
            let width = keyWidth(key)
            let keyRect = CGRect(x: x, y: bar.midY - keyHeight / 2, width: width, height: keyHeight)
            let keyPath = NSBezierPath(roundedRect: keyRect, xRadius: 5, yRadius: 5)
            NSColor.white.withAlphaComponent(0.16).setFill()
            keyPath.fill()
            NSColor.white.withAlphaComponent(0.3).setStroke()
            keyPath.stroke()
            let keySize = key.size()
            key.draw(at: CGPoint(x: keyRect.midX - keySize.width / 2, y: keyRect.midY - keySize.height / 2))
            x += width + keyTextSpacing
        }
        let textSize = piece.text.size()
        piece.text.draw(at: CGPoint(x: x, y: bar.midY - textSize.height / 2))
        x += textSize.width + itemSpacing
    }
}

/// Boîtes de dialogue simples
enum Dialogs {
    static func confirm(title: String, message: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Annuler")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func message(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
