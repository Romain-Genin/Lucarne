import AppKit
import Carbon
import Combine

/// Actions de Lucarne déclenchables par un raccourci global.
enum LucarneAction: String, CaseIterable {
    case toggleShare, placeWindow

    var title: String {
        switch self {
        case .toggleShare: return "Démarrer / arrêter le partage"
        case .placeWindow: return "Placer la fenêtre active dans la zone"
        }
    }

    var symbol: String {
        switch self {
        case .toggleShare: return "record.circle"
        case .placeWindow: return "arrow.down.right.and.arrow.up.left"
        }
    }

    /// ⌃⌥⌘ : la famille ⌃⌥ + lettre est laissée à Corral
    var defaultCombo: KeyCombo {
        switch self {
        case .toggleShare: return KeyCombo(kVK_ANSI_S, KeyCombo.ctrlOptCmd)
        case .placeWindow: return KeyCombo(kVK_ANSI_P, KeyCombo.ctrlOptCmd)
        }
    }

    func perform() {
        switch self {
        case .toggleShare: ShareController.shared.toggle()
        case .placeWindow: ShareController.shared.placeFocusedWindow()
        }
    }
}

/// Raccourcis de Lucarne, persistés dans les préférences.
final class ShortcutStore: ObservableObject {
    static let shared = ShortcutStore()
    static let didChange = Notification.Name("LucarneShortcutsDidChange")

    @Published private(set) var combos: [String: KeyCombo]
    /// Actions dont le raccourci n'a pas pu être enregistré (pris par une autre app)
    @Published var unavailable: Set<String> = []

    private init() {
        var stored: [String: KeyCombo]?
        if let data = UserDefaults.standard.data(forKey: "shortcuts") {
            stored = try? JSONDecoder().decode([String: KeyCombo].self, from: data)
        }
        _combos = Published(wrappedValue: stored ?? ShortcutStore.defaultCombos())
    }

    static func defaultCombos() -> [String: KeyCombo] {
        var result: [String: KeyCombo] = [:]
        for action in LucarneAction.allCases { result[action.rawValue] = action.defaultCombo }
        return result
    }

    func combo(for action: LucarneAction) -> KeyCombo? {
        combos[action.rawValue]
    }

    /// Assigne un raccourci (nil pour le retirer). Un raccourci déjà utilisé est retiré de l'autre action.
    func setCombo(_ combo: KeyCombo?, for action: LucarneAction) {
        var updated = combos
        if let combo = combo {
            for (key, value) in updated where value == combo { updated[key] = nil }
        }
        updated[action.rawValue] = combo
        combos = updated
        persist()
    }

    func reset() {
        combos = ShortcutStore.defaultCombos()
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(combos) {
            UserDefaults.standard.set(data, forKey: "shortcuts")
        }
        NotificationCenter.default.post(name: ShortcutStore.didChange, object: nil)
    }
}
