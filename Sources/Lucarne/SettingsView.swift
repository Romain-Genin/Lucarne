import AppKit
import Carbon
import Combine
import ServiceManagement
import SwiftUI

/// Lancement à l'ouverture de session (macOS 13+)
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Lucarne : lancement au démarrage impossible : \(error.localizedDescription)")
        }
    }
}

// MARK: - Fenêtre

enum SettingsPane: String, CaseIterable, Identifiable {
    case share, zone, mouse, shortcuts, general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .share: return "Partage"
        case .zone: return "Zone"
        case .mouse: return "Souris"
        case .shortcuts: return "Raccourcis"
        case .general: return "Général"
        }
    }

    var subtitle: String {
        switch self {
        case .share: return "Démarrer le partage et le présenter dans Meet"
        case .zone: return "Position, taille et affichage de la zone partagée"
        case .mouse: return "Déplacer et redimensionner la zone à la souris"
        case .shortcuts: return "Raccourcis globaux et touches de l'éditeur"
        case .general: return "Autorisations, démarrage et confidentialité"
        }
    }

    var symbol: String {
        switch self {
        case .share: return "record.circle.fill"
        case .zone: return "rectangle.center.inset.filled"
        case .mouse: return "cursorarrow.motionlines"
        case .shortcuts: return "command"
        case .general: return "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .share: return .red
        case .zone: return .blue
        case .mouse: return .purple
        case .shortcuts: return .orange
        case .general: return .gray
        }
    }
}

final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var pane: SettingsPane = .share
}

final class SettingsWindowController {
    private var window: NSWindow?

    func show(pane: SettingsPane? = nil) {
        if let pane = pane { SettingsNavigation.shared.pane = pane }
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "Lucarne"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 780, height: 580))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject private var navigation = SettingsNavigation.shared

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detail
        }
        .frame(width: 780, height: 580)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer().frame(height: 46) // place des boutons de fenêtre
            ForEach(SettingsPane.allCases) { pane in
                SidebarRow(pane: pane, selected: navigation.pane == pane)
                    .contentShape(Rectangle())
                    .onTapGesture { navigation.pane = pane }
            }
            Spacer()
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 20, height: 20)
                Text("Lucarne \(appVersion)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
        .frame(width: 210)
        .frame(maxHeight: .infinity)
        .background { VisualEffect(material: .sidebar) }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(pane: navigation.pane)
                .padding(.horizontal, 28)
                .padding(.top, 34)
                .padding(.bottom, 2)
            Group {
                switch navigation.pane {
                case .share: SharePane()
                case .zone: ZonePane()
                case .mouse: MousePane()
                case .shortcuts: ShortcutsPane()
                case .general: GeneralPane()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private var appVersion: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
}

// MARK: - Composants

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
    }
}

/// Pastille colorée avec un symbole, comme dans Réglages Système
struct PaneIcon: View {
    let pane: SettingsPane
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: pane.symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(pane.tint.gradient)
            }
    }
}

struct SidebarRow: View {
    let pane: SettingsPane
    let selected: Bool

    var body: some View {
        HStack(spacing: 9) {
            PaneIcon(pane: pane)
            Text(pane.title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundColor(selected ? .white : .primary)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(selected ? Color.accentColor : Color.clear)
        }
    }
}

struct PaneHeader: View {
    let pane: SettingsPane

    var body: some View {
        HStack(spacing: 12) {
            PaneIcon(pane: pane, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(pane.title).font(.title2.weight(.semibold))
                Text(pane.subtitle).font(.callout).foregroundColor(.secondary)
            }
        }
    }
}

/// Touches dessinées comme sur un clavier
struct KeyCaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .frame(minWidth: 22, minHeight: 22)
                    .padding(.horizontal, key.count > 1 ? 5 : 0)
                    .background {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.primary.opacity(0.18), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(0.1), radius: 0.5, x: 0, y: 1)
            }
        }
    }
}

