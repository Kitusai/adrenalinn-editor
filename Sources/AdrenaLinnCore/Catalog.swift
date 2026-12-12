import Foundation

/// Preset d'usine, d'après le livret « Preset & Drumbeat Listing » (logiciel 3.0.0, 2007).
public struct CatalogPreset: Codable {
    public let n: Int
    public let name: String
    /// Rôle du footswitch EFFECT, tel qu'écrit dans le livret.
    public let effect: String
    public let pdl1: String
    public let pdl2: String
    public let cat: String
    public let desc: String
}

public struct CatalogDrumbeat: Codable {
    public let n: Int
    public let name: String
    public let tempo: Int?
    public let loud: String
    public let cat: String
}

/// Noms d'usine des 200 presets et 200 drumbeats (190-199 : emplacements vides).
public struct ALCatalog {
    public let presets: [Int: CatalogPreset]
    public let drumbeats: [Int: CatalogDrumbeat]

    /// Bundle des ressources. Dans l'application fabriquée par make-app.sh, il est dans Contents/Resources,
    /// où l'accesseur Bundle.module de SwiftPM ne le cherche pas (il plantait sur tout autre Mac que celui
    /// de la compilation). Avec `swift run`, il est à côté de l'exécutable.
    static var resourceBundle: Bundle? {
        let name = "EditeurAdrenaLinn_AdrenaLinnCore.bundle"
        let places = [Bundle.main.resourceURL, Bundle.main.bundleURL,
                      Bundle.main.executableURL?.deletingLastPathComponent()]
        for case let dir? in places {
            if let b = Bundle(url: dir.appendingPathComponent(name)) { return b }
        }
        return nil
    }

    public static func load() throws -> ALCatalog {
        guard let bundle = resourceBundle else {
            throw ALError.invalid("Ressources (EditeurAdrenaLinn_AdrenaLinnCore.bundle) introuvables.")
        }
        func data(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json") else {
                throw ALError.invalid("Ressource \(name).json introuvable.")
            }
            return try Data(contentsOf: url)
        }
        let p = try JSONDecoder().decode([CatalogPreset].self, from: data("presets"))
        let d = try JSONDecoder().decode([CatalogDrumbeat].self, from: data("drums"))
        return ALCatalog(presets: Dictionary(p.map { ($0.n, $0) }, uniquingKeysWith: { a, _ in a }),
                         drumbeats: Dictionary(d.map { ($0.n, $0) }, uniquingKeysWith: { a, _ in a }))
    }

    public func presetName(_ n: Int) -> String {
        presets[n]?.name ?? (n >= 190 ? L("(vide)") : "?")
    }

    public func drumbeatName(_ n: Int) -> String {
        drumbeats[n]?.name ?? (n >= 190 ? L("(vide)") : "?")
    }
}
