import Foundation

@inline(__always) func hi(_ b: Int) -> Int { (b >> 4) & 0x0F }
@inline(__always) func lo(_ b: Int) -> Int { b & 0x0F }

/// Preset : 64 octets (doc MIDI p. 9-10).
public struct ALPreset: Equatable {
    public static let size = 64
    public var bytes: [UInt8]

    public init?(_ bytes: [UInt8]) {
        guard bytes.count >= Self.size else { return nil }
        self.bytes = Array(bytes.prefix(Self.size))
    }

    public func b(_ i: Int) -> Int { Int(bytes[i]) }

    /// Moitié haute (bits 4-7) ou basse (bits 0-3) d'un octet.
    public func nibble(_ i: Int, high: Bool) -> Int { high ? hi(b(i)) : lo(b(i)) }

    /// Octet modifié après remplacement d'une moitié.
    public func withNibble(_ i: Int, high: Bool, _ v: Int) -> Int {
        high ? (b(i) & 0x0F) | ((v & 0x0F) << 4) : (b(i) & 0xF0) | (v & 0x0F)
    }

    /// Octet modifié après changement d'un bit.
    public func withBit(_ i: Int, bit: Int, _ on: Bool) -> Int {
        on ? b(i) | (1 << bit) : b(i) & ~(1 << bit)
    }

    public var modEffect: Int { b(0) }
    public var variation: Int { b(1) + 1 }
    public var amp: Int { b(11) }
    public var effectSwitch: Int { b(29) }
    public var tempo: Int { b(30) }
    public var drumbeat: Int { b(31) }
    public var fxOrder: Int { (b(9) >> 6) & 3 }
    /// Bits de l'octet 9 : 0 Mod FX, 1 ampli, 2 compresseur, 3 delay, 4 reverb.
    public func isOn(_ bit: Int) -> Bool { (b(9) >> bit) & 1 == 1 }

    /// Une ligne, pour comparer avec la liste d'usine.
    public var summary: String {
        "ampli \(amp) \(Tables.name(Tables.amps, amp)) · effet \(modEffect) \(Tables.name(Tables.modEffects, modEffect)) v\(variation)"
        + " · EFFECT \(effectSwitch) \(Tables.name(Tables.effectSwitch, effectSwitch))"
        + " · pédales \(b(27)) \(Tables.name(Tables.pedalDestinations, b(27))) / \(b(28)) \(Tables.name(Tables.pedalDestinations, b(28)))"
        + " · tempo \(tempo) · drumbeat \(drumbeat)"
    }

    public func describe() -> [String] {
        func on(_ bit: Int) -> String { isOn(bit) ? "marche" : "arrêt" }
        var out: [String] = []
        out.append("Mod FX      : \(Tables.name(Tables.modEffects, modEffect)) (\(modEffect)) · variation \(variation) · \(on(0)) · FX-Dry \(b(2)) · volume \(b(10))")
        out.append("              speed \(Tables.speed(b(4))) · depth \(b(5) - 99) · fréquence \(b(6)) · résonance \(b(7))")
        out.append("              source \(Tables.name(Tables.modSources, lo(b(8)))) · LFO \(Tables.name(Tables.lfoWaves, hi(b(8))))"
                   + " · filtre \(Tables.name(Tables.filterTypes, hi(b(3)))) · stéréo \(lo(b(3)) * 10)")
        out.append("Ampli       : \(Tables.name(Tables.amps, amp)) (\(amp)) · \(on(1)) · drive \(b(12)) · basses \(b(13)) · médiums \(b(14))"
                   + " · aigus \(b(15)) · volume \(b(17)) · post-aigus \(hi(b(16)) * 10) · boost \((hi(b(18)) + 1) * 10)")
        out.append("Compresseur : \(on(2)) · drive \(lo(b(18)) * 10) · volume \(lo(b(16)) * 10)")
        out.append("Delay       : \(on(3)) · volume \(b(19)) · temps \(Tables.delayTime(b(20))) · répétitions \(b(21))"
                   + " · aigus \(hi(b(22)) * 10) · stéréo \(lo(b(22)) * 10)")
        out.append("Reverb      : \(on(4)) · volume \(b(23)) · \(Tables.name(Tables.reverbRooms, lo(b(24)))) (\(lo(b(24)))) · aigus \(hi(b(24)) * 10)")
        out.append("Ordre       : \(Tables.name(Tables.fxOrders, fxOrder)) · bit 5 de l'octet 9 = \((b(9) >> 5) & 1)")
        out.append("Pédales     : 1 = \(Tables.pedalAmount(b(25))) → \(Tables.name(Tables.pedalDestinations, b(27))) (\(b(27)))"
                   + " · 2 = \(Tables.pedalAmount(b(26))) → \(Tables.name(Tables.pedalDestinations, b(28))) (\(b(28)))")
        out.append("EFFECT      : \(Tables.name(Tables.effectSwitch, effectSwitch)) (\(effectSwitch)) · tempo \(tempo) · drumbeat \(drumbeat)")
        let levels = (32..<64).map { String(format: "%2d", b($0) & 0x7F) }
        let envs = (32..<64).map { (b($0) >> 7) & 1 == 1 ? "E" : "." }
        out.append("Séquence    : mesure 1 \(levels[0..<16].joined(separator: " "))")
        out.append("              mesure 2 \(levels[16..<32].joined(separator: " "))")
        out.append("              enveloppes \(envs[0..<16].joined()) | \(envs[16..<32].joined())")
        out.append("Octets      : \(bytes.hex)")
        return out
    }
}

