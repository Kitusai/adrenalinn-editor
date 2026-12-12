import Foundation

/// Transport MIDI abstrait (CoreMIDI en production, appareil simulé dans les vérifications).
public protocol SysExTransport: AnyObject {
    func send(_ bytes: [UInt8]) throws
}

public struct ALLogEntry {
    public enum Direction: String { case tx = "TX", rx = "RX", info = "--", error = "!!" }
    public let date = Date()
    public let direction: Direction
    public let text: String
    public init(_ direction: Direction, _ text: String) {
        self.direction = direction
        self.text = text
    }
}

public enum ALError: Error, LocalizedError {
    case busy
    case notConnected
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .busy: return L("Une requête est déjà en cours.")
        case .notConnected: return L("Aucune sortie MIDI sélectionnée.")
        case .invalid(let s): return s
        }
    }
}

/// Client AdrenaLinn III.
///
/// Même principe que les éditeurs HPD-15 et SonicCell : une requête = on envoie une trame puis on
/// capture ce qui revient jusqu'à la réponse attendue, un silence ou un délai. Un seul point d'émission
/// impose un silence (`turnaround`) après chaque réception, à mesurer sur l'appareil (commande « cadence »).
public final class AdrenaLinnClient {
    /// Silence imposé après toute réception avant d'émettre.
    /// Mesuré le 2026-12-09 : l'AdrenaLinn accepte une requête envoyée sans délai après sa réponse
    /// (réponse en ~30 ms pour un tampon preset) ; on garde une petite marge.
    public var turnaround: TimeInterval = 0.02
    /// Nombre de renvois d'une requête restée sans aucune réponse.
    public var retries = 1
    public var onLog: ((ALLogEntry) -> Void)?
    /// Messages de canal reçus (CC, notes…). Thread CoreMIDI.
    public var onChannelMessage: (([UInt8]) -> Void)?

    /// Réponse reçue pendant une requête.
    public struct Reply {
        public let raw: [UInt8]
        public let message: ALMessage
        public let date: Date
    }

    private let transport: SysExTransport
    private let lock = NSLock()
    private var parser = MIDIStreamParser()
    private var capture: Capture?
    private var lastRx = Date.distantPast
    private var sentAt = Date.distantPast

    private final class Capture {
        var replies: [Reply] = []
        var lastRx: Date?
    }

    /// Heure d'émission de la dernière trame (mesure des temps de réponse).
    public var lastSent: Date { lock.lock(); defer { lock.unlock() }; return sentAt }

    public init(transport: SysExTransport) {
        self.transport = transport
    }

    // MARK: - Réception (depuis le callback CoreMIDI, tout thread)

    public func receive(bytes: [UInt8]) {
        lock.lock()
        let events = parser.feed(bytes)
        if bytes.contains(where: { $0 < 0xF8 }) { lastRx = Date() }
        lock.unlock()
        for e in events {
            switch e {
            case .sysex(let f): handle(f)
            case .channel(let m): onChannelMessage?(m)
            }
        }
    }

    private func handle(_ frame: [UInt8]) {
        let msg = AL.parse(frame)
        log(.rx, "\(AL.label(msg)) · \(preview(frame))")
        let now = Date()
        lock.lock()
        if let c = capture {
            c.replies.append(Reply(raw: frame, message: msg, date: now))
            c.lastRx = now
        }
        lock.unlock()
    }

    // MARK: - Requête + capture

    /// Envoie `frame` puis rassemble les SysEx reçus.
    /// Fin : `until` satisfait, ou `quiet` secondes de silence après une première réponse,
    /// ou `firstTimeout` sans aucune réponse, ou `maxDuration`.
    public func exchange(_ frame: [UInt8], label: String,
                         firstTimeout: TimeInterval = 1.5,
                         quiet: TimeInterval = 0.3,
                         maxDuration: TimeInterval = 10,
                         retries: Int? = nil,
                         until: (([Reply]) -> Bool)? = nil) async throws -> [Reply] {
        var attempt = 0
        while true {
            let r = try await exchangeOnce(frame, label: attempt == 0 ? label : "\(label) (nouvel essai \(attempt))",
                                           firstTimeout: firstTimeout, quiet: quiet, maxDuration: maxDuration, until: until)
            if !r.isEmpty || attempt >= (retries ?? self.retries) { return r }
            attempt += 1
        }
    }

