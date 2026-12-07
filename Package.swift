// swift-tools-version:5.9
// Permet d'ouvrir le projet dans Xcode (File > Open… > ce dossier) pour l'édition et l'autocomplétion.
// Pour obtenir une vraie app (.app, sans icône dans le Dock), utiliser ./build.sh.
import PackageDescription

let package = Package(
    name: "Lucarne",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Lucarne", path: "Sources/Lucarne"),
    ]
)
