// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EditeurAdrenaLinn",
    platforms: [.macOS(.v12)],
    products: [
        .executable(name: "AdrenaLinn", targets: ["AdrenaLinn"]),
        .executable(name: "AdrenaLinnDiag", targets: ["AdrenaLinnDiag"]),
        .executable(name: "AdrenaLinnChecks", targets: ["AdrenaLinnChecks"])
    ],
    targets: [
        // Logique pure : encodage 7 bits, messages SysEx Roger Linn Design, structures
        // (preset, drumbeat, système), client, catalogue des noms d'usine. Aucune dépendance à CoreMIDI.
        .target(name: "AdrenaLinnCore",
                resources: [.copy("Resources/presets.json"), .copy("Resources/drums.json")]),
        // Application « AdrenaLinn III Editor » (SwiftUI + CoreMIDI).
        .executableTarget(name: "AdrenaLinn", dependencies: ["AdrenaLinnCore"]),
        // Outil de diagnostic en console (CoreMIDI), en lecture seule.
        .executableTarget(name: "AdrenaLinnDiag", dependencies: ["AdrenaLinnCore"]),
        // Vérifications sans matériel (sans XCTest : fonctionne avec les seuls Command Line Tools).
        .executableTarget(name: "AdrenaLinnChecks", dependencies: ["AdrenaLinnCore"])
    ]
)
