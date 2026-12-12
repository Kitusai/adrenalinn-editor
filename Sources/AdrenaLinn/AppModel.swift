import Foundation
import AppKit
import CoreMIDI
import SwiftUI
import AdrenaLinnCore

/// Journal MIDI sur disque, écrit en arrière-plan : il ne touche jamais l'interface.
/// ~/Library/Logs/AdrenaLinn Editor/journal-AAAAMMJJ.txt (un fichier par jour), utile au diagnostic.
final class LogWriter {
    private let queue = DispatchQueue(label: "AdrenaLinn Editor.journal")
    private var handle: FileHandle?
    private let clock: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()

    init() {
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AdrenaLinn Editor")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        let url = dir.appendingPathComponent("journal-\(f.string(from: Date())).txt")
        if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
        handle = try? FileHandle(forWritingTo: url)
        handle?.seekToEndOfFile()
    }

    func write(_ e: ALLogEntry) {
        queue.async {
            let line = "\(self.clock.string(from: e.date)) \(e.direction.rawValue) \(e.text)\n"
            self.handle?.write(line.data(using: .utf8)!)
        }
    }
}

enum Screen: String, CaseIterable, Identifiable {
    case preset = "Preset"
    case drumbeat = "Drumbeat"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .preset: return "slider.horizontal.3"
        case .drumbeat: return "square.grid.3x3.fill"
        }
    }
}

/// Contenu de la colonne de gauche : les emplacements de la pédale ou la bibliothèque du Mac.
enum ListSource: String {
    case pedal, library, backups
}

/// Clé d'un paramètre en attente d'envoi.
struct ParamKey: Hashable {
    let target: ALTarget
    let address: Int
}

@MainActor
final class AppModel: ObservableObject {
    // Connexion
    @Published var sources: [MIDIPortInfo] = []
    @Published var destinations: [MIDIPortInfo] = []
    @Published var selectedSource: MIDIEndpointRef = 0
    @Published var selectedDestination: MIDIEndpointRef = 0
    @Published var connected = false
    @Published var deviceFound = false
    @Published var firmware: String?

    // État de l'AdrenaLinn
    @Published var system: ALSystem?
    /// Tampon d'édition du preset (ce qui sonne).
    @Published var preset: ALPreset?
    /// Contenu enregistré de l'emplacement du preset actif (pour savoir s'il a été modifié).
    @Published var storedPreset: ALPreset?
    @Published var drumbeat: ALDrumbeat?
    @Published var storedDrumbeat: ALDrumbeat?

