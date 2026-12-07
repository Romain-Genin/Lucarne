import AppKit

// Lucarne — partage d'une zone 16:9 de l'écran (pratique sur un écran ultra-large).
// Application de la barre des menus, sans icône dans le Dock (LSUIElement).

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
