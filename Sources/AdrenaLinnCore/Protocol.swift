import Foundation

public extension Array where Element == UInt8 {
    /// "F0 00 01 ..."
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}

/// Aperçu hexadécimal limité (journal).
public func preview(_ bytes: [UInt8], limit: Int = 40) -> String {
    if bytes.count <= limit { return bytes.hex }
    return Array(bytes.prefix(limit)).hex + " … (+\(bytes.count - limit))"
}

// MARK: - Encodage 7 bits (doc MIDI p. 12)

/// 7 octets de mémoire → 8 octets MIDI : un octet de tête qui regroupe les bits de poids fort
/// (bit 0 = 1er octet … bit 6 = 7e octet), puis les 7 octets sans leur bit de poids fort.
/// Un dernier groupe incomplet de n octets donne n + 1 octets MIDI.
public enum Pack7 {
    public static func packedLength(_ n: Int) -> Int {
        n / 7 * 8 + (n % 7 == 0 ? 0 : n % 7 + 1)
    }

    public static func unpackedLength(_ m: Int) -> Int {
        m / 8 * 7 + (m % 8 == 0 ? 0 : m % 8 - 1)
    }

    public static func encode(_ data: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(packedLength(data.count))
        var i = 0
        while i < data.count {
            let group = Array(data[i..<min(i + 7, data.count)])
            var msb: UInt8 = 0
            for (k, b) in group.enumerated() where b & 0x80 != 0 {
                msb |= UInt8(1 << k)
            }
            out.append(msb)
            for b in group { out.append(b & 0x7F) }
            i += 7
        }
        return out
    }

    public static func decode(_ packed: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(unpackedLength(packed.count))
        var i = 0
        while i < packed.count {
            let msb = packed[i]
            let end = min(i + 8, packed.count)
            var k = 0
            var j = i + 1
            while j < end {
                let high: UInt8 = (msb >> UInt8(k)) & 1 == 1 ? 0x80 : 0
                out.append((packed[j] & 0x7F) | high)
                k += 1
                j += 1
            }
            i += 8
        }
        return out
    }
}

// MARK: - Messages

/// Cible d'un « Receive Single Parameter » (ID 1).
public enum ALTarget: UInt8 {
    case preset = 0, drumbeat = 1, system = 2
}

/// Message SysEx reçu, décodé.
public enum ALMessage: Equatable {
    /// Universal Identity Reply : canal, puis tout ce qui suit `06 02`.
    case identityReply(channel: UInt8, payload: [UInt8])
    /// Message Roger Linn Design : identifiant et charge utile brute (encore codée sur 7 bits s'il y a lieu).
    case data(id: UInt8, payload: [UInt8])
    /// Autre SysEx.
    case other([UInt8])
}

/// SysEx de l'AdrenaLinn III (doc « AdrenaLinn III MIDI Implementation », logiciel 3.0, 2007).
/// En-tête : F0 00 01 37 (Roger Linn Design) 03 (AdrenaLinn III) 01 (version de fichier) puis l'identifiant.
/// Pas de checksum.
public enum AL {
    public static let manufacturer: [UInt8] = [0x00, 0x01, 0x37]
    public static let product: UInt8 = 0x03
    public static let fileVersion: UInt8 = 0x01

    public enum ID {
        public static let singleParameter: UInt8 = 1
        public static let preset: UInt8 = 2             // envoi/réception d'un preset (emplacement)
        public static let drumbeat: UInt8 = 3           // envoi/réception d'un drumbeat (emplacement)
        public static let requestPreset: UInt8 = 5
        public static let requestDrumbeat: UInt8 = 6
        public static let selectDrumbeat: UInt8 = 8
        public static let selectPreset: UInt8 = 9
        public static let requestPresetEdit: UInt8 = 10
        public static let presetEdit: UInt8 = 11
        public static let requestDrumbeatEdit: UInt8 = 12
        public static let drumbeatEdit: UInt8 = 13
        public static let requestSystem: UInt8 = 14
        public static let system: UInt8 = 15
        public static let saveComplete: UInt8 = 17
    }

    public static func name(_ id: UInt8) -> String {
        switch id {
        case ID.singleParameter: return "Paramètre isolé"
        case ID.preset: return "Preset (emplacement)"
        case ID.drumbeat: return "Drumbeat (emplacement)"
        case ID.requestPreset: return "Demande de preset"
        case ID.requestDrumbeat: return "Demande de drumbeat"
        case ID.selectDrumbeat: return "Sélection de drumbeat"
        case ID.selectPreset: return "Sélection de preset"
        case ID.requestPresetEdit: return "Demande du tampon preset"
        case ID.presetEdit: return "Tampon preset"
        case ID.requestDrumbeatEdit: return "Demande du tampon drumbeat"
        case ID.drumbeatEdit: return "Tampon drumbeat"
        case ID.requestSystem: return "Demande des réglages système"
        case ID.system: return "Réglages système"
        case ID.saveComplete: return "Enregistrement terminé"
        default: return "ID \(id)"
        }
    }

    /// Trame complète : en-tête, identifiant, corps, F7.
    public static func frame(_ id: UInt8, _ body: [UInt8] = []) -> [UInt8] {
        [0xF0] + manufacturer + [product, fileVersion, id] + body + [0xF7]
    }

