import AppKit
import ApplicationServices
import Carbon

/// Élément de menu qui exécute une closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, image: NSImage? = nil, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(ClosureMenuItem.run), keyEquivalent: "")
        target = self
        self.image = image
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    @objc private func run() {
        handler()
    }
}

enum Icons {
    /// Écran ultra-large avec la zone 16:9 au centre (image « gabarit », s'adapte au thème)
    static func statusBar() -> NSImage {
        let image = NSImage(size: NSSize(width: 24, height: 14), flipped: true) { rect in
            let screen = rect.insetBy(dx: 0.75, dy: 2)
            let frame = NSBezierPath(roundedRect: screen, xRadius: 2.5, yRadius: 2.5)
            frame.lineWidth = 1.2
            NSColor.black.setStroke()
            frame.stroke()

            let zoneHeight = screen.height - 4
            let zoneWidth = zoneHeight * 16 / 9
            let zone = CGRect(x: screen.midX - zoneWidth / 2, y: screen.minY + 2, width: zoneWidth, height: zoneHeight)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: zone, xRadius: 1.2, yRadius: 1.2).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    static func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let toggleCombo = KeyCombo(kVK_ANSI_S, KeyCombo.ctrlOpt)
    static let placeCombo = KeyCombo(kVK_ANSI_P, KeyCombo.ctrlOpt)

    private var statusItem: NSStatusItem!
    private let settingsWindow = SettingsWindowController()
    private let zoneHandles = ZoneHandleController()

    // MARK: Cycle de vie

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = Icons.statusBar()
            button.toolTip = "Lucarne"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        let hotKeys = HotKeyCenter.shared
        hotKeys.register(AppDelegate.toggleCombo) { ShareController.shared.toggle() }
        hotKeys.register(AppDelegate.placeCombo) { ShareController.shared.placeFocusedWindow() }

        NotificationCenter.default.addObserver(self, selector: #selector(sharingChanged),
                                               name: ShareZone.sharingDidChange, object: nil)
        _ = ShareController.shared // suit les changements d'écrans dès le lancement
        zoneHandles.start()

        if !UserDefaults.standard.bool(forKey: "didLaunchBefore") {
            UserDefaults.standard.set(true, forKey: "didLaunchBefore")
            settingsWindow.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ShareController.shared.stop()
        HotKeyCenter.shared.unregisterAll()
    }

    /// Menu principal invisible (app sans Dock) : permet ⌘W et ⌘Q dans la fenêtre de réglages.
    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Fermer la fenêtre", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quitter Lucarne", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }

    /// Icône rouge pendant le partage
    @objc private func sharingChanged() {
        statusItem.button?.contentTintColor = ShareZone.shared.isSharing ? .systemRed : nil
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let zone = ShareZone.shared
        let sharing = zone.isSharing

        let state = NSMenuItem(title: sharing ? "● Partage en cours" : "Partage arrêté", action: nil, keyEquivalent: "")
        state.isEnabled = false
        menu.addItem(state)
        if sharing {
            let hint = NSMenuItem(title: "Dans Meet : Présenter → Une fenêtre → « \(ShareController.windowTitle) »",
                                  action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }
        menu.addItem(.separator())

        let toggle = ClosureMenuItem(sharing ? "Arrêter le partage" : "Démarrer le partage",
                                     image: Icons.symbol(sharing ? "stop.circle" : "record.circle")) {
            ShareController.shared.toggle()
        }
        setKeyEquivalent(AppDelegate.toggleCombo, on: toggle)
        menu.addItem(toggle)

        let place = ClosureMenuItem("Placer la fenêtre active dans la zone",
                                    image: Icons.symbol("arrow.down.right.and.arrow.up.left")) {
            ShareController.shared.placeFocusedWindow()
        }
        setKeyEquivalent(AppDelegate.placeCombo, on: place)
        menu.addItem(place)
        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem("Ajuster la zone…", image: Icons.symbol("crop")) {
            ShareController.shared.editZone()
        })
        if zone.handleEnabled {
            let tip = NSMenuItem(title: "Astuce : maintenez \(zone.handleModifier.label) pour déplacer la zone à la souris",
                                 action: nil, keyEquivalent: "")
            tip.isEnabled = false
            menu.addItem(tip)
        }
        let presets = NSMenuItem(title: "Position de la zone", action: nil, keyEquivalent: "")
        presets.image = Icons.symbol("rectangle.center.inset.filled")
        let presetsMenu = NSMenu()
        for preset in ZonePreset.allCases {
            presetsMenu.addItem(ClosureMenuItem("\(preset.title) (16:9, pleine hauteur)") {
                ShareZone.shared.apply(preset)
            })
        }
        presets.submenu = presetsMenu
        menu.addItem(presets)
        menu.addItem(.separator())

        let border = ClosureMenuItem("Afficher le cadre rouge") { ShareZone.shared.showBorder.toggle() }
        border.state = zone.showBorder ? .on : .off
        menu.addItem(border)
        let cursor = ClosureMenuItem("Montrer le pointeur aux participants") { ShareZone.shared.showCursor.toggle() }
        cursor.state = zone.showCursor ? .on : .off
        menu.addItem(cursor)
        menu.addItem(.separator())

        let settings = ClosureMenuItem("Réglages et aide…", image: Icons.symbol("gearshape")) { [weak self] in
            self?.settingsWindow.show()
        }
        settings.keyEquivalent = ","
        menu.addItem(settings)
        let quit = ClosureMenuItem("Quitter Lucarne", image: Icons.symbol("power")) { NSApp.terminate(nil) }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func setKeyEquivalent(_ combo: KeyCombo, on item: NSMenuItem) {
        guard let key = KeyNames.menuEquivalent(for: combo.keyCode) else { return }
        item.keyEquivalent = key
        item.keyEquivalentModifierMask = combo.cocoaFlags
    }
}
