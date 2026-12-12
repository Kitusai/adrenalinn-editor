import Foundation
import AdrenaLinnCore

/// Journal : écran + fichier `Journaux/diag-AAAAMMJJ-HHMMSS.txt` (à m'envoyer).
final class Journal {
    let url: URL
    private let lock = NSLock()
    private var handle: FileHandle?
    private let clock: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()

    init() {
        let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Journaux")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        url = dir.appendingPathComponent("diag-\(f.string(from: Date())).txt")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try? FileHandle(forWritingTo: url)
    }

    /// Texte destiné à l'utilisateur (écran + fichier).
    func say(_ s: String = "") {
        print(s)
        write(s)
    }

    /// Trame MIDI (fichier seulement, sauf mode bavard ou erreur).
    func trace(_ e: ALLogEntry, verbose: Bool) {
        let line = "\(clock.string(from: e.date)) \(e.direction.rawValue) \(e.text)"
        if verbose || e.direction == .error { print("   " + line) }
        write("   " + line)
    }

    private func write(_ s: String) {
        lock.lock()
        handle?.write((s + "\n").data(using: .utf8)!)
        lock.unlock()
    }
}

struct Options {
    var command = "complet"
    var portIn = "Scarlett"
    var portOut = "Scarlett"
    var verbose = false
    var seconds = 20

    init(_ args: [String]) {
        var i = 0
        var positional: [String] = []
        while i < args.count {
            let a = args[i]
            func next() -> String? { i + 1 < args.count ? args[i + 1] : nil }
            switch a {
            case "--port": if let v = next() { portIn = v; portOut = v; i += 1 }
            case "--in": if let v = next() { portIn = v; i += 1 }
            case "--out": if let v = next() { portOut = v; i += 1 }
            case "--secondes": if let v = next(), let s = Int(v) { seconds = s; i += 1 }
            case "-v", "--bavard": verbose = true
            default: positional.append(a)
            }
            i += 1
        }
        if let c = positional.first { command = c }
    }
}

@main
enum AdrenaLinnDiag {
    static let journal = Journal()
    static var catalog: ALCatalog?
    static var results: [(String, Bool, String)] = []

    static func main() async {
        let opt = Options(Array(CommandLine.arguments.dropFirst()))
        let j = journal
        j.say("AdrenaLinn III — diagnostic MIDI (lecture seule) · \(Date())")
        j.say("Commande : \(opt.command)")

        if ["aide", "help", "-h", "--help"].contains(opt.command) { help(); return }

        do { catalog = try ALCatalog.load() } catch { j.say("!! Catalogue non chargé : \(error.localizedDescription)") }

        let transport = CoreMIDITransport()
        let srcs = transport.sources(), dsts = transport.destinations()
        j.say("\nEntrées MIDI : " + (srcs.isEmpty ? "(aucune)" : srcs.map { $0.name }.joined(separator: " | ")))
        j.say("Sorties MIDI : " + (dsts.isEmpty ? "(aucune)" : dsts.map { $0.name }.joined(separator: " | ")))
        if opt.command == "ports" { finish(); return }

        guard let src = srcs.first(where: { $0.name.localizedCaseInsensitiveContains(opt.portIn) }),
              let dst = dsts.first(where: { $0.name.localizedCaseInsensitiveContains(opt.portOut) }) else {
            j.say("\n!! Port « \(opt.portIn) » / « \(opt.portOut) » introuvable. Relancez avec --port \"<nom>\".")
            finish(); return
        }
        j.say("Connexion : entrée « \(src.name) », sortie « \(dst.name) »")

        let client = AdrenaLinnClient(transport: transport)
        client.onLog = { j.trace($0, verbose: opt.verbose) }
        transport.onReceive = { client.receive(bytes: $0) }
        transport.connect(source: src.ref, destination: dst.ref)
        try? await Task.sleep(nanoseconds: 300_000_000)

        do {
            switch opt.command {
            case "complet": try await complete(client)
            case "cadence": try await cadence(client)
            case "sauvegarde": try await backup(client)
            case "ecoute": await listen(client, seconds: opt.seconds)
            default: help()
            }
        } catch {
            j.say("\n!! Erreur : \(error.localizedDescription)")
        }
        transport.disconnect()
        finish()
    }

    static func help() {
        journal.say("""
        Commandes (rien n'est jamais écrit dans l'AdrenaLinn) :
          complet     (défaut) identité, réglages système, tampons preset et drumbeat, contrôle des listes
          cadence     mesure du délai minimal entre une réponse et la requête suivante
          sauvegarde  lit les 200 presets et 200 drumbeats → fichier .syx dans « Sauvegardes »
          ecoute      affiche pendant 20 s les messages reçus (pédales, notes…)
          ports       liste des ports MIDI
        Options : --port Scarlett · --in … --out … · --secondes 20 · -v (affiche toutes les trames)
        """)
    }