    /// Numéro 0-199 : 4 bits de poids faible, puis 4 bits de poids fort.
    static func number(_ n: Int) -> [UInt8] {
        [UInt8(n & 0x0F), UInt8((n >> 4) & 0x0F)]
    }

    public static func identityRequest(channel: UInt8 = 0x00) -> [UInt8] {
        [0xF0, 0x7E, channel, 0x06, 0x01, 0xF7]
    }

    public static func requestPreset(_ n: Int) -> [UInt8] { frame(ID.requestPreset, number(n)) }
    public static func requestDrumbeat(_ n: Int) -> [UInt8] { frame(ID.requestDrumbeat, number(n)) }
    public static func selectPreset(_ n: Int) -> [UInt8] { frame(ID.selectPreset, number(n)) }
    public static func selectDrumbeat(_ n: Int) -> [UInt8] { frame(ID.selectDrumbeat, number(n)) }
    public static func requestPresetEdit() -> [UInt8] { frame(ID.requestPresetEdit) }
    public static func requestDrumbeatEdit() -> [UInt8] { frame(ID.requestDrumbeatEdit) }
    public static func requestSystem() -> [UInt8] { frame(ID.requestSystem) }

    /// Change un octet du tampon preset, du tampon drumbeat ou des réglages système.
    /// Valeur en deux moitiés de 4 bits (poids faible d'abord).
    public static func setParameter(_ target: ALTarget, address: Int, value: Int) -> [UInt8] {
        frame(ID.singleParameter, [target.rawValue, UInt8(address & 0x3F),
                                   UInt8(value & 0x0F), UInt8((value >> 4) & 0x0F)])
    }

    /// Décode une trame complète F0 … F7.
    public static func parse(_ f: [UInt8]) -> ALMessage {
        guard f.count >= 3, f.first == 0xF0, f.last == 0xF7 else { return .other(f) }
        // Identity Reply : F0 7E cc 06 02 …
        if f.count >= 6, f[1] == 0x7E, f[3] == 0x06, f[4] == 0x02 {
            return .identityReply(channel: f[2], payload: Array(f[5..<(f.count - 1)]))
        }
        if f.count >= 7, Array(f[1...3]) == manufacturer, f[4] == product {
            if f[5] == fileVersion, f.count >= 8 {
                return .data(id: f[6], payload: Array(f[7..<(f.count - 1)]))
            }
            // Sans octet de version : c'est le cas de « Save Complete » (ID 17) selon la doc.
            return .data(id: f[5], payload: Array(f[6..<(f.count - 1)]))
        }
        return .other(f)
    }

    /// Données décodées (7 bits → 8 bits) d'un message preset, drumbeat ou système.
    public static func unpacked(_ m: ALMessage) -> [UInt8]? {
        if case .data(_, let p) = m { return Pack7.decode(p) }
        return nil
    }

    /// Version du logiciel lue dans l'Identity Reply (« 3.0.2 »), si c'est bien une AdrenaLinn III.
    /// Charge utile attendue : 00 01 37 · 01 00 · 03 00 · v1 v2 v3 · 00
    public static func firmware(identity p: [UInt8]) -> String? {
        guard p.count >= 10, Array(p[0...2]) == manufacturer, p[5] == product else { return nil }
        let digits = p[7...9].map { b -> String in
            (0x30...0x39).contains(b) ? String(UnicodeScalar(b)) : String(format: "%02X", b)
        }
        return digits.joined(separator: ".")
    }

    /// Libellé court d'un message (journal).
    public static func label(_ m: ALMessage) -> String {
        switch m {
        case .identityReply: return "Identity Reply"
        case .data(let id, let p): return "\(name(id)) · \(p.count) oct"
        case .other: return "SysEx non reconnu"
        }
    }
}

// MARK: - Flux MIDI

/// Événement MIDI reçu.
public enum MIDIEvent: Equatable {
    case sysex([UInt8])
    /// Message de canal complet (statut explicite même en « running status »).
    case channel([UInt8])
}

/// Découpe un flux d'octets MIDI en SysEx complets et messages de canal.
/// Ignore les messages temps réel (horloge F8, Active Sensing FE…), même au milieu d'un SysEx.
public struct MIDIStreamParser {
    private var sysex: [UInt8] = []
    private var inSysEx = false
    private var running: UInt8 = 0
    private var pending: [UInt8] = []

    public init() {}

    private static func dataLength(_ status: UInt8) -> Int {
        switch status & 0xF0 {
        case 0xC0, 0xD0: return 1
        default: return 2
        }
    }

    public mutating func feed(_ bytes: [UInt8]) -> [MIDIEvent] {
        var out: [MIDIEvent] = []
        for b in bytes {
            if b >= 0xF8 { continue }
            if b == 0xF0 {
                sysex = [0xF0]; inSysEx = true; running = 0; pending = []
                continue
            }
            if inSysEx {
                if b == 0xF7 {
                    sysex.append(0xF7); out.append(.sysex(sysex)); sysex = []; inSysEx = false
                    continue
                } else if b & 0x80 == 0 {
                    sysex.append(b); continue
                } else {
                    sysex = []; inSysEx = false       // SysEx interrompu : abandonné
                }
            }
            if b & 0x80 != 0 {
                if b < 0xF0 { running = b } else { running = 0 }
                pending = []
                continue
            }
            guard running != 0 else { continue }
            pending.append(b)
            if pending.count == Self.dataLength(running) {
                out.append(.channel([running] + pending))
                pending = []
            }
        }
        return out
    }
}
