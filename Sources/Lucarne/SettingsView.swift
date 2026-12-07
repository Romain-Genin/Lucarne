import AppKit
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

final class SettingsWindowController {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "Lucarne"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject private var zone = ShareZone.shared
    @State private var screenGranted = ScreenPermission.isGranted
    @State private var axGranted = AXPermission.isTrusted
    @State private var launchAtLogin = LoginItem.isEnabled
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            // En-tête : état et bouton principal
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Lucarne").font(.title3.weight(.semibold))
                        HStack(spacing: 6) {
                            Circle()
                                .fill(zone.isSharing ? Color.red : Color.secondary.opacity(0.5))
                                .frame(width: 8, height: 8)
                            Text(zone.isSharing ? "Partage en cours" : "Partage arrêté")
                                .font(.callout)
                                .foregroundColor(.secondary)
                        }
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
                .padding(.vertical, 4)
            }

            // Zone
            Section {
                ZonePreview(zone: zone.rect, screen: zone.screen)
                    .frame(height: 130)
                    .padding(.vertical, 4)
                HStack(spacing: 8) {
                    Text("Position")
                    Spacer()
                    ForEach(ZonePreset.allCases) { preset in
                        Button(preset.title) { zone.apply(preset) }
                    }
                    Button {
                        ShareController.shared.editZone()
                    } label: {
                        Label("Ajuster…", systemImage: "crop")
                    }
                }
                LabeledContent("Taille") {
                    Text("\(Int(zone.rect.width)) × \(Int(zone.rect.height)) pt")
                        .monospacedDigit()
                }
                LabeledContent("Écran") {
                    Text(zone.screen?.localizedName ?? "—")
                }
            } header: {
                Text("Zone partagée")
            }

            // Déplacer / redimensionner à la souris
            Section {
                Toggle("Activer", isOn: $zone.handleEnabled)
                Picker("Touches", selection: $zone.handleModifier) {
                    ForEach(HandleModifier.allCases) { modifier in
                        Text(modifier.label).tag(modifier)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!zone.handleEnabled)
                HStack(spacing: 10) {
                    KeyCaps(keys: zone.handleModifier.parts)
                    Text("Maintenez ces touches : la zone apparaît. Glissez-la pour la déplacer, tirez un bord ou un coin pour la redimensionner (⇧ pour une forme libre).")
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .opacity(zone.handleEnabled ? 1 : 0.45)
            } header: {
                Text("Ajuster la zone à la souris")
            } footer: {
                Text("Fonctionne aussi pendant un partage : les participants voient la zone suivre en direct.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            // Options
            Section {
                Toggle("Afficher le cadre rouge autour de la zone", isOn: $zone.showBorder)
                Toggle("Montrer le pointeur aux participants", isOn: $zone.showCursor)
            } header: {
                Text("Options")
            } footer: {
                Text("Le cadre n'est visible que de vous : il n'apparaît jamais dans le partage.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            // Mode d'emploi
            Section {
                StepRow(number: 1, text: "Démarrez le partage de la zone", keys: AppDelegate.toggleCombo.parts)
                StepRow(number: 2, text: "Dans Meet : Présenter → Une fenêtre → « \(ShareController.windowTitle) »", keys: nil)
                StepRow(number: 3, text: "Glissez dans la zone ce que vous voulez montrer, ou placez-y la fenêtre active",
                        keys: AppDelegate.placeCombo.parts)
            } header: {
                Text("Avec Google Meet")
            } footer: {
                Text("Les participants voient la zone en direct, au format 16:9. Tout ce qui est en dehors reste privé.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            // Autorisations
            Section {
                LabeledContent("Enregistrement de l'écran") {
                    if screenGranted {
                        Label("Autorisé", systemImage: "checkmark.circle.fill").foregroundColor(.green)
                    } else {
                        Button("Autoriser…") {
                            ScreenPermission.request()
                            ScreenPermission.openSettings()
                        }
                    }
                }
                LabeledContent("Accessibilité (pour placer les fenêtres)") {
                    if axGranted {
                        Label("Autorisé", systemImage: "checkmark.circle.fill").foregroundColor(.green)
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
                Text("Autorisations et démarrage")
            } footer: {
                if !screenGranted {
                    Text("Après avoir autorisé l'enregistrement de l'écran, quittez puis relancez Lucarne.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 760)
        .onReceive(timer) { _ in
            screenGranted = ScreenPermission.isGranted
            axGranted = AXPermission.isTrusted
        }
    }
}

/// Miniature de l'écran avec la zone en rouge
struct ZonePreview: View {
    let zone: CGRect
    let screen: NSScreen?

    var body: some View {
        let frame = screen?.frame ?? zone
        Canvas { context, size in
            guard frame.width > 0, frame.height > 0 else { return }
            let scale = min(size.width / frame.width, size.height / frame.height)
            let width = frame.width * scale
            let height = frame.height * scale
            let origin = CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
            let screenRect = CGRect(origin: origin, size: CGSize(width: width, height: height))
            let screenPath = Path(roundedRect: screenRect, cornerRadius: 6)
            context.fill(screenPath, with: .color(Color.primary.opacity(0.08)))
            context.stroke(screenPath, with: .color(Color.primary.opacity(0.25)), lineWidth: 1)

            let zoneRect = CGRect(x: origin.x + (zone.minX - frame.minX) * scale,
                                  y: origin.y + (frame.maxY - zone.maxY) * scale,
                                  width: zone.width * scale,
                                  height: zone.height * scale)
            let zonePath = Path(roundedRect: zoneRect, cornerRadius: 3)
            context.fill(zonePath, with: .color(Color.red.opacity(0.18)))
            context.stroke(zonePath, with: .color(Color.red), lineWidth: 2)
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
                .frame(width: 20, height: 20)
                .background { Circle().fill(Color.accentColor) }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let keys = keys {
                KeyCaps(keys: keys)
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
