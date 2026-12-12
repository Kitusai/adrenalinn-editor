import Foundation
import AppKit
import AdrenaLinnCore

/// Nature d'un élément de la bibliothèque.
enum LibraryKind: String, Codable {
    /// `sequence` : la séquence User d'un preset seule (octets 32-63 : niveau sur 7 bits + enveloppe sur le bit 7).
    case preset, drumbeat, sequence
    var fileExtension: String {
        switch self {
        case .preset: return "alpreset"
        case .drumbeat: return "aldrum"
        case .sequence: return "alseq"
        }
    }
    var size: Int {
        switch self {
        case .preset: return ALPreset.size
        case .drumbeat: return ALDrumbeat.size
        case .sequence: return 32
        }
    }
}

/// Preset ou drumbeat enregistré dans un fichier JSON sur le Mac.
struct StoredItem: Codable, Identifiable, Equatable {
    var formatVersion = 1
    var id = UUID()
    var kind: LibraryKind
    var name: String
    var details: String
    var tags: [String]
    var created: Date
    var modified: Date
    /// D'où vient l'élément : « AdrenaLinn P133 », « Tampon du 199 »…
    var origin: String
    /// Résumé lisible (ampli, effet… ou timebase, tempo), pour la liste et la recherche.
    var summary: String
    /// Les octets de la pédale, en hexadécimal.
    var bytes: String
    /// Preset seulement : le drumbeat qui l'accompagnait à l'enregistrement (absent des anciens fichiers et des sauvegardes).
    var drumBytes: String? = nil

    enum CodingKeys: String, CodingKey {
        case formatVersion, id, kind, name, details = "description", tags, created, modified, origin, summary, bytes
        case drumBytes = "drumbeat"
    }

    /// Drumbeat joint à un preset (nil s'il n'y en a pas ou s'il est abîmé).
    var drumData: [UInt8]? {
        guard kind == .preset, let h = drumBytes, let b = bytesFromHex(h), b.count == LibraryKind.drumbeat.size else { return nil }
        return b
    }

    /// Octets décodés (nil si le fichier est abîmé).
    var data: [UInt8]? {
        guard let b = bytesFromHex(bytes), b.count == kind.size else { return nil }
        return b
    }

    static func make(kind: LibraryKind, data: [UInt8], name: String, details: String = "", tags: [String] = [],
                     origin: String, id: UUID = UUID(), created: Date = Date()) -> StoredItem {
        StoredItem(id: id, kind: kind, name: name, details: details, tags: tags, created: created, modified: Date(),
                   origin: origin, summary: summarize(kind, data), bytes: data.hex)
    }

    /// Résumé dans la langue de l'interface (celui du fichier a été écrit dans la langue du moment).
    var displaySummary: String { data.map { Self.summarize(kind, $0) } ?? summary }

    static func summarize(_ kind: LibraryKind, _ data: [UInt8]) -> String {
        switch kind {
        case .preset:
            guard let p = ALPreset(data) else { return "" }
            let effect = Tables.name(Tables.modEffects, p.modEffect)
            let variation = Tables.variationName(effect: p.modEffect, variation: p.b(1))
            return "\(Tables.name(Tables.amps, p.amp)) · \(effect) (\(variation))"
        case .drumbeat:
            guard let d = ALDrumbeat(data) else { return "" }
            return "\(Tables.name(Tables.timebases, d.timebase)) · \(d.tempo) BPM"
        case .sequence:
            let envs = data.filter { $0 & 0x80 != 0 }.count
            return Lf("32 pas · %d enveloppes", envs)
        }
    }
}

/// Lit une chaîne hexadécimale (deux chiffres par octet, séparateurs libres).
func bytesFromHex(_ text: String) -> [UInt8]? {
    let digits = Array(text.filter { $0.isHexDigit })
    guard digits.count % 2 == 0 else { return nil }
    var out: [UInt8] = []
    out.reserveCapacity(digits.count / 2)
    var i = 0
    while i < digits.count {
        guard let b = UInt8(String(digits[i...(i + 1)]), radix: 16) else { return nil }
        out.append(b)
        i += 2
    }
    return out
}