/// Drumbeat : 44 octets (doc MIDI p. 10).
public struct ALDrumbeat: Equatable {
    public static let size = 44
    public var bytes: [UInt8]

    public init?(_ bytes: [UInt8]) {
        guard bytes.count >= Self.size else { return nil }
        self.bytes = Array(bytes.prefix(Self.size))
    }

    public func b(_ i: Int) -> Int { Int(bytes[i]) }

    /// Octet d'un pas après changement de la valeur (0-3) d'un instrument.
    public func withStep(_ drum: Int, _ i: Int, _ v: Int) -> Int {
        let shift = 2 * drum
        return (b(12 + i) & ~(3 << shift)) | ((v & 3) << shift)
    }

    public var tempo: Int { b(8) }
    public var timebase: Int { b(3) }

    /// Valeur 0-3 d'un instrument (0 grosse caisse, 1 caisse claire, 2 charleston, 3 percussion) au pas 0-31.
    public func step(_ drum: Int, _ i: Int) -> Int { (b(12 + i) >> (2 * drum)) & 3 }

    public var summary: String {
        "volume \(b(0)) · \(Tables.drumSend(b(1))) · \(Tables.drumTone(b(2))) · timebase \(Tables.name(Tables.timebases, timebase)) · tempo \(tempo)"
    }

    /// Son et volume en décimal (vérifié le 2026-12-09) : dizaines = son 1-9, unités = volume 0-9.
    /// Pour les percussions, le son est une banque de 3 sons (1-5).
    static func soundVolume(_ v: Int) -> String {
        "son \(v / 10) · volume \(v % 10)"
    }

    public func describe() -> [String] {
        var out: [String] = []
        out.append("Réglages    : \(summary)")
        out.append("Sons        : grosse caisse \(Self.soundVolume(b(4)))")
        out.append("              caisse claire \(Self.soundVolume(b(5)))")
        out.append("              charleston \(Self.soundVolume(b(6)))")
        out.append("              percussions \(Self.soundVolume(b(7)))")
        out.append("Octets 9-11 : \(Array(bytes[9...11]).hex) (inutilisés selon la doc)")
        let names = ["Grosse caisse", "Caisse claire", "Charleston   ", "Percussions  "]
        for d in 0..<4 {
            var s = ""
            for i in 0..<32 {
                if i == 16 { s += " | " } else if i > 0 && i % 4 == 0 { s += " " }
                let v = step(d, i)
                s += v == 0 ? "." : String(v)
            }
            out.append("\(names[d]) : \(s)")
        }
        out.append("Octets      : \(bytes.hex)")
        return out
    }
}

/// Réglages système : la doc annonce 14 octets, l'appareil (logiciel 3.0.3) en envoie 46 (octets 17-31 à FF).
public struct ALSystem: Equatable {
    public var bytes: [UInt8]
    public init(_ bytes: [UInt8]) { self.bytes = bytes }

    public static let fields: [(Int, String)] = [
        (0, "Preset actif"), (1, "Drumbeat actif"), (2, "Tempo global"), (3, "Volume général"), (4, "(inutilisé)"),
        (5, "Preset Sets Drumbeat"), (6, "Noise gate"), (7, "Balance / sorties séparées"), (8, "Source du tempo"),
        (9, "Direct/Amp"), (10, "Canal MIDI (0 = tous)"), (11, "Sync"), (12, "Banque des Program Change"),
        (13, "Mode du dump MIDI"), (14, "Source pédale 1 (CC)"), (15, "Source pédale 2 (CC)"), (16, "MIDI Drums"),
        (32, "Footswitch gauche"), (33, "Footswitch gauche maintenu"), (34, "Footswitch droit"),
        (35, "Footswitch droit maintenu"), (36, "CC 64"), (37, "CC 65"), (38, "CC 66"), (39, "CC 67"),
        (40, "CC 68"), (41, "CC 69"), (42, "CC 80"), (43, "CC 81"), (44, "CC 82"), (45, "CC 83")
    ]

    public var activePreset: Int? { bytes.count > 0 ? Int(bytes[0]) : nil }
    public var activeDrumbeat: Int? { bytes.count > 1 ? Int(bytes[1]) : nil }

    public func describe() -> [String] {
        var out = ["Taille reçue : \(bytes.count) octets"]
        for (i, label) in Self.fields where i < bytes.count {
            let v = Int(bytes[i])
            var text = "\(v)"
            if i >= 32 { text += " (\(Tables.name(Tables.footSwitchDestinations, v)))" }
            if i == 11 { text += " (" + Tables.name(["ignore l'horloge", "reçoit l'horloge", "reçoit et envoie"], v) + ")" }
            if i == 8 { text += " (" + Tables.name(["système", "drumbeat", "preset"], v) + ")" }
            out.append("  \(String(format: "%2d", i)) \(label) = \(text)")
        }
        out.append("Octets : \(bytes.hex)")
        return out
    }
}
