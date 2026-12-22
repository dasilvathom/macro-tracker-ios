// swift-tools-version:5.9
// Sert uniquement à tester le calcul et la lecture d'étiquette (`swift test`).
// Pour l'app elle-même, ouvrir MacroTracker.xcodeproj.
import PackageDescription

let package = Package(
    name: "MacroCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    targets: [
        .target(name: "MacroCore", path: "MacroTracker/Core"),
        .testTarget(name: "CoreTests", dependencies: ["MacroCore"], path: "Tests/CoreTests", resources: [.copy("Etiquettes")]),
    ]
)