    private func exchangeOnce(_ frame: [UInt8], label: String, firstTimeout: TimeInterval, quiet: TimeInterval,
                              maxDuration: TimeInterval, until: (([Reply]) -> Bool)?) async throws -> [Reply] {
        await waitTurnaround()          // attendre AVANT d'ouvrir la capture
        let c = Capture()
        lock.lock()
        if capture != nil { lock.unlock(); throw ALError.busy }
        capture = c
        lock.unlock()
        defer { lock.lock(); capture = nil; lock.unlock() }

        try await transmit(frame, label: label)

        let start = Date()
        while true {
            try? await Task.sleep(nanoseconds: 5_000_000)
            lock.lock()
            let replies = c.replies
            let last = c.lastRx
            lock.unlock()
            let now = Date()
            if let u = until, u(replies) { return replies }
            if let l = last {
                if now.timeIntervalSince(l) >= quiet { return replies }
            } else if now.timeIntervalSince(start) >= firstTimeout {
                log(.info, "Aucune réponse à : \(label)")
                return replies
            }
            if now.timeIntervalSince(start) >= maxDuration {
                log(.error, "Durée maximale atteinte : \(label)")
                return replies
            }
        }
    }

    /// Envoie une requête et renvoie la première réponse portant l'identifiant `id`.
    public func fetch(_ frame: [UInt8], reply id: UInt8, label: String,
                      firstTimeout: TimeInterval = 1.5, retries: Int? = nil) async throws -> Reply? {
        func pick(_ replies: [Reply]) -> Reply? {
            replies.first { r in
                if case .data(let i, _) = r.message, i == id { return true }
                return false
            }
        }
        let replies = try await exchange(frame, label: label, firstTimeout: firstTimeout, retries: retries,
                                         until: { pick($0) != nil })
        return pick(replies)
    }

    // MARK: - Lectures

    /// Identity Request ; renvoie la charge utile de l'Identity Reply, ou nil.
    /// La doc : l'AdrenaLinn répond toujours si l'octet de canal vaut 00 ; on essaie ensuite 7F.
    public func identity() async throws -> [UInt8]? {
        func reply(_ replies: [Reply]) -> [UInt8]? {
            for r in replies { if case .identityReply(_, let p) = r.message { return p } }
            return nil
        }
        for channel: UInt8 in [0x00, 0x7F] {
            let r = try await exchange(AL.identityRequest(channel: channel),
                                       label: "Identity Request (canal \(String(format: "%02X", channel)))",
                                       retries: 0, until: { reply($0) != nil })
            if let p = reply(r) { return p }
        }
        return nil
    }

    public func readPresetEdit() async throws -> [UInt8]? {
        let r = try await fetch(AL.requestPresetEdit(), reply: AL.ID.presetEdit, label: "Demande du tampon preset")
        return r.flatMap { AL.unpacked($0.message) }
    }

    public func readDrumbeatEdit() async throws -> [UInt8]? {
        let r = try await fetch(AL.requestDrumbeatEdit(), reply: AL.ID.drumbeatEdit, label: "Demande du tampon drumbeat")
        return r.flatMap { AL.unpacked($0.message) }
    }

    public func readSystem() async throws -> [UInt8]? {
        let r = try await fetch(AL.requestSystem(), reply: AL.ID.system, label: "Demande des réglages système")
        return r.flatMap { AL.unpacked($0.message) }
    }

    /// Preset d'un emplacement (0-199) : la réponse brute (pour un fichier .syx) et les octets décodés.
    public func readPreset(_ n: Int) async throws -> (raw: [UInt8], data: [UInt8])? {
        guard let r = try await fetch(AL.requestPreset(n), reply: AL.ID.preset, label: "Demande du preset \(n)"),
              let d = AL.unpacked(r.message) else { return nil }
        return (r.raw, d)
    }

    public func readDrumbeat(_ n: Int) async throws -> (raw: [UInt8], data: [UInt8])? {
        guard let r = try await fetch(AL.requestDrumbeat(n), reply: AL.ID.drumbeat, label: "Demande du drumbeat \(n)"),
              let d = AL.unpacked(r.message) else { return nil }
        return (r.raw, d)
    }

    // MARK: - Émission

    /// Message brut (Program Change, CC…), sans attendre de réponse.
    public func sendRaw(_ bytes: [UInt8], label: String) async throws {
        await waitTurnaround()
        try await transmit(bytes, label: label)
    }

    /// Seul point d'émission : respecte le silence après réception.
    private func transmit(_ frame: [UInt8], label: String) async throws {
        await waitTurnaround()
        log(.tx, "\(label) · \(preview(frame))")
        lock.lock(); sentAt = Date(); lock.unlock()
        try transport.send(frame)
    }

    private func waitTurnaround() async {
        while true {
            lock.lock()
            let wait = lastRx.addingTimeInterval(turnaround).timeIntervalSinceNow
            lock.unlock()
            if wait <= 0 { break }
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        }
    }

    public func log(_ d: ALLogEntry.Direction, _ s: String) {
        onLog?(ALLogEntry(d, s))
    }
}