func splitTags(_ s: String) -> [String] {
    s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

/// Dossier de la bibliothèque sur le Mac (choisi par l'utilisateur, mémorisé), sous-dossiers compris.
@MainActor
final class LibraryStore: ObservableObject {
    struct Entry: Identifiable, Equatable {
        var url: URL
        var item: StoredItem
        var id: UUID { item.id }
    }

    @Published var entries: [Entry] = []
    @Published var folder: URL
    @Published var problem: String?

    private let fm = FileManager.default
    /// Clé des réglages où le dossier choisi est mémorisé.
    private let folderKey: String

    /// `folderKey` / `defaultName` : la bibliothèque (« libraryPath », « Editeur AdrenaLinn ») ou les sauvegardes de
    /// la pédale (« backupPath », « Editeur AdrenaLinn - Sauvegardes »), dans deux dossiers distincts.
    /// `legacyName` : nom du dossier des premières versions (en français), repris s'il existe déjà.
    init(folderKey: String = "libraryPath", defaultName: String = "AdrenaLinn Editor Library",
         legacyName: String = "Editeur AdrenaLinn") {
        self.folderKey = folderKey
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
        let legacy = docs.appendingPathComponent(legacyName)
        folder = UserDefaults.standard.string(forKey: folderKey).map { URL(fileURLWithPath: $0) }
            ?? (FileManager.default.fileExists(atPath: legacy.path) ? legacy : docs.appendingPathComponent(defaultName))
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
    }

    /// Sous-dossier d'un élément (vide s'il est à la racine).
    func group(of e: Entry) -> String {
        let parent = e.url.deletingLastPathComponent().standardizedFileURL.path
        let root = folder.standardizedFileURL.path
        return parent == root ? "" : (parent as NSString).lastPathComponent
    }

    private var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    private var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func reload() {
        problem = nil
        var out: [Entry] = []
        var bad: [String] = []
        let exts = [LibraryKind.preset.fileExtension, LibraryKind.drumbeat.fileExtension, LibraryKind.sequence.fileExtension]
        if let walker = fm.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for case let u as URL in walker where exts.contains(u.pathExtension.lowercased()) {
                if let data = try? Data(contentsOf: u), let item = try? decoder.decode(StoredItem.self, from: data) {
                    out.append(Entry(url: u, item: item))
                } else {
                    bad.append(u.lastPathComponent)
                }
            }
        }
        if !bad.isEmpty { problem = Lf("Fichier(s) illisible(s) ignoré(s) : %@", bad.joined(separator: ", ")) }
        entries = out.sorted { $0.item.name.localizedStandardCompare($1.item.name) == .orderedAscending }
    }

    func entries(_ kind: LibraryKind) -> [Entry] { entries.filter { $0.item.kind == kind } }
    func entry(_ id: UUID?) -> Entry? { entries.first { $0.id == id } }

    private func safeName(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/:\\?*\"<>|")
        let t = s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? L("Sans titre") : t
    }

    private func uniqueURL(for item: StoredItem, in dir: URL, excluding: URL? = nil) -> URL {
        let base = safeName(item.name)
        let ext = item.kind.fileExtension
        var url = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var i = 2
        while fm.fileExists(atPath: url.path), url != excluding {
            url = dir.appendingPathComponent("\(base) \(i)").appendingPathExtension(ext)
            i += 1
        }
        return url
    }

    /// Nouveau fichier.
    @discardableResult
    func add(_ s: StoredItem) throws -> Entry {
        let url = uniqueURL(for: s, in: folder)
        try encoder.encode(s).write(to: url, options: .atomic)
        reload()
        return entries.first(where: { $0.id == s.id }) ?? Entry(url: url, item: s)
    }

    /// Plusieurs fichiers d'un coup dans un sous-dossier (import), une seule relecture du dossier.
    @discardableResult
    func addMany(_ items: [StoredItem], subfolder: String, extraFiles: [(String, Data)] = []) throws -> URL {
        let dir = folder.appendingPathComponent(safeName(subfolder))
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for s in items {
            try encoder.encode(s).write(to: uniqueURL(for: s, in: dir), options: .atomic)
        }
        for (name, data) in extraFiles {
            try data.write(to: dir.appendingPathComponent(name), options: .atomic)
        }
        reload()
        return dir
    }

    /// Met un sous-dossier entier à la corbeille (une sauvegarde complète).
    func trashGroup(_ name: String) {
        guard !name.isEmpty else { return }
        do { try fm.trashItem(at: folder.appendingPathComponent(name), resultingItemURL: nil) } catch { problem = error.localizedDescription }
        reload()
    }

    /// Écrase un fichier existant (renomme le fichier si le nom a changé).
    @discardableResult
    func update(_ e: Entry, with s: StoredItem) throws -> Entry {
        var ns = s
        ns.modified = Date()
        var target = e.url
        if safeName(ns.name) != safeName(e.item.name) {
            target = uniqueURL(for: ns, in: e.url.deletingLastPathComponent(), excluding: e.url)
        }
        try encoder.encode(ns).write(to: target, options: .atomic)
        if target != e.url { try? fm.trashItem(at: e.url, resultingItemURL: nil) }
        reload()
        return entries.first(where: { $0.id == ns.id }) ?? Entry(url: target, item: ns)
    }

    func duplicate(_ e: Entry) throws {
        var s = e.item
        s.id = UUID()
        s.name += L(" copie")
        s.created = Date()
        s.modified = Date()
        let url = uniqueURL(for: s, in: e.url.deletingLastPathComponent())
        try encoder.encode(s).write(to: url, options: .atomic)
        reload()
    }

    func trash(_ e: Entry) {
        do { try fm.trashItem(at: e.url, resultingItemURL: nil) } catch { problem = error.localizedDescription }
        reload()
    }

    func reveal(_ e: Entry) { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.prompt = L("Choisir")
        if panel.runModal() == .OK, let url = panel.url {
            folder = url
            UserDefaults.standard.set(url.path, forKey: folderKey)
            reload()
        }
    }
}
