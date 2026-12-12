import Foundation
import AdrenaLinnCore

/// Appareil simulé : répond aux demandes de tampon preset et de preset d'emplacement.
final class FakeAdrenaLinn: SysExTransport {
    weak var client: AdrenaLinnClient?
    var preset: [UInt8]
    var requests: [[UInt8]] = []

    init(preset: [UInt8]) { self.preset = preset }

    func send(_ bytes: [UInt8]) throws {
        requests.append(bytes)
        guard case .data(let id, _) = AL.parse(bytes) else { return }
        var reply: [UInt8]?
        if id == AL.ID.requestPresetEdit { reply = AL.frame(AL.ID.presetEdit, Pack7.encode(preset)) }
        if id == AL.ID.requestPreset { reply = AL.frame(AL.ID.preset, Pack7.encode(preset)) }
        guard let r = reply else { return }
        // La réponse arrive découpée en deux paquets, avec de l'horloge MIDI au milieu.
        let cut = r.count / 2
        let part1 = Array(r[..<cut]) + [0xF8]
        let part2 = Array(r[cut...])
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.02) { [weak self] in
            self?.client?.receive(bytes: part1)
            self?.client?.receive(bytes: part2)
        }
    }
}

@main
enum AdrenaLinnChecks {
    static var failures = 0
    static var count = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        count += 1
        if ok {
            print("OK    \(name)")
        } else {
            failures += 1
            let d = detail()
            print("ÉCHEC \(name)\(d.isEmpty ? "" : " — " + d)")
        }
    }

    static func main() async {
        print("AdrenaLinn III — vérifications sans matériel\n")

        // --- Encodage 7 bits : exemples de la doc (p. 12)
        let seven: [UInt8] = [0x8A, 0x0B, 0x8C, 0x0D, 0x0E, 0x8F, 0x10]
        let packed7 = Pack7.encode(seven)
        check("Pack7 : exemple de 7 octets", packed7 == [0x25, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10], packed7.hex)
        check("Pack7 : exemple de 2 octets", Pack7.encode([0x81, 0x02]) == [0x01, 0x01, 0x02], Pack7.encode([0x81, 0x02]).hex)
        check("Pack7 : décodage de l'exemple", Pack7.decode(packed7) == seven)
        check("Pack7 : 64 octets → 74", Pack7.packedLength(64) == 74 && Pack7.encode(Array(repeating: 0xFF, count: 64)).count == 74)
        check("Pack7 : 44 octets → 51", Pack7.packedLength(44) == 51)
        check("Pack7 : 14 octets → 16", Pack7.packedLength(14) == 16)
        var roundTrips = true
        for n in 0...80 {
            let data = (0..<n).map { _ in UInt8.random(in: 0...255) }
            let p = Pack7.encode(data)
            if p.count != Pack7.packedLength(n) || p.contains(where: { $0 > 0x7F }) || Pack7.decode(p) != data
                || Pack7.unpackedLength(p.count) != n { roundTrips = false }
        }
        check("Pack7 : aller-retour de 0 à 80 octets aléatoires", roundTrips)

        // --- Construction des messages
        check("Demande du tampon preset", AL.requestPresetEdit() == [0xF0, 0x00, 0x01, 0x37, 0x03, 0x01, 0x0A, 0xF7],
              AL.requestPresetEdit().hex)
        check("Demande du preset 199 (C7 → 07 0C)", AL.requestPreset(199) == [0xF0, 0x00, 0x01, 0x37, 0x03, 0x01, 0x05, 0x07, 0x0C, 0xF7],
              AL.requestPreset(199).hex)
        check("Paramètre isolé : ampli (octet 11) = 39",
              AL.setParameter(.preset, address: 11, value: 39) == [0xF0, 0x00, 0x01, 0x37, 0x03, 0x01, 0x01, 0x00, 0x0B, 0x07, 0x02, 0xF7],
              AL.setParameter(.preset, address: 11, value: 39).hex)
        check("Identity Request", AL.identityRequest() == [0xF0, 0x7E, 0x00, 0x06, 0x01, 0xF7])

        // --- Décodage
        let reply: [UInt8] = [0xF0, 0x7E, 0x00, 0x06, 0x02, 0x00, 0x01, 0x37, 0x01, 0x00, 0x03, 0x00, 0x33, 0x30, 0x32, 0x00, 0xF7]
        if case .identityReply(_, let p) = AL.parse(reply) {
            check("Identity Reply → logiciel 3.0.2", AL.firmware(identity: p) == "3.0.2", AL.firmware(identity: p) ?? "nil")
        } else {
            check("Identity Reply reconnue", false)
        }
        check("Save Complete (sans octet de version)", AL.parse([0xF0, 0x00, 0x01, 0x37, 0x03, 0x11, 0xF7]) == .data(id: 17, payload: []))
        let fourteen: [UInt8] = Array(0..<14)
        let sys = AL.frame(AL.ID.system, Pack7.encode(fourteen))
        check("Réglages système décodés", AL.unpacked(AL.parse(sys)) == fourteen)

        // --- Flux MIDI
        var parser = MIDIStreamParser()
        let ev = parser.feed([0xF0, 0x00, 0xF8, 0x01, 0xF7, 0xB0, 0x04, 0x40, 0x0B, 0x7F])
        check("Flux : SysEx avec horloge au milieu, puis CC en running status",
              ev == [.sysex([0xF0, 0x00, 0x01, 0xF7]), .channel([0xB0, 0x04, 0x40]), .channel([0xB0, 0x0B, 0x7F])])

        // --- Structures
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = 8          // Filter Sequence
        bytes[1] = 13         // variation 14
        bytes[9] = 0b1100_0011 // Mod FX + ampli, ordre AMC
        bytes[11] = 5         // Marshall JTM-45
        bytes[29] = 15        // Mod+Delay
        bytes[25] = 199
        bytes[32] = 0x80 | 29
        let preset = ALPreset(bytes)!
        check("Preset : ampli", Tables.name(Tables.amps, preset.amp) == "Marshall JTM-45")
        check("Preset : effet et variation", Tables.name(Tables.modEffects, preset.modEffect) == "Filter Sequence" && preset.variation == 14)
        check("Preset : interrupteurs et ordre", preset.isOn(0) && preset.isOn(1) && !preset.isOn(3)
              && Tables.name(Tables.fxOrders, preset.fxOrder) == "Ampli > Mod > Comp")
        check("Preset : Effect Switch", Tables.name(Tables.effectSwitch, preset.effectSwitch) == "Mod+Delay")
        check("Preset : description", preset.describe().contains(where: { $0.contains("1 = échelle") })
              && preset.describe().contains(where: { $0.contains("enveloppes E") }))
        check("Listes : 18 effets, 40 amplis, 22 destinations, 55 Effect Switch",
              Tables.modEffects.count == 18 && Tables.amps.count == 40 && Tables.pedalDestinations.count == 22
              && Tables.effectSwitch.count == 55 && Tables.variationCounts.count == 18)
        check("Listes : noms des variations conformes au nombre de variations",
              zip(Tables.variationNames, Tables.variationCounts).allSatisfy { $0.0.count == $0.1 })
        check("Listes : 9 sons par instrument, 5 banques de percussions",
              Tables.kickSounds.count == 9 && Tables.snareSounds.count == 9 && Tables.hihatSounds.count == 9
              && Tables.percussionBanks.count == 5 && Tables.percussionBanks.allSatisfy { $0.count == 3 })
        check("Preset : écriture d'une moitié et d'un bit",
              preset.withNibble(9, high: true, 0) == 0b0000_0011 && preset.withBit(9, bit: 3, true) == 0b1100_1011
              && preset.withBit(9, bit: 0, false) == 0b1100_0010)
        var beat = [UInt8](repeating: 0, count: 44)
        beat[12] = 0b0001_0011   // pas 1 : grosse caisse forte, charleston douce
        beat[16] = 0b0000_1000   // pas 5 : caisse claire moyenne
        let drum = ALDrumbeat(beat)!
        check("Drumbeat : pas", drum.step(0, 0) == 3 && drum.step(2, 0) == 1 && drum.step(1, 4) == 2 && drum.step(3, 0) == 0)
        check("Drumbeat : écriture d'un pas", drum.withStep(2, 0, 3) == 0b0011_0011 && drum.withStep(0, 0, 0) == 0b0001_0000)

        // --- Catalogue
        do {
            let c = try ALCatalog.load()
            check("Catalogue : 190 presets, 190 drumbeats", c.presets.count == 190 && c.drumbeats.count == 190)
            check("Catalogue : preset 150", c.presetName(150) == "Bigger Than My Body", c.presetName(150))
            check("Catalogue : drumbeat 2", c.drumbeatName(2) == "Start Me Up", c.drumbeatName(2))
            check("Catalogue : emplacement vide", c.presetName(195) == "(vide)")
        } catch {
            check("Catalogue chargé", false, error.localizedDescription)
        }

        // --- Client avec appareil simulé
        let device = FakeAdrenaLinn(preset: bytes)
        let client = AdrenaLinnClient(transport: device)
        device.client = client
        client.turnaround = 0.01
        do {
            let d = try await client.readPresetEdit()
            check("Client : tampon preset relu à l'identique", d == bytes, d?.hex ?? "nil")
            let r = try await client.readPreset(150)
            check("Client : preset 150 relu, requête correcte",
                  r?.data == bytes && device.requests.last == AL.requestPreset(150))
            let none = try await client.readDrumbeatEdit()
            check("Client : pas de réponse → nil après renvoi", none == nil && device.requests.count == 4,
                  "\(device.requests.count) requêtes")
        } catch {
            check("Client", false, error.localizedDescription)
        }

        print("\n\(count - failures)/\(count) vérifications réussies.")
        if failures > 0 { exit(1) }
    }
}