struct StatusPill: View {
    let ok: Bool
    let okText: String
    let koText: String

    var body: some View {
        Label(ok ? okText : koText,
              systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .font(.callout.weight(.medium))
            .foregroundColor(ok ? .green : .orange)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                Capsule().fill((ok ? Color.green : Color.orange).opacity(0.15))
            }
    }
}

/// Miniature de l'écran avec la zone
struct ZonePreview: View {
    let zone: CGRect
    let screen: NSScreen?
    var highlight: Color = .red

    var body: some View {
        let frame = screen?.frame ?? zone
        Canvas { context, size in
            guard frame.width > 0, frame.height > 0 else { return }
            let scale = min(size.width / frame.width, size.height / frame.height)
            let width = frame.width * scale
            let height = frame.height * scale
            let origin = CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
            let screenRect = CGRect(origin: origin, size: CGSize(width: width, height: height))
            let screenPath = Path(roundedRect: screenRect, cornerRadius: 5)
            context.fill(screenPath, with: .color(Color.primary.opacity(0.08)))
            context.stroke(screenPath, with: .color(Color.primary.opacity(0.25)), lineWidth: 1)

            let zoneRect = CGRect(x: origin.x + (zone.minX - frame.minX) * scale,
                                  y: origin.y + (frame.maxY - zone.maxY) * scale,
                                  width: zone.width * scale,
                                  height: zone.height * scale)
            let zonePath = Path(roundedRect: zoneRect, cornerRadius: 3)
            context.fill(zonePath, with: .color(highlight.opacity(0.2)))
            context.stroke(zonePath, with: .color(highlight), lineWidth: 2)
        }
    }
}

struct StepRow: View {
    let number: Int
    let text: String
    let keys: [String]?

    var body: some View {
        HStack(spacing: 10) {
            Text("\(number)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background { Circle().fill(Color.accentColor) }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let keys = keys {
                KeyCaps(keys: keys)
            }
        }
        .padding(.vertical, 2)
    }
}

struct GestureCard: View {
    let symbol: String
    let title: String
    let keys: [String]
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.accentColor)
                Spacer()
                KeyCaps(keys: keys)
            }
            Text(title).font(.headline)
            Text(detail)
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        }
    }
}

struct ShortcutRow: View {
    let symbol: String
    let title: String
    let keys: [String]

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundColor(.accentColor)
                .frame(width: 22)
            Text(title)
            Spacer()
            KeyCaps(keys: keys)
        }
    }
}

// MARK: - Partage

struct SharePane: View {
    @ObservedObject private var zone = ShareZone.shared
    @ObservedObject private var shortcuts = ShortcutStore.shared
    @State private var screenGranted = ScreenPermission.isGranted
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    ZonePreview(zone: zone.rect, screen: zone.screen,
                                highlight: zone.isSharing ? Color.red : Color.accentColor)
                        .frame(height: 120)
                    HStack(spacing: 12) {
                        Circle()
                            .fill(zone.isSharing ? Color.red : Color.secondary.opacity(0.5))
                            .frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(zone.isSharing ? "Partage en cours" : "Prêt à partager")
                                .font(.title3.weight(.semibold))
                            Text(zone.isSharing
                                 ? "Dans Meet, présentez la fenêtre « \(ShareController.windowTitle) »."
                                 : "Démarrez, puis présentez la fenêtre « \(ShareController.windowTitle) » dans Meet.")
                                .font(.callout)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button {
                            ShareController.shared.toggle()
                        } label: {
                            Label(zone.isSharing ? "Arrêter" : "Démarrer",
                                  systemImage: zone.isSharing ? "stop.fill" : "record.circle")
                                .frame(minWidth: 96)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(zone.isSharing ? Color.red : Color.accentColor)
                        .controlSize(.large)
                    }
                }
                .padding(.vertical, 6)
            }

            if !screenGranted {
                Section {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                        Text("Autorisez « Enregistrement de l'écran », puis quittez et relancez Lucarne.")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Autoriser…") {
                            ScreenPermission.request()
                            ScreenPermission.openSettings()
                        }
                    }
                }
            }

            Section {
                StepRow(number: 1, text: "Démarrez le partage de la zone", keys: shortcuts.combo(for: .toggleShare)?.parts)
                StepRow(number: 2, text: "Dans Meet : Présenter → Une fenêtre → « \(ShareController.windowTitle) »", keys: nil)
                StepRow(number: 3, text: "Glissez dans la zone ce que vous voulez montrer, ou placez-y la fenêtre active",
                        keys: shortcuts.combo(for: .placeWindow)?.parts)
            } header: {
                Text("Avec Google Meet")
            } footer: {
                Text("Les participants voient la zone en direct, au format 16:9. Tout ce qui est en dehors reste privé.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(timer) { _ in screenGranted = ScreenPermission.isGranted }
    }
}