    // Interface
    @Published var screen: Screen = .preset
    @Published var busy = false
    @Published var progress = ""
    @Published var errorMessage: String?
    @Published var notice: String?
    /// Changement d'emplacement demandé alors que des modifications ne sont pas enregistrées.
    @Published var pendingSelection: (screen: Screen, number: Int)?
    @Published var autoRefresh = UserDefaults.standard.object(forKey: "autoRefresh") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoRefresh, forKey: "autoRefresh") }
    }
    @Published var listSource: ListSource = .pedal
    /// Élément de la bibliothèque chargé dans le tampon du preset (ou drumbeat) 199.
    @Published var loadedPresetID: UUID?
    @Published var loadedDrumbeatID: UUID?
    /// Chargement demandé alors que des modifications ne sont pas enregistrées.
    @Published var pendingLibraryLoad: LibraryStore.Entry?
    /// Drumbeat en marche (d'après les commandes envoyées d'ici : la pédale ne le signale pas).
    @Published var drumPlaying = false
    /// Boost en service (il n'est pas enregistré dans le preset : état tenu ici).
    @Published var boostOn = false
    let logWriter = LogWriter()
    /// Bibliothèque de l'utilisateur (ses créations), illimitée.
    let library = LibraryStore()
    /// Sauvegardes complètes de la pédale, dans un dossier à part.
    let backups = LibraryStore(folderKey: "backupPath", defaultName: "AdrenaLinn Editor Backups",
                               legacyName: "Editeur AdrenaLinn - Sauvegardes")
    /// Une opération longue (sauvegarde de la pédale) peut être annulée.
    @Published var cancellable = false
    /// Message d'information discret, qui s'efface seul (affiché en haut de la fenêtre principale et de la fenêtre Drumbeat).
    @Published var toast: String?
    private var toastTask: Task<Void, Never>?

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !Task.isCancelled { self.toast = nil }
        }
    }
    private var cancelRequested = false

    /// Emplacement de travail : la bibliothèque se charge dans son tampon (sans écrire en mémoire).
    static let workSlot = 199

    let catalog: ALCatalog?
    let transport = CoreMIDITransport()
    let client: AdrenaLinnClient

    // File des opérations (une seule à la fois), envois de paramètres, relecture périodique
    private var tail: Task<Void, Never>?
    private var queued = 0
    private var pending: [ParamKey: Int] = [:]
    private var pendingOrder: [ParamKey] = []
    private var flushTask: Task<Void, Never>?
    private var lastLocalEdit = Date.distantPast

    // Glissement de curseur en cours : les valeurs partent vers la pédale mais la fenêtre n'est
    // redessinée qu'au lâcher (redessiner tout l'écran à chaque pixel rendait les curseurs lents et imprécis).
    private var liveDepth = 0
    private var livePreset: ALPreset?
    private var liveDrumbeat: ALDrumbeat?
    private var liveSystem: ALSystem?

    func beginLive() { liveDepth += 1 }

    func endLive() {
        liveDepth = max(0, liveDepth - 1)
        guard liveDepth == 0 else { return }
        if let p = livePreset { livePreset = nil; if p != preset { preset = p } }
        if let d = liveDrumbeat { liveDrumbeat = nil; if d != drumbeat { drumbeat = d } }
        if let y = liveSystem { liveSystem = nil; if y != system { system = y } }
    }
    private var pollTask: Task<Void, Never>?
    /// Suit l'horloge MIDI envoyée par la pédale, pour la barre de progression.
    let clockTracker = ClockTracker()

    init() {
        catalog = try? ALCatalog.load()
        client = AdrenaLinnClient(transport: transport)
        let c = client
        let clock = clockTracker
        transport.onReceive = { bytes in
            if bytes.contains(where: { $0 >= 0xF8 }) { clock.feed(bytes) }
            c.receive(bytes: bytes)
        }
        clock.onPosition = { Playhead.shared.columns = $0 }
        clock.onRunning = { [weak self] r in
            guard let self = self, self.drumPlaying != r else { return }
            self.drumPlaying = r
        }
        transport.onSetupChanged = { [weak self] in
            DispatchQueue.main.async { self?.refreshPorts() }
        }
        let writer = logWriter
        client.onLog = { entry in writer.write(entry) }
        LiveEdit.begin = { [weak self] in self?.beginLive() }
        LiveEdit.end = { [weak self] in self?.endLive() }
        if catalog == nil { errorMessage = L("Les noms d'usine (presets.json, drums.json) sont introuvables.") }
        refreshPorts()
        if selectedSource != 0 && selectedDestination != 0 {
            connect()
            readAll()
        }
        startPolling()
    }

    // MARK: - Noms

    var activePreset: Int { system?.activePreset ?? 0 }
    var activeDrumbeat: Int { system?.activeDrumbeat ?? 0 }
    /// Élément chargé dans le 199, qu'il vienne de la bibliothèque ou d'une sauvegarde.
    var loadedPresetEntry: LibraryStore.Entry? {
        activePreset == Self.workSlot ? anyEntry(loadedPresetID) : nil
    }
    var loadedDrumbeatEntry: LibraryStore.Entry? {
        activeDrumbeat == Self.workSlot ? anyEntry(loadedDrumbeatID) : nil
    }

    func anyEntry(_ id: UUID?) -> LibraryStore.Entry? { library.entry(id) ?? backups.entry(id) }

    /// L'élément chargé vient-il d'une sauvegarde (qu'on ne modifie jamais) ?
    func isBackup(_ e: LibraryStore.Entry?) -> Bool { e.map { backups.entry($0.id) != nil } ?? false }

    /// Modifié par rapport à sa source : le fichier de la bibliothèque s'il y en a un, sinon l'emplacement de la pédale.
    var presetDirty: Bool {
        guard let p = preset else { return false }
        if let e = loadedPresetEntry { return e.item.data != p.bytes }
        return storedPreset != nil && p != storedPreset
    }
    var drumbeatDirty: Bool {
        guard let d = drumbeat else { return false }
        if let e = loadedDrumbeatEntry { return e.item.data != d.bytes }
        return storedDrumbeat != nil && d != storedDrumbeat
    }

    func presetName(_ n: Int) -> String { catalog?.presetName(n) ?? "" }
    func drumbeatName(_ n: Int) -> String { catalog?.drumbeatName(n) ?? "" }
    func presetCategory(_ n: Int) -> String { n >= 190 ? L("Libres") : (catalog?.presets[n]?.cat ?? "") }
    func drumbeatCategory(_ n: Int) -> String { n >= 190 ? L("Libres") : (catalog?.drumbeats[n]?.cat ?? "") }

    // MARK: - Ports

    func refreshPorts() {
        sources = transport.sources()
        destinations = transport.destinations()
        func pick(_ list: [MIDIPortInfo], current: MIDIEndpointRef, key: String) -> MIDIEndpointRef {
            if current != 0, list.contains(where: { $0.ref == current }) { return current }
            if let name = UserDefaults.standard.string(forKey: key), let m = list.first(where: { $0.name == name }) { return m.ref }
            // Une seule interface MIDI branchée : c'est forcément elle.
            if list.count == 1 { return list[0].ref }
            return 0
        }
        selectedSource = pick(sources, current: selectedSource, key: "srcName")
        selectedDestination = pick(destinations, current: selectedDestination, key: "dstName")
        if connected { connect() }
    }

    func connect() {
        transport.connect(source: selectedSource, destination: selectedDestination)
        connected = selectedDestination != 0 && selectedSource != 0
        let src = sources.first(where: { $0.ref == selectedSource })?.name ?? "—"
        let dst = destinations.first(where: { $0.ref == selectedDestination })?.name ?? "—"
        UserDefaults.standard.set(src, forKey: "srcName")
        UserDefaults.standard.set(dst, forKey: "dstName")
        log(ALLogEntry(.info, Lf("Connexion — entrée : %@ · sortie : %@", src, dst)))
    }

    // MARK: - File des opérations

    /// Exécute `work` après les opérations déjà demandées. Avec un libellé, une bannière s'affiche
    /// et les erreurs sont signalées ; sans libellé (relecture périodique), elles vont au journal.
    private func enqueue(_ label: String?, _ work: @escaping @MainActor () async throws -> Void) {
        let previous = tail
        queued += 1
        tail = Task { @MainActor in
            await previous?.value
            if let l = label { self.busy = true; self.progress = l + "…" }
            do {
                try await work()
            } catch {
                let text = (label.map { $0 + " : " } ?? "") + error.localizedDescription
                self.log(ALLogEntry(.error, text))
                if label != nil { self.errorMessage = text }
            }
            if label != nil { self.busy = false; self.progress = "" }
            self.queued -= 1
        }
    }

    private func pause(_ ms: Int) async {
        try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
    }

    // MARK: - Lecture

    func readAll() {
        deviceFound = false
        enqueue(L("Lecture de l'AdrenaLinn")) {
            try await self.identify()
            try await self.readState(force: true, slots: true)
        }
    }

    private func identify() async throws {
        guard let p = try await client.identity() else {
            throw ALError.invalid(L("l'AdrenaLinn ne répond pas. Vérifiez les câbles MIDI (OUT → IN dans les deux sens) et les ports choisis."))
        }
        firmware = AL.firmware(identity: p)
        deviceFound = true
    }

    /// Relit les réglages système et les deux tampons d'édition.
    /// `force` : applique les tampons même si l'utilisateur vient de modifier quelque chose.
    /// `slots` : relit aussi le contenu enregistré des emplacements actifs.
    private func readState(force: Bool, slots: Bool) async throws {
        let started = Date()
        guard let s = try await client.readSystem() else { throw ALError.invalid(L("pas de réponse aux réglages système.")) }
        let sys = ALSystem(s)
        let presetChanged = sys.activePreset != system?.activePreset
        let drumChanged = sys.activeDrumbeat != system?.activeDrumbeat
        if (force || presetChanged || drumChanged || lastLocalEdit < started.addingTimeInterval(-0.3)) && sys != system {
            system = sys
        }
        if presetChanged && sys.activePreset != Self.workSlot { loadedPresetID = nil }
        if drumChanged && sys.activeDrumbeat != Self.workSlot { loadedDrumbeatID = nil }
        let p = try await client.readPresetEdit().flatMap { ALPreset($0) }
        let d = try await client.readDrumbeatEdit().flatMap { ALDrumbeat($0) }
        if slots || presetChanged, let n = sys.activePreset {
            let sp = try await client.readPreset(n).flatMap { ALPreset($0.data) }
            if sp != storedPreset { storedPreset = sp }
        }
        if slots || drumChanged, let n = sys.activeDrumbeat {
            let sd = try await client.readDrumbeat(n).flatMap { ALDrumbeat($0.data) }
            if sd != storedDrumbeat { storedDrumbeat = sd }
        }
        // Une modification faite ici pendant la lecture l'emporte sur la valeur relue.
        if force || presetChanged || lastLocalEdit < started.addingTimeInterval(-0.3) {
            if let p = p, p != preset { preset = p }
        }
        if force || drumChanged || lastLocalEdit < started.addingTimeInterval(-0.3) {
            if let d = d, d != drumbeat { drumbeat = d }
        }
    }

    /// Relecture périodique : suit les réglages faits sur la pédale elle-même.
    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            while !Task.isCancelled {
                await self.pause(1500)
                // Sécurité : un glissement dont le lâcher n'a pas été reçu ne doit pas figer l'affichage.
                if self.liveDepth > 0, Date().timeIntervalSince(self.lastLocalEdit) > 3 {
                    self.liveDepth = 1
                    self.endLive()
                }
                guard self.autoRefresh, self.connected, self.deviceFound, self.queued == 0, self.liveDepth == 0,
                      self.pendingOrder.isEmpty, Date().timeIntervalSince(self.lastLocalEdit) > 1.5 else { continue }
                self.enqueue(nil) { try await self.readState(force: false, slots: false) }
            }
        }
    }

    // MARK: - Édition du tampon preset (envoi immédiat, paramètre par paramètre)

    func setPreset(_ index: Int, _ value: Int, reread: Bool = false) {
        guard var p = livePreset ?? preset, index >= 0, index < ALPreset.size else { return }
        let v = max(0, min(255, value))
        guard Int(p.bytes[index]) != v else { return }
        p.bytes[index] = UInt8(v)
        if liveDepth > 0 { livePreset = p } else { preset = p }
        queueParam(.preset, index, v)
        if reread { rereadPresetSoon() }
    }

    func setPresetNibble(_ index: Int, high: Bool, _ value: Int) {
        guard let p = livePreset ?? preset else { return }
        setPreset(index, p.withNibble(index, high: high, value))
    }

    func setPresetBit(_ index: Int, bit: Int, _ on: Bool) {
        guard let p = preset else { return }
        setPreset(index, p.withBit(index, bit: bit, on))
    }

    func setFxOrder(_ order: Int) {
        guard let p = preset else { return }
        setPreset(9, (p.b(9) & 0x3F) | ((order & 3) << 6))
    }

    /// Changer d'effet ou de variation modifie d'autres réglages dans la pédale : on relit ensuite.
    func setModEffect(_ effect: Int) {
        setPreset(0, effect, reread: true)
        setPreset(1, 0)
    }

    func setVariation(_ v: Int) { setPreset(1, v, reread: true) }

    /// Pas de la séquence utilisateur (octets 32-63) : niveau 0-99 et enveloppe.
    func setSequenceStep(_ i: Int, level: Int? = nil, envelope: Bool? = nil) {
        guard let p = livePreset ?? preset, i >= 0, i < 32 else { return }
        var b = p.b(32 + i)
        if let l = level { b = (b & 0x80) | max(0, min(99, l)) }
        if let e = envelope { b = e ? b | 0x80 : b & 0x7F }
        setPreset(32 + i, b)
    }

    /// Remplace toute la séquence (outils du séquenceur).
    /// Séquence au hasard, mesurée comme les séquences d'usine : une marche aléatoire entre 10 et 80
    /// (pas de sauts d'un extrême à l'autre), avec quelques silences.
    static func randomSequence() -> [Int] {
        var v = Int.random(in: 25...60)
        return (0..<32).map { _ in
            if Int.random(in: 0..<8) == 0 { return 0 }
            v = min(80, max(10, v + Int.random(in: -22...22)))
            return v
        }
    }

    /// Efface toutes les notes du drumbeat (les sons, volumes et réglages restent).
    func clearDrumbeatNotes() {
        for i in 0..<32 { setDrum(12 + i, 0) }
    }

    /// Met un effet en service ou hors service depuis le voyant de sa rangée (bits de l'octet 9).
    func toggleEffects(bits: [Int]) {
        guard let p = livePreset ?? preset else { return }
        let anyOn = bits.contains { p.isOn($0) }
        for b in bits { setPresetBit(9, bit: b, !anyOn) }
    }

    func setSequence(levels: [Int]? = nil, envelopes: [Bool]? = nil) {
        for i in 0..<32 {
            setSequenceStep(i, level: levels.map { $0[i] }, envelope: envelopes.map { $0[i] })
        }
    }

    // MARK: - Réglages système (en direct, la pédale les mémorise d'elle-même)

    /// La pédale suit l'horloge MIDI reçue (SYNC = In ou I-O) : quand le DAW joue, le tempo réglé ici est ignoré.
    /// Valeurs de SYNC (vérifiées sur la pédale, logiciel 3.0.3) : 0 ---, 1 In, 2 Out, 3 I-O.
    var clockIn: Bool { [1, 3].contains(systemValue(11) ?? 0) }
    /// La pédale envoie son horloge (Out ou I-O) : l'éditeur peut suivre la lecture.
    var clockOut: Bool { [2, 3].contains(systemValue(11) ?? 0) }
    static var clockHelp: String {
        L("Horloge MIDI reçue (réglage SYNC) : quand le DAW ou l'appareil maître joue, la pédale suit son tempo et ce réglage est ignoré.")
    }

    func systemValue(_ i: Int) -> Int? {
        guard let s = system, i < s.bytes.count else { return nil }
        return Int(s.bytes[i])
    }

    func setSystem(_ index: Int, _ value: Int) {
        guard var s = liveSystem ?? system, index >= 0, index < s.bytes.count else { return }
        let v = max(0, min(255, value))
        guard Int(s.bytes[index]) != v else { return }
        s.bytes[index] = UInt8(v)
        if liveDepth > 0 { liveSystem = s } else { system = s }
        queueParam(.system, index, v)
    }

    /// Tempo affiché dans MAIN : celui de la source choisie (système, drumbeat ou preset).
    var mainTempo: Int? {
        switch systemValue(8) {
        case 0: return systemValue(2)
        case 2: return preset?.tempo
        default: return drumbeat?.tempo
        }
    }

    func setMainTempo(_ t: Int) {
        let v = max(30, min(250, t))
        switch systemValue(8) {
        case 0: setSystem(2, v)
        case 2: setPreset(30, v)
        default: setDrum(8, v)
        }
    }

    // MARK: - Commutateurs START et EFFECT

    /// Numéros de CC des « footswitches MIDI » (réglages système 36-45).
    static let footSwitchCCs = [64, 65, 66, 67, 68, 69, 80, 81, 82, 83]

    /// CC que la pédale associe à une fonction (index dans Tables.footSwitchDestinations), s'il y en a un.
    func footSwitchCC(for destination: Int) -> Int? {
        for (k, cc) in Self.footSwitchCCs.enumerated() where systemValue(36 + k) == destination { return cc }
        return nil
    }

    /// Canal MIDI de la pédale (0 = tous : on émet sur le canal 1).
    private var midiChannel: UInt8 {
        let c = systemValue(10) ?? 0
        return UInt8(max(0, min(15, c - 1)))
    }

    private func sendCC(_ cc: Int, _ value: Int, label: String) {
        let bytes: [UInt8] = [0xB0 | midiChannel, UInt8(cc & 0x7F), UInt8(value & 0x7F)]
        Task { @MainActor in
            do { try await self.client.sendRaw(bytes, label: label) }
            catch { self.log(ALLogEntry(.error, error.localizedDescription)) }
        }
    }

    /// START : lance ou arrête le drumbeat. Par le CC associé à Start/Stop (CC 80 d'usine), sinon par MIDI Start/Stop.
    func toggleStart() {
        let start = !drumPlaying
        drumPlaying = start
        if let cc = footSwitchCC(for: 44) {
            sendCC(cc, start ? 127 : 0, label: start ? "START (CC \(cc))" : "STOP (CC \(cc))")
        } else {
            let byte: UInt8 = start ? 0xFA : 0xFC
            Task { @MainActor in try? await self.client.sendRaw([byte], label: start ? "MIDI Start" : "MIDI Stop") }
        }
    }

    /// Éléments commandés par l'Effect Switch du preset : Boost, Ampli, Mod FX, Comp, Delay, Reverb.
    struct EffectParts {
        var boost = false
        var bits: [Int] = []          // bits de l'octet 9
        var supported: Bool { boost || !bits.isEmpty }
    }

    var effectParts: EffectParts {
        guard let p = preset, p.effectSwitch < 36 else { return EffectParts() }
        // Noms français d'origine : la reconnaissance ne dépend pas de la langue de l'interface.
        let name = Tables.name(Tables.effectSwitchFR, p.effectSwitch)
        var parts = EffectParts()
        parts.boost = name.contains("Boost")
        if name.contains("Ampli") { parts.bits.append(1) }
        if name.contains("Mod") { parts.bits.append(0) }
        if name.contains("Comp") { parts.bits.append(2) }
        if name.contains("Delay") { parts.bits.append(3) }
        if name.contains("Reverb") { parts.bits.append(4) }
        return parts
    }

    /// Voyant EFFECT : allumé si l'un des éléments commandés est en service.
    var effectOn: Bool {
        guard let p = preset else { return false }
        let parts = effectParts
        return (parts.boost && boostOn) || parts.bits.contains { p.isOn($0) }
    }

    /// EFFECT : comme le footswitch, coupe tout ce qui est commandé si l'un est en service, sinon met tout en service.
    func pressEffect() {
        let parts = effectParts
        guard parts.supported else { return }
        let target = !effectOn
        for bit in parts.bits { setPresetBit(9, bit: bit, target) }
        if parts.boost {
            boostOn = target
            if let cc = footSwitchCC(for: 2) {
                sendCC(cc, target ? 127 : 0, label: "Boost (CC \(cc))")
            } else {
                log(ALLogEntry(.info, "Aucun CC n'est associé au Boost dans les réglages système."))
            }
        }
    }

    // MARK: - Édition du tampon drumbeat

    func setDrum(_ index: Int, _ value: Int) {
        guard var d = liveDrumbeat ?? drumbeat, index >= 0, index < ALDrumbeat.size else { return }
        let v = max(0, min(255, value))
        guard Int(d.bytes[index]) != v else { return }
        d.bytes[index] = UInt8(v)
        if liveDepth > 0 { liveDrumbeat = d } else { drumbeat = d }
        queueParam(.drumbeat, index, v)
    }

    func setDrumStep(_ drum: Int, _ i: Int, _ v: Int) {
        guard let d = liveDrumbeat ?? drumbeat, i >= 0, i < 32 else { return }
        setDrum(12 + i, d.withStep(drum, i, v))
    }

    // MARK: - Envoi des paramètres (regroupés : un glissement de curseur n'envoie que la dernière valeur)

    private func queueParam(_ target: ALTarget, _ address: Int, _ value: Int) {
        lastLocalEdit = Date()
        let key = ParamKey(target: target, address: address)
        if pending[key] == nil { pendingOrder.append(key) }
        pending[key] = value
        if flushTask == nil {
            flushTask = Task { @MainActor in
                await self.pause(25)
                await self.flush()
            }
        }
    }

    private func flush() async {
        while !pendingOrder.isEmpty {
            let key = pendingOrder.removeFirst()
            guard let v = pending.removeValue(forKey: key) else { continue }
            do {
                try await client.sendRaw(AL.setParameter(key.target, address: key.address, value: v),
                                         label: "Paramètre \(key.target == .preset ? "preset" : (key.target == .drumbeat ? "drumbeat" : "système")) \(key.address) = \(v)")
            } catch {
                log(ALLogEntry(.error, error.localizedDescription))
                if !connected || selectedDestination == 0 { errorMessage = L("Aucune sortie MIDI : ouvrez la connexion en bas à gauche.") }
            }
        }
        flushTask = nil
    }

    private func rereadPresetSoon() {
        Task { @MainActor in
            await self.pause(300)
            while self.flushTask != nil { await self.pause(20) }
            self.enqueue(nil) {
                if let d = try await self.client.readPresetEdit(), let p = ALPreset(d) { self.preset = p }
            }
        }
    }

    /// Relecture manuelle.
    func reread() {
        enqueue(L("Relecture")) {
            if !self.deviceFound { try await self.identify() }
            try await self.readState(force: true, slots: true)
        }
    }

    // MARK: - Changement d'emplacement

    func requestSelect(_ screen: Screen, _ n: Int) {
        let dirty = screen == .preset ? presetDirty : drumbeatDirty
        if dirty { pendingSelection = (screen, n) } else { select(screen, n) }
    }

    func select(_ screen: Screen, _ n: Int) {
        pendingSelection = nil
        if screen == .preset { loadedPresetID = nil } else { loadedDrumbeatID = nil }
        let label = screen == .preset ? Lf("Chargement du preset %d", n) : Lf("Chargement du drumbeat %d", n)
        enqueue(label) {
            let frame = screen == .preset ? AL.selectPreset(n) : AL.selectDrumbeat(n)
            try await self.client.sendRaw(frame, label: label)
            await self.pause(150)
            try await self.readState(force: true, slots: true)
        }
    }

    // MARK: - Bibliothèque du Mac

    func requestLoad(_ e: LibraryStore.Entry) {
        let dirty = e.item.kind == .preset ? (presetDirty || (e.item.drumData != nil && drumbeatDirty)) : drumbeatDirty
        if dirty { pendingLibraryLoad = e } else { load(e) }
    }

    /// Charge un élément de la bibliothèque dans le tampon de l'emplacement 199 : rien n'est écrit en mémoire.
    func load(_ e: LibraryStore.Entry) {
        pendingLibraryLoad = nil
        guard let data = e.item.data else {
            errorMessage = Lf("Le fichier « %@ » est incomplet ou abîmé.", e.url.lastPathComponent)
            return
        }
        let slot = Self.workSlot
        enqueue(Lf("Chargement de « %@ »", e.item.name)) {
            if e.item.kind == .preset {
                if self.activePreset != slot {
                    try await self.client.sendRaw(AL.selectPreset(slot), label: "Sélection du preset \(slot)")
                    await self.pause(150)
                }
                try await self.client.sendRaw(AL.frame(AL.ID.presetEdit, Pack7.encode(data)), label: "Tampon preset ← « \(e.item.name) »")
                await self.pause(80)
                let withDrum = e.item.drumData
                if let drum = withDrum {
                    // Le preset a été enregistré avec son drumbeat : celui-ci va aussi dans le tampon du 199.
                    if self.activeDrumbeat != slot {
                        try await self.client.sendRaw(AL.selectDrumbeat(slot), label: "Sélection du drumbeat \(slot)")
                        await self.pause(150)
                    }
                    try await self.client.sendRaw(AL.frame(AL.ID.drumbeatEdit, Pack7.encode(drum)),
                                                  label: "Tampon drumbeat ← drumbeat de « \(e.item.name) »")
                    self.loadedDrumbeatID = nil
                    await self.pause(80)
                } else if let sys = self.system, sys.bytes.count > 5, sys.bytes[5] == 1, !self.drumbeatDirty,
                   let p = ALPreset(data), p.drumbeat != self.activeDrumbeat {
                    try await self.client.sendRaw(AL.selectDrumbeat(p.drumbeat), label: "Drumbeat associé \(p.drumbeat)")
                    self.loadedDrumbeatID = nil
                    await self.pause(100)
                }
                try await self.readState(force: true, slots: true)
                self.loadedPresetID = e.id
                if withDrum != nil {
                    self.showToast(Lf("Preset « %@ » et son drumbeat chargés dans les mémoires tampons du %03d — rien n'est écrit dans la pédale.",
                                      e.item.name, slot))
                } else {
                    self.showToast(Lf("Preset « %@ » (%@) chargé dans la mémoire tampon du %03d — rien n'est écrit dans la pédale.",
                                      e.item.name, self.isBackup(e) ? L("sauvegarde") : L("bibliothèque"), slot))
                }
            } else {
                if self.activeDrumbeat != slot {
                    try await self.client.sendRaw(AL.selectDrumbeat(slot), label: "Sélection du drumbeat \(slot)")
                    await self.pause(150)
                }
                try await self.client.sendRaw(AL.frame(AL.ID.drumbeatEdit, Pack7.encode(data)), label: "Tampon drumbeat ← « \(e.item.name) »")
                await self.pause(80)
                try await self.readState(force: true, slots: true)
                self.loadedDrumbeatID = e.id
                self.showToast(Lf("Drumbeat « %@ » (%@) chargé dans la mémoire tampon du %03d — rien n'est écrit dans la pédale.",
                                  e.item.name, self.isBackup(e) ? L("sauvegarde") : L("bibliothèque"), slot))
            }
        }
    }

    /// Enregistrer (⌘S) : écrase le fichier chargé. Renvoie false s'il n'y en a pas (il faut « Enregistrer sous… »).
    @discardableResult
    func saveToLibrary(_ kind: LibraryKind) -> Bool {
        let entry = kind == .preset ? loadedPresetEntry : loadedDrumbeatEntry
        // Une sauvegarde de la pédale n'est jamais modifiée : on passe par « Enregistrer sous… ».
        guard let e = entry, library.entry(e.id) != nil, let data = currentData(kind) else { return false }
        var s = e.item
        s.bytes = data.hex
        s.summary = StoredItem.summarize(kind, data)
        if kind == .preset { s.drumBytes = drumbeat?.bytes.hex }
        do {
            let ne = try library.update(e, with: s)
            if kind == .preset { loadedPresetID = ne.id } else { loadedDrumbeatID = ne.id }
        } catch {
            errorMessage = Lf("Enregistrement : %@", error.localizedDescription)
        }
        return true
    }

    /// Enregistrer sous (⇧⌘S) : nouveau fichier, qui devient l'élément chargé s'il est dans le 199.
    func saveAsToLibrary(_ kind: LibraryKind, name: String, details: String, tags: [String]) {
        guard let data = currentData(kind) else { return }
        let n = name.trimmingCharacters(in: .whitespaces).isEmpty ? L("Sans titre") : name
        let origin = kind == .preset ? String(format: "AdrenaLinn P%03d", activePreset) : String(format: "AdrenaLinn D%03d", activeDrumbeat)
        do {
            var item = StoredItem.make(kind: kind, data: data, name: n, details: details, tags: tags, origin: origin)
            // Un preset garde avec lui le drumbeat en cours : on le retrouve tel quel au rechargement.
            if kind == .preset { item.drumBytes = drumbeat?.bytes.hex }
            let e = try library.add(item)
            if kind == .preset, activePreset == Self.workSlot { loadedPresetID = e.id }
            if kind == .drumbeat, activeDrumbeat == Self.workSlot { loadedDrumbeatID = e.id }
        } catch {
            errorMessage = Lf("Enregistrement : %@", error.localizedDescription)
        }
    }

    // MARK: - Séquences (bibliothèque à part, dans le même dossier)

    /// Séquences de la bibliothèque, par ordre alphabétique.
    var sequences: [LibraryStore.Entry] {
        library.entries(.sequence).sorted { $0.item.name.localizedStandardCompare($1.item.name) == .orderedAscending }
    }

    /// Enregistre la séquence User du preset en cours, seule, dans la bibliothèque.
    func saveSequence(name: String) {
        guard let p = preset else { return }
        let data = (0..<32).map { UInt8(p.b(32 + $0)) }
        let n = name.trimmingCharacters(in: .whitespaces).isEmpty ? L("Ma séquence") : name
        do {
            _ = try library.add(StoredItem.make(kind: .sequence, data: data, name: n,
                                                origin: String(format: "AdrenaLinn P%03d", activePreset)))
            showToast(Lf("Séquence « %@ » enregistrée dans la bibliothèque.", n))
        } catch {
            errorMessage = Lf("Enregistrement : %@", error.localizedDescription)
        }
    }

    /// Recopie une séquence de la bibliothèque dans la séquence User du preset en cours (tampon de la pédale).
    func applySequence(_ e: LibraryStore.Entry) {
        guard let data = e.item.data, data.count == 32 else {
            errorMessage = Lf("Le fichier « %@ » est incomplet ou abîmé.", e.url.lastPathComponent)
            return
        }
        setSequence(levels: data.map { Int($0 & 0x7F) }, envelopes: data.map { $0 & 0x80 != 0 })
        showToast(Lf("Séquence « %@ » chargée dans la séquence User du preset en cours.", e.item.name))
    }

    func updateInfo(_ e: LibraryStore.Entry, name: String, details: String, tags: [String]) {
        var s = e.item
        s.name = name.trimmingCharacters(in: .whitespaces).isEmpty ? e.item.name : name
        s.details = details
        s.tags = tags
        do { try library.update(e, with: s) } catch { errorMessage = error.localizedDescription }
    }

    /// Nom proposé pour « Enregistrer sous… ».
    func suggestedName(_ kind: LibraryKind) -> String {
        if kind == .preset {
            if let e = loadedPresetEntry { return isBackup(e) ? e.item.name : e.item.name + L(" copie") }
            return activePreset >= 190 ? L("Mon preset") : presetName(activePreset)
        }
        if let e = loadedDrumbeatEntry { return isBackup(e) ? e.item.name : e.item.name + L(" copie") }
        return activeDrumbeat >= 190 ? L("Mon drumbeat") : drumbeatName(activeDrumbeat)
    }

    private func currentData(_ kind: LibraryKind) -> [UInt8]? {
        kind == .preset ? preset?.bytes : drumbeat?.bytes
    }

    /// Copie un élément d'une sauvegarde dans la bibliothèque.
    func copyToLibrary(_ e: LibraryStore.Entry) {
        var s = e.item
        s.id = UUID()
        s.created = Date()
        s.modified = Date()
        do {
            try library.add(s)
            notice = Lf("« %@ » est copié dans la bibliothèque.", s.name)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func cancelLongTask() { cancelRequested = true }

    /// Sauvegarde complète de la pédale : les 200 presets et les 200 drumbeats, dans un sous-dossier des sauvegardes
    /// (un fichier par élément, plus un fichier .syx de l'ensemble). Lecture seule, annulable.
    func backupPedal() {
        cancelRequested = false
        cancellable = true
        enqueue(L("Sauvegarde de la pédale")) {
            defer { self.cancellable = false }
            let started = Date()
            var items: [StoredItem] = []
            var syx: [UInt8] = []
            for k in 0..<400 {
                if self.cancelRequested {
                    self.notice = L("Sauvegarde annulée : rien n'a été enregistré.")
                    return
                }
                let kind: LibraryKind = k < 200 ? .preset : .drumbeat
                let n = k % 200
                // Progression affichée tous les 10 emplacements seulement (chaque affichage redessine la fenêtre).
                if k % 10 == 0 {
                    self.progress = k < 200 ? Lf("Sauvegarde de la pédale : presets %d/200", k)
                                            : Lf("Sauvegarde de la pédale : drumbeats %d/200", k - 200)
                }
                let r: (raw: [UInt8], data: [UInt8])?
                if kind == .preset { r = try await self.client.readPreset(n) } else { r = try await self.client.readDrumbeat(n) }
                guard let got = r, got.data.count >= kind.size else { continue }
                syx += got.raw
                let bytes = Array(got.data.prefix(kind.size))
                let factory = kind == .preset ? self.presetName(n) : self.drumbeatName(n)
                let category = kind == .preset ? self.presetCategory(n) : self.drumbeatCategory(n)
                let name = String(format: "%03d ", n) + (factory.isEmpty || factory == L("(vide)") ? L("Libre") : factory)
                let origin = String(format: kind == .preset ? "AdrenaLinn P%03d" : "AdrenaLinn D%03d", n)
                items.append(StoredItem.make(kind: kind, data: bytes, name: name, tags: category.isEmpty ? [] : [category], origin: origin))
            }
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH'h'mm"
            let stamp = f.string(from: Date())
            let folder = Lf("Sauvegarde %@", stamp)
            try self.backups.addMany(items, subfolder: folder, extraFiles: [("AdrenaLinn \(stamp).syx", Data(syx))])
            let np = items.filter { $0.kind == .preset }.count
            self.notice = Lf("Sauvegarde « %@ » : %d presets et %d drumbeats en %d s.", folder, np, items.count - np,
                             Int(Date().timeIntervalSince(started)))
        }
    }

    // MARK: - Enregistrement dans la pédale (mémoire flash)

    /// Enregistre le tampon preset dans l'emplacement `n`. La pédale écrit un preset reçu dans le preset
    /// SÉLECTIONNÉ : pour un autre numéro, on le sélectionne d'abord, puis on renvoie le tampon.
    func savePreset(to n: Int) {
        guard let p = preset else { return }
        enqueue(Lf("Enregistrement dans le preset %d", n)) {
            let original = self.activePreset
            if n != original {
                try await self.client.sendRaw(AL.selectPreset(n), label: "Sélection du preset \(n)")
                await self.pause(200)
            }
            try await self.store(AL.frame(AL.ID.preset, Pack7.encode(p.bytes)), label: "Preset \(n)")
            if n != original {
                try await self.client.sendRaw(AL.frame(AL.ID.presetEdit, Pack7.encode(p.bytes)), label: "Tampon preset")
                await self.pause(100)
            }
            try await self.readState(force: true, slots: true)
            try self.verify(sent: p.bytes, slot: n, active: self.activePreset, stored: self.storedPreset?.bytes,
                            kind: "preset", tempoIndex: 30)
            self.notice = Lf("Preset enregistré dans l'emplacement %d.", n) + self.tempoNote(sent: p.tempo, stored: self.storedPreset?.tempo)
        }
    }

    func saveDrumbeat(to n: Int) {
        guard let d = drumbeat else { return }
        enqueue(Lf("Enregistrement dans le drumbeat %d", n)) {
            let original = self.activeDrumbeat
            if n != original {
                try await self.client.sendRaw(AL.selectDrumbeat(n), label: "Sélection du drumbeat \(n)")
                await self.pause(200)
            }
            try await self.store(AL.frame(AL.ID.drumbeat, Pack7.encode(d.bytes)), label: "Drumbeat \(n)")
            if n != original {
                try await self.client.sendRaw(AL.frame(AL.ID.drumbeatEdit, Pack7.encode(d.bytes)), label: "Tampon drumbeat")
                await self.pause(100)
            }
            try await self.readState(force: true, slots: true)
            try self.verify(sent: d.bytes, slot: n, active: self.activeDrumbeat, stored: self.storedDrumbeat?.bytes,
                            kind: "drumbeat", tempoIndex: 8)
            self.notice = Lf("Drumbeat enregistré dans l'emplacement %d.", n) + self.tempoNote(sent: d.tempo, stored: self.storedDrumbeat?.tempo)
        }
    }

    /// Compare ce qui a été envoyé avec l'emplacement relu, et décrit précisément les écarts.
    /// Constaté le 2026-12-09 : en enregistrant, la pédale remplace le tempo reçu par le tempo EN COURS
    /// (horloge MIDI reçue, ou tempo du drumbeat / système selon « Source du tempo »), comme depuis ses boutons.
    /// Cet octet n'est donc pas compté comme une erreur ; l'écart est signalé dans le message de fin.
    private func tempoNote(sent: Int, stored: Int?) -> String {
        guard let t = stored, t != sent else { return "" }
        return Lf("\n\nTempo enregistré : %d BPM au lieu de %d. La pédale enregistre toujours le tempo en cours (horloge MIDI reçue ou tempo du drumbeat). Pour garder %d BPM, faites jouer la pédale à ce tempo au moment d'enregistrer.", t, sent, sent)
    }

    private func verify(sent: [UInt8], slot n: Int, active: Int, stored: [UInt8]?, kind: String, tempoIndex: Int) throws {
        if active != n {
            throw ALError.invalid(Lf("la pédale n'est pas passée sur l'emplacement %d (%@ actif : %d).", n, kind, active))
        }
        guard let back = stored else {
            throw ALError.invalid(Lf("l'emplacement %d n'a pas pu être relu.", n))
        }
        let diff = (0..<min(sent.count, back.count)).filter { sent[$0] != back[$0] && $0 != tempoIndex }
        if diff.isEmpty { return }
        let detail = diff.prefix(8).map { i in "octet \(i) : envoyé \(sent[i]), relu \(back[i])" }.joined(separator: " ; ")
        log(ALLogEntry(.error, "Écarts après enregistrement (\(kind) \(n)) : " + diff.map { i in "\(i):\(sent[i])→\(back[i])" }.joined(separator: " ")))
        throw ALError.invalid(Lf("la relecture diffère sur %d octet(s) : %@%@", diff.count, detail, diff.count > 8 ? " …" : ""))
    }

    /// Envoie un preset ou un drumbeat à enregistrer, puis attend l'accusé « Save Complete » (ID 17)
    /// ou, à défaut, la seconde d'écriture annoncée par la doc.
    private func store(_ frame: [UInt8], label: String) async throws {
        let replies = try await client.exchange(frame, label: "Enregistrement \(label)", firstTimeout: 2.5, retries: 0,
                                                until: { $0.contains { r in
                                                    if case .data(let id, _) = r.message, id == AL.ID.saveComplete { return true }
                                                    return false
                                                } })
        let acknowledged = replies.contains { r in
            if case .data(let id, _) = r.message, id == AL.ID.saveComplete { return true }
            return false
        }
        if !acknowledged {
            log(ALLogEntry(.info, "Pas d'accusé d'enregistrement : attente d'une seconde."))
            await pause(1000)
        }
    }

    // MARK: - Journal (disque seulement)

    func log(_ e: ALLogEntry) { logWriter.write(e) }
}