    static func finish() {
        let j = journal
        if !results.isEmpty {
            j.say("\n==== RÉSUMÉ ====")
            for (name, ok, detail) in results { j.say("\(ok ? "OK   " : "ÉCHEC") \(name)\(detail.isEmpty ? "" : " — " + detail)") }
        }
        j.say("\nJournal complet : \(j.url.path)")
        j.say("Merci de m'envoyer ce fichier (même si des étapes échouent).")
    }

    static func record(_ name: String, _ ok: Bool, _ detail: String = "") {
        results.append((name, ok, detail))
    }

    static func say(_ lines: [String], indent: String = "    ") {
        for l in lines { journal.say(indent + l) }
    }

    // MARK: - Séquence complète (lecture seule)

    static func complete(_ client: AdrenaLinnClient) async throws {
        let j = journal

        j.say("\n[1] Identity Request")
        if let p = try await client.identity() {
            let fw = AL.firmware(identity: p)
            j.say("    Réponse : \(p.hex)" + (fw.map { " → AdrenaLinn III, logiciel \($0)" } ?? " → appareil inattendu"))
            record("Identity Request", fw != nil, fw.map { "logiciel \($0)" } ?? p.hex)
        } else {
            j.say("    Pas de réponse.")
            record("Identity Request", false, "pas de réponse")
        }

        j.say("\n[2] Réglages système (ID 14 → 15)")
        var system: ALSystem?
        if let d = try await client.readSystem() {
            let s = ALSystem(d)
            system = s
            say(s.describe())
            record("Réglages système", true, "\(d.count) octets (la doc annonce 14)")
        } else {
            j.say("    Pas de réponse.")
            record("Réglages système", false, "pas de réponse")
        }

        j.say("\n[3] Tampon d'édition du preset (ID 10 → 11)")
        var edit: ALPreset?
        if let d = try await client.readPresetEdit() {
            if let p = ALPreset(d) {
                edit = p
                if let n = system?.activePreset { j.say("    Preset actif : \(n) « \(catalog?.presetName(n) ?? "?") »") }
                say(p.describe())
                record("Tampon preset", d.count == ALPreset.size, "\(d.count) octets")
            } else {
                j.say("    Taille inattendue : \(d.count) octets · \(d.hex)")
                record("Tampon preset", false, "\(d.count) octets au lieu de 64")
            }
        } else {
            j.say("    Pas de réponse.")
            record("Tampon preset", false, "pas de réponse")
        }

        j.say("\n[4] Tampon d'édition du drumbeat (ID 12 → 13)")
        if let d = try await client.readDrumbeatEdit() {
            if let b = ALDrumbeat(d) {
                if let n = system?.activeDrumbeat { j.say("    Drumbeat actif : \(n) « \(catalog?.drumbeatName(n) ?? "?") »") }
                say(b.describe())
                record("Tampon drumbeat", d.count == ALDrumbeat.size, "\(d.count) octets")
            } else {
                j.say("    Taille inattendue : \(d.count) octets · \(d.hex)")
                record("Tampon drumbeat", false, "\(d.count) octets au lieu de 44")
            }
        } else {
            j.say("    Pas de réponse.")
            record("Tampon drumbeat", false, "pas de réponse")
        }

        j.say("\n[5] Lecture du preset actif par son numéro (ID 5 → 2), comparée au tampon")
        if let n = system?.activePreset {
            if let r = try await client.readPreset(n), let p = ALPreset(r.data) {
                let same = p == edit
                j.say("    Preset \(n) : \(same ? "identique au tampon" : "DIFFÉRENT du tampon (modifié sans être enregistré ?)")")
                if !same { say(p.describe()) }
                record("Lecture d'un emplacement", true, same ? "identique au tampon" : "différent du tampon")
            } else {
                j.say("    Pas de réponse.")
                record("Lecture d'un emplacement", false, "pas de réponse")
            }
        } else {
            j.say("    (preset actif inconnu : étape sautée)")
        }

        j.say("\n[6] Contrôle des listes : presets d'usine connus, à comparer avec le livret")
        j.say("    (si un preset a été modifié et enregistré, sa ligne peut différer)")
        let sample = [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 16, 17, 18, 19, 20, 22, 23, 24, 25, 29,
                      30, 33, 34, 36, 37, 38, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55,
                      58, 60, 64, 65, 73, 78, 84, 86, 89, 94, 98, 100, 112, 121, 125, 140, 150, 160, 167, 168,
                      175, 176, 178, 180, 184]
        var ok = 0
        for n in sample {
            guard let r = try await client.readPreset(n), let p = ALPreset(r.data) else {
                j.say(String(format: "    P%03d : pas de réponse", n)); continue
            }
            ok += 1
            let c = catalog?.presets[n]
            j.say(String(format: "    P%03d ", n) + "« \(c?.name ?? "?") » [livret : EFFECT \(c?.effect ?? "?") · pédales \(c?.pdl1 ?? "?") / \(c?.pdl2 ?? "?")]")
            j.say("           \(p.summary)")
        }
        record("Contrôle des listes", ok == sample.count, "\(ok)/\(sample.count) presets lus")
    }