// MARK: - Zone

struct ZonePane: View {
    @ObservedObject private var zone = ShareZone.shared

    var body: some View {
        Form {
            Section {
                ZonePreview(zone: zone.rect, screen: zone.screen)
                    .frame(height: 150)
                    .padding(.vertical, 4)
                LabeledContent("Taille") {
                    Text("\(Int(zone.rect.width)) × \(Int(zone.rect.height)) pt").monospacedDigit()
                }
                LabeledContent("Écran") {
                    Text(zone.screen?.localizedName ?? "—")
                }
            } header: {
                Text("Zone actuelle")
            }

            Section {
                HStack(spacing: 12) {
                    ForEach(ZonePreset.allCases) { preset in
                        PresetCard(preset: preset)
                    }
                }
                .padding(.vertical, 4)
                HStack {
                    Spacer()
                    Button {
                        ShareController.shared.editZone()
                    } label: {
                        Label("Dessiner la zone…", systemImage: "crop")
                    }
                }
            } header: {
                Text("Position")
            } footer: {
                Text("16:9 sur toute la hauteur de l'écran. Pour un réglage libre, dessinez la zone ou maintenez \(zone.handleModifier.label) et glissez-la.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Section {
                Toggle("Afficher le cadre rouge autour de la zone", isOn: $zone.showBorder)
                Toggle("Montrer le pointeur aux participants", isOn: $zone.showCursor)
            } header: {
                Text("Affichage")
            } footer: {
                Text("Le cadre n'est visible que de vous : il n'apparaît jamais dans le partage.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Préréglage cliquable avec sa miniature
struct PresetCard: View {
    let preset: ZonePreset
    @ObservedObject private var zone = ShareZone.shared

    var body: some View {
        let screen = zone.screen ?? ShareZone.defaultScreen
        let rect = screen.map { ShareZone.presetRect(preset, on: $0) } ?? .zero
        let selected = rect == zone.rect

        Button {
            zone.apply(preset)
        } label: {
            VStack(spacing: 6) {
                ZonePreview(zone: rect, screen: screen, highlight: .accentColor)
                    .frame(height: 50)
                Text(preset.title)
                    .font(.callout.weight(selected ? .semibold : .regular))
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Souris

struct MousePane: View {
    @ObservedObject private var zone = ShareZone.shared
    @State private var siblingHeld = Sibling.heldModifier
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Toggle("Déplacer et redimensionner la zone avec les touches de modification", isOn: $zone.handleEnabled)
                Picker("Touches", selection: $zone.handleModifier) {
                    ForEach(HandleModifier.allCases) { modifier in
                        Text(modifier.rawValue == siblingHeld ? "\(modifier.label) (\(Sibling.name))" : modifier.label)
                            .tag(modifier)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!zone.handleEnabled)
                if zone.handleEnabled, let held = siblingHeld, held == zone.handleModifier.rawValue {
                    let alternative = HandleModifier.allCases.first { $0.rawValue != held } ?? .optionCommand
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                        Text("\(Sibling.name) utilise aussi \(zone.handleModifier.label) pour déplacer les fenêtres.")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Utiliser \(alternative.label)") { zone.handleModifier = alternative }
                    }
                }
            }

            Section {
                HStack(alignment: .top, spacing: 12) {
                    GestureCard(symbol: "arrow.up.and.down.and.arrow.left.and.right",
                                title: "Déplacer",
                                keys: zone.handleModifier.parts,
                                detail: "Maintenez les touches et glissez la zone, même vers un autre écran.")
                    GestureCard(symbol: "arrow.up.left.and.arrow.down.right",
                                title: "Redimensionner",
                                keys: zone.handleModifier.parts,
                                detail: "Tirez un bord ou un coin : la zone garde le format 16:9.")
                    GestureCard(symbol: "rectangle.dashed",
                                title: "Forme libre",
                                keys: zone.handleModifier.parts + ["⇧"],
                                detail: "Ajoutez ⇧ pendant le redimensionnement pour ignorer le 16:9.")
                }
                .padding(.vertical, 4)
                .opacity(zone.handleEnabled ? 1 : 0.45)
            } header: {
                Text("Gestes")
            } footer: {
                Text("Relâchez les touches pour terminer. Pendant un partage, les participants voient la zone suivre en direct.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(timer) { _ in siblingHeld = Sibling.heldModifier }
    }
}

// MARK: - Raccourcis

struct ShortcutsPane: View {
    @ObservedObject private var zone = ShareZone.shared
    @ObservedObject private var shortcuts = ShortcutStore.shared

    var body: some View {
        Form {
            Section {
                ForEach(LucarneAction.allCases, id: \.self) { action in
                    HStack(spacing: 10) {
                        Image(systemName: action.symbol)
                            .foregroundColor(.accentColor)
                            .frame(width: 22)
                        Text(action.title)
                        if shortcuts.unavailable.contains(action.rawValue) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                                .help("Raccourci déjà utilisé par une autre app : choisissez-en un autre.")
                        }
                        Spacer()
                        KeyComboRecorder(action: action)
                    }
                }
                ShortcutRow(symbol: "hand.draw", title: "Déplacer / redimensionner la zone",
                            keys: zone.handleModifier.parts + ["glisser"])
            } header: {
                Text("Partout")
            } footer: {
                HStack {
                    Text("Cliquez sur un raccourci pour le changer. Ceux de \(Sibling.name) sont refusés pour éviter les conflits.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Rétablir") { shortcuts.reset() }
                        .controlSize(.small)
                }
            }

            Section {
                ShortcutRow(symbol: "pencil.tip", title: "Dessiner une nouvelle zone", keys: ["glisser"])
                ShortcutRow(symbol: "rectangle.dashed", title: "Forme libre (sinon 16:9)", keys: ["⇧"])
                ShortcutRow(symbol: "arrow.up.left.and.arrow.down.right", title: "Agrandir / réduire", keys: ["molette"])
                ShortcutRow(symbol: "align.horizontal.center", title: "Centrer", keys: ["C"])
                ShortcutRow(symbol: "rectangle.center.inset.filled", title: "16:9 pleine hauteur", keys: ["F"])
                ShortcutRow(symbol: "checkmark.circle", title: "Valider", keys: ["↩"])
                ShortcutRow(symbol: "xmark.circle", title: "Annuler", keys: ["esc"])
            } header: {
                Text("Dans l'éditeur de zone")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Général

struct GeneralPane: View {
    @State private var screenGranted = ScreenPermission.isGranted
    @State private var axGranted = AXPermission.isTrusted
    @State private var launchAtLogin = LoginItem.isEnabled
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Lucarne").font(.title3.weight(.semibold))
                        Text("Version \(appVersion)").font(.callout).foregroundColor(.secondary)
                    }
                    Spacer()
                    StatusPill(ok: screenGranted, okText: "Prête", koText: "Autorisation requise")
                }
                .padding(.vertical, 4)
            }

            Section {
                LabeledContent("Enregistrement de l'écran") {
                    if screenGranted {
                        Text("Autorisé").foregroundColor(.secondary)
                    } else {
                        Button("Autoriser…") {
                            ScreenPermission.request()
                            ScreenPermission.openSettings()
                        }
                    }
                }
                LabeledContent("Accessibilité (placer les fenêtres)") {
                    if axGranted {
                        Text("Autorisé").foregroundColor(.secondary)
                    } else {
                        Button("Autoriser…") {
                            AXPermission.prompt()
                            AXPermission.openSettings()
                        }
                    }
                }
                Toggle("Ouvrir Lucarne à l'ouverture de session", isOn: Binding(
                    get: { launchAtLogin },
                    set: { value in
                        LoginItem.set(value)
                        launchAtLogin = LoginItem.isEnabled
                    }
                ))
            } header: {
                Text("Système")
            } footer: {
                if !screenGranted {
                    Text("Après avoir autorisé l'enregistrement de l'écran, quittez puis relancez Lucarne.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            Section {
                Label("Aucune donnée collectée ni transmise, aucune connexion réseau.", systemImage: "lock.shield")
                Label("La zone n'est ni enregistrée ni envoyée par Lucarne : seule votre app de visio la diffuse, pendant que vous la présentez.",
                      systemImage: "eye.slash")
            } header: {
                Text("Confidentialité")
            }
        }
        .formStyle(.grouped)
        .onReceive(timer) { _ in
            screenGranted = ScreenPermission.isGranted
            axGranted = AXPermission.isTrusted
        }
    }
}

/// Bouton qui enregistre la prochaine combinaison de touches.
struct KeyComboRecorder: View {
    let action: LucarneAction
    @ObservedObject private var store = ShortcutStore.shared
    @State private var recording = false
    @State private var monitor: Any?
    @State private var warning: String?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if recording { stop() } else { start() }
            } label: {
                Group {
                    if let warning = warning {
                        Text(warning)
                            .font(.callout)
                            .foregroundColor(.orange)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                    } else if recording {
                        Text("Tapez le raccourci…")
                            .font(.callout)
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                    } else if let combo = store.combo(for: action) {
                        KeyCaps(keys: combo.parts)
                    } else {
                        Text("Aucun")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                    }
                }
                .frame(minWidth: 130, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay {
                if recording {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.accentColor, lineWidth: 1.5)
                }
            }
            .help("Cliquez puis tapez une combinaison (Échap pour annuler)")

            Button {
                store.setCombo(nil, for: action)
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .opacity(store.combo(for: action) == nil ? 0 : 1)
            .disabled(store.combo(for: action) == nil)
            .help("Retirer le raccourci")
        }
        .onDisappear { stop() }
    }

    private func start() {
        // Sinon les raccourcis déjà enregistrés seraient interceptés par Carbon
        HotKeyCenter.shared.unregisterAll()
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stop()
                return nil
            }
            let modifiers = KeyCombo.carbonModifiers(from: event.modifierFlags)
            if modifiers & UInt32(cmdKey | controlKey | optionKey) == 0 {
                NSSound.beep() // au moins ⌘, ⌃ ou ⌥
                return nil
            }
            let combo = KeyCombo(keyCode: UInt32(event.keyCode), modifiers: modifiers)
            if Sibling.registeredCombos.contains(combo) {
                NSSound.beep()
                stop()
                warning = "Déjà utilisé par \(Sibling.name)"
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { warning = nil }
                return nil
            }
            store.setCombo(combo, for: action)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            NotificationCenter.default.post(name: ShortcutStore.didChange, object: nil)
        }
    }
}
