import AppKit

/// Coopération avec Corral, l'autre app de la même famille.
/// Chaque app publie dans ses préférences les raccourcis qu'elle a réellement enregistrés,
/// et lit ceux de l'autre pour refuser un raccourci déjà pris et signaler les touches
/// maintenues en commun. Si Corral n'a jamais été lancé, rien n'est vérifié.
enum Sibling {
    static let name = "Corral"
    static let bundleID = "local.corral.app"

    private static var defaults: UserDefaults? {
        guard let d = UserDefaults(suiteName: bundleID), d.object(forKey: "didLaunchBefore") != nil else { return nil }
        return d
    }

    /// Raccourcis globaux enregistrés par Corral
    static var registeredCombos: [KeyCombo] {
        guard let data = defaults?.data(forKey: "registeredHotKeys"),
              let combos = try? JSONDecoder().decode([KeyCombo].self, from: data) else { return [] }
        return combos
    }

    /// Touches maintenues par Corral pour déplacer les fenêtres (« controlCommand »…), nil si désactivé
    static var heldModifier: String? {
        guard let d = defaults else { return nil }
        let enabled = d.object(forKey: "dragEnabled") as? Bool ?? true
        return enabled ? (d.string(forKey: "dragModifier") ?? "controlCommand") : nil
    }

    /// Publie les raccourcis de Lucarne pour que Corral puisse les éviter
    static func publish(registered combos: [KeyCombo]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(combos), forKey: "registeredHotKeys")
    }
}
