import AppKit
import Combine

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Positions prédéfinies de la zone (16:9, pleine hauteur)
enum ZonePreset: String, CaseIterable, Identifiable {
    case center, left, right

    var id: String { rawValue }

    var title: String {
        switch self {
        case .center: return "Centre"
        case .left: return "Gauche"
        case .right: return "Droite"
        }
    }
}

/// Touches à maintenir pour déplacer / redimensionner la zone à la souris
enum HandleModifier: String, CaseIterable, Identifiable {
    case optionCommand, controlOption, controlCommand, controlOptionCommand

    var id: String { rawValue }

    var flags: NSEvent.ModifierFlags {
        switch self {
        case .optionCommand: return [.option, .command]
        case .controlOption: return [.control, .option]
        case .controlCommand: return [.control, .command]
        case .controlOptionCommand: return [.control, .option, .command]
        }
    }

    var label: String {
        switch self {
        case .optionCommand: return "⌥⌘"
        case .controlOption: return "⌃⌥"
        case .controlCommand: return "⌃⌘"
        case .controlOptionCommand: return "⌃⌥⌘"
        }
    }

    /// Touches séparées, pour l'affichage en « touches de clavier »
    var parts: [String] { label.map { String($0) } }
}

/// Zone de l'écran diffusée pendant un partage (Google Meet, Zoom…).
final class ShareZone: ObservableObject {
    static let shared = ShareZone()
    /// La zone ou ses options ont changé
    static let didChange = Notification.Name("LucarneShareZoneDidChange")
    /// Le partage a démarré ou s'est arrêté
    static let sharingDidChange = Notification.Name("LucarneSharingDidChange")

    private let defaults = UserDefaults.standard

    @Published var isSharing = false {
        didSet {
            if isSharing != oldValue {
                NotificationCenter.default.post(name: ShareZone.sharingDidChange, object: nil)
            }
        }
    }
    @Published var showBorder: Bool {
        didSet {
            defaults.set(showBorder, forKey: "zoneShowBorder")
            notify()
        }
    }
    @Published var showCursor: Bool {
        didSet {
            defaults.set(showCursor, forKey: "zoneShowCursor")
            notify()
        }
    }
    /// Déplacement / redimensionnement à la souris avec les touches de modification
    @Published var handleEnabled: Bool {
        didSet { defaults.set(handleEnabled, forKey: "zoneHandleEnabled") }
    }
    @Published var handleModifier: HandleModifier {
        didSet { defaults.set(handleModifier.rawValue, forKey: "zoneHandleModifier") }
    }
    /// Vrai tant que les poignées sont affichées (le cadre rouge est alors masqué)
    @Published var isAdjusting = false {
        didSet {
            if isAdjusting != oldValue { notify() }
        }
    }
    /// Cadre de la zone, en coordonnées Cocoa globales
    @Published private(set) var rect: CGRect = .zero

    private init() {
        let d = UserDefaults.standard
        _showBorder = Published(wrappedValue: d.object(forKey: "zoneShowBorder") as? Bool ?? true)
        _showCursor = Published(wrappedValue: d.object(forKey: "zoneShowCursor") as? Bool ?? true)
        _handleEnabled = Published(wrappedValue: d.object(forKey: "zoneHandleEnabled") as? Bool ?? true)
        _handleModifier = Published(wrappedValue: HandleModifier(rawValue: d.string(forKey: "zoneHandleModifier") ?? "")
                                        ?? .optionCommand)
        rect = resolveSavedRect()
    }

    /// Écran le plus large (l'écran ultra-large, typiquement)
    static var defaultScreen: NSScreen? {
        NSScreen.screens.max { $0.frame.width < $1.frame.width }
    }

    var screen: NSScreen? {
        rect.isEmpty ? ShareZone.defaultScreen : ScreenMath.screen(forAX: ScreenMath.toAX(rect))
    }

    /// `persist: false` pendant un glissement (mise à jour en direct sans écrire les préférences)
    func setRect(_ newRect: CGRect, persist: Bool = true) {
        rect = newRect.integral
        if persist { save() }
        notify()
    }

    func apply(_ preset: ZonePreset) {
        guard let target = screen ?? ShareZone.defaultScreen else { return }
        setRect(ShareZone.presetRect(preset, on: target))
    }

    /// À appeler quand la configuration des écrans change
    func reload() {
        rect = resolveSavedRect()
        notify()
    }

    /// 16:9 sur toute la hauteur utile de l'écran (ou toute la largeur si l'écran est plus étroit)
    static func presetRect(_ preset: ZonePreset, on screen: NSScreen) -> CGRect {
        let area = screen.visibleFrame
        var height = area.height
        var width = height * 16 / 9
        if width > area.width {
            width = area.width
            height = width * 9 / 16
        }
        let y = area.midY - height / 2
        let x: CGFloat
        switch preset {
        case .center: x = area.midX - width / 2
        case .left: x = area.minX
        case .right: x = area.maxX - width
        }
        return CGRect(x: x, y: y, width: width, height: height).integral
    }

    // MARK: Persistance (relative à l'écran, pour survivre aux changements d'arrangement)

    private func resolveSavedRect() -> CGRect {
        if let name = defaults.string(forKey: "zoneScreen"),
           let unit = defaults.array(forKey: "zoneUnit") as? [Double], unit.count == 4,
           let screen = NSScreen.screens.first(where: { $0.localizedName == name }) {
            let f = screen.frame
            let height = CGFloat(unit[3]) * f.height
            return CGRect(x: f.minX + CGFloat(unit[0]) * f.width,
                          y: f.maxY - CGFloat(unit[1]) * f.height - height,
                          width: CGFloat(unit[2]) * f.width,
                          height: height).integral
        }
        guard let screen = ShareZone.defaultScreen else { return .zero }
        return ShareZone.presetRect(.center, on: screen)
    }

    private func save() {
        guard let screen = screen else { return }
        let f = screen.frame
        defaults.set(screen.localizedName, forKey: "zoneScreen")
        defaults.set([Double((rect.minX - f.minX) / f.width),
                      Double((f.maxY - rect.maxY) / f.height),
                      Double(rect.width / f.width),
                      Double(rect.height / f.height)], forKey: "zoneUnit")
    }

    private func notify() {
        NotificationCenter.default.post(name: ShareZone.didChange, object: nil)
    }
}