    // MARK: - Cadence

    /// Mesure le silence minimal nécessaire entre une réponse et la requête suivante.
    static func cadence(_ client: AdrenaLinnClient) async throws {
        let j = journal
        j.say("\nCadence : 8 demandes du tampon preset à la suite, pour chaque délai après réponse.")
        for t in [0.0, 0.005, 0.015, 0.03, 0.06, 0.1] {
            client.turnaround = t
            var ok = 0
            var times: [Double] = []
            for _ in 0..<8 {
                if let r = try await client.fetch(AL.requestPresetEdit(), reply: AL.ID.presetEdit,
                                                  label: "cadence \(Int(t * 1000)) ms", firstTimeout: 0.8, retries: 0) {
                    ok += 1
                    times.append(r.date.timeIntervalSince(client.lastSent) * 1000)
                }
            }
            let avg = times.isEmpty ? 0 : times.reduce(0, +) / Double(times.count)
            j.say(String(format: "    délai %3d ms : %d/8 réponses · temps de réponse moyen %.0f ms", Int(t * 1000), ok, avg))
            record("Cadence \(Int(t * 1000)) ms", ok == 8, "\(ok)/8")
        }
        client.turnaround = 0.02
    }

    // MARK: - Sauvegarde

    static func backup(_ client: AdrenaLinnClient) async throws {
        let j = journal
        let started = Date()
        var syx: [UInt8] = []
        var summary: [String] = []
        var missing: [String] = []

        j.say("\nLecture des 200 presets…")
        for n in 0..<200 {
            if let r = try await client.readPreset(n), let p = ALPreset(r.data) {
                syx += r.raw
                summary.append(String(format: "P%03d ", n) + "« \(catalog?.presetName(n) ?? "?") » · \(p.summary)")
            } else {
                missing.append("P\(n)")
                summary.append(String(format: "P%03d ", n) + "(pas de réponse)")
            }
            if n % 20 == 19 { j.say("    \(n + 1)/200") }
        }
        j.say("Lecture des 200 drumbeats…")
        for n in 0..<200 {
            if let r = try await client.readDrumbeat(n), let b = ALDrumbeat(r.data) {
                syx += r.raw
                summary.append(String(format: "D%03d ", n) + "« \(catalog?.drumbeatName(n) ?? "?") » · \(b.summary)")
            } else {
                missing.append("D\(n)")
                summary.append(String(format: "D%03d ", n) + "(pas de réponse)")
            }
            if n % 20 == 19 { j.say("    \(n + 1)/200") }
        }

        let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Sauvegardes")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = f.string(from: Date())
        let syxURL = dir.appendingPathComponent("adrenalinn-\(stamp).syx")
        let txtURL = dir.appendingPathComponent("adrenalinn-\(stamp).txt")
        try Data(syx).write(to: syxURL)
        try (summary.joined(separator: "\n") + "\n").write(to: txtURL, atomically: true, encoding: .utf8)

        j.say(String(format: "\nTerminé en %.0f s.", Date().timeIntervalSince(started)))
        j.say("Fichier SysEx : \(syxURL.path) (\(syx.count) octets)")
        j.say("Résumé lisible : \(txtURL.path)")
        j.say("Attention : renvoyer un de ces messages à l'AdrenaLinn écraserait le preset (ou drumbeat) SÉLECTIONNÉ, pas l'emplacement d'origine.")
        record("Sauvegarde", missing.isEmpty, missing.isEmpty ? "400/400" : "manquants : " + missing.joined(separator: " "))
    }

    // MARK: - Écoute

    static func listen(_ client: AdrenaLinnClient, seconds: Int) async {
        let j = journal
        j.say("\nÉcoute pendant \(seconds) s : bougez les pédales, appuyez sur les footswitches…")
        client.onChannelMessage = { m in j.say("    reçu : \(m.hex)") }
        try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
        client.onChannelMessage = nil
    }
}
