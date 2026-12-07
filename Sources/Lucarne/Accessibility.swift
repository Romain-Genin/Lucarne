import AppKit
import ApplicationServices

/// Autorisation « Accessibilité », indispensable pour déplacer les fenêtres des autres apps.
enum AXPermission {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Affiche la demande système (tant que l'app n'est pas encore dans la liste)
    static func prompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

private func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    return value
}

private func axElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
    guard let value = axValue(element, attribute),
          CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}

/// Fenêtre d'une autre application, pilotée via l'API d'accessibilité.
final class ManagedWindow {
    let element: AXUIElement
    let pid: pid_t

    init(element: AXUIElement, pid: pid_t) {
        self.element = element
        self.pid = pid
    }

    // MARK: Récupération

    /// Fenêtre active de l'application au premier plan
    static func focused() -> ManagedWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 1.0)
        if let window = axElement(appElement, kAXFocusedWindowAttribute)
            ?? axElement(appElement, kAXMainWindowAttribute) {
            return ManagedWindow(element: window, pid: app.processIdentifier)
        }
        return nil
    }

    /// Fenêtre située sous un point (coordonnées AX)
    static func at(axPoint point: CGPoint) -> ManagedWindow? {
        let systemWide = AXUIElementCreateSystemWide()
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success,
              let element = hit else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != getpid() else { return nil }

        var current: AXUIElement? = element
        for _ in 0..<25 {
            guard let el = current else { break }
            if (axValue(el, kAXRoleAttribute) as? String) == (kAXWindowRole as String) {
                return ManagedWindow(element: el, pid: pid)
            }
            if let window = axElement(el, kAXWindowAttribute) {
                return ManagedWindow(element: window, pid: pid)
            }
            current = axElement(el, kAXParentAttribute)
        }
        return nil
    }

    /// Toutes les fenêtres d'une application
    static func windows(of app: NSRunningApplication) -> [ManagedWindow] {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 1.0)
        guard let list = axValue(appElement, kAXWindowsAttribute) as? [AXUIElement] else { return [] }
        return list.map { ManagedWindow(element: $0, pid: app.processIdentifier) }
    }

    // MARK: Attributs

    var title: String? { axValue(element, kAXTitleAttribute) as? String }

    var isMinimized: Bool { (axValue(element, kAXMinimizedAttribute) as? Bool) ?? false }

    var isStandard: Bool {
        (axValue(element, kAXSubroleAttribute) as? String) == (kAXStandardWindowSubrole as String)
    }

    var position: CGPoint? {
        guard let value = axValue(element, kAXPositionAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    var size: CGSize? {
        guard let value = axValue(element, kAXSizeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }

    /// Cadre de la fenêtre en coordonnées AX
    var frame: CGRect? {
        guard let p = position, let s = size else { return nil }
        return CGRect(origin: p, size: s)
    }

    // MARK: Actions

    func setPosition(_ point: CGPoint) {
        var p = point
        guard let value = AXValueCreate(.cgPoint, &p) else { return }
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
    }

    func setSize(_ size: CGSize) {
        var s = size
        guard let value = AXValueCreate(.cgSize, &s) else { return }
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
    }

    /// Taille → position → taille : nécessaire quand la fenêtre change d'écran
    /// (macOS contraint la taille à l'écran sur lequel la fenêtre se trouve encore).
    func setFrame(_ rect: CGRect) {
        withoutEnhancedUserInterface {
            setSize(rect.size)
            setPosition(rect.origin)
            setSize(rect.size)
        }
    }

    func raise() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    /// Met la fenêtre au premier plan et active son application
    func focus() {
        raise()
        NSRunningApplication(processIdentifier: pid)?.activate(options: [])
    }

    /// Certaines apps (Chrome, Electron…) animent chaque changement quand
    /// « AXEnhancedUserInterface » est actif : on le coupe le temps du déplacement.
    private func withoutEnhancedUserInterface(_ body: () -> Void) {
        let app = AXUIElementCreateApplication(pid)
        let attribute = "AXEnhancedUserInterface" as CFString
        var value: CFTypeRef?
        let enabled = AXUIElementCopyAttributeValue(app, attribute, &value) == .success && (value as? Bool) == true
        if enabled { AXUIElementSetAttributeValue(app, attribute, kCFBooleanFalse) }
        body()
        if enabled { AXUIElementSetAttributeValue(app, attribute, kCFBooleanTrue) }
    }
}
