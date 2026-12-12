import Foundation

/// Listes de libellés, dans l'ordre du manuel (v3.0.2). Écrites en français (`…FR`) ;
/// les listes publiques sans suffixe sont traduites selon la langue de l'interface (voir Localization.swift).
/// Ordre vérifié sur l'appareil le 2026-12-09 (71 presets d'usine relus) : amplis, effets, Effect Switch,
/// destinations des pédales et footswitches. Les autres listes suivent la doc.
public enum Tables {
    public static func name(_ list: [String], _ i: Int) -> String {
        i >= 0 && i < list.count ? list[i] : "?\(i)"
    }

    /// Octet 0 du preset (0-17).
    public static var modEffects: [String] { modEffectsFR.map(L) }
    public static let modEffectsFR = [
        "Tremolo", "Filter Tremolo", "Flanger/Chorus", "Rotary", "Vibrato", "Random Filter",
        "Random Flanger", "Tremolo Sequence", "Filter Sequence", "Arpeggiator", "Auto Filter",
        "Talk Box", "Volume Envelope", "Auto Pan", "Wah Pedal", "Fixed Filter", "Fixed Flanger", "Sci-Fi"
    ]

    /// Nombre de variations de chaque effet (manuel p. 16-17 ; séquences : 1-20 + utilisateur).
    public static let variationCounts = [6, 7, 7, 2, 3, 6, 3, 21, 21, 21, 12, 7, 2, 6, 5, 6, 5, 5]

    /// Noms des variations de chaque effet (manuel p. 23-28). Séquences : 1-20 puis « Utilisateur ».
    public static var variationNames: [[String]] { variationNamesFR.map { $0.map(L) } }
    public static let variationNamesFR: [[String]] = {
        let seq = (1...20).map { "Séquence \($0)" } + ["Utilisateur"]
        return [
            ["Classique", "Pulsé", "Dent de scie", "Aléatoire 1/8", "Aléatoire 1/8 triolet", "Aléatoire 1/16"],
            ["Passe-bas 1/8", "Wah 1/8", "Passe-bas, balayage 4 mesures", "Wah, balayage 2 mesures",
             "Passe-bas descendant 1/8", "Wah montant 1/4", "Passe-bas haut/bas"],
            ["Flanger 4 mesures", "Flanger 1 mesure", "Flanger 1/4", "Chorus", "Chorus profond",
             "Coupe-bande balayé", "Coupe-bande balayé 2"],
            ["Lent", "Rapide"],
            ["Lent (1/4)", "Moyen (1/8)", "Pitch bend déclenché"],
            ["1/8", "1/8 triolet", "1/16", "Balayé 1/8", "Balayé 1/8 triolet", "Balayé 1/16"],
            ["1/8", "1/16", "1/4"],
            seq, seq, seq,
            ["Passe-bas auto", "Auto-wah", "Auto-wah descendant", "Passe-bas auto doux",
             "Passe-bas lent résonant", "Passe-bas lent doux", "Wah lent", "Passe-bas attaque franche",
             "Wah attaque franche", "Passe-bas crête maintenue", "Wah crête maintenue", "Wah crête maintenue inversé"],
            ["Talk box classique", "Talk box descendant", "Talk box lent", "Talk box attaque franche",
             "Flanger déclenché", "Flanger crête maintenue", "Tierces mineures ascendantes"],
            ["Montée lente", "Attaque franche, chute lente"],
            ["1/8 doux", "1/8 franc", "1/8 aléatoire", "1/16 aléatoire", "1 mesure droite → gauche", "4 mesures chacun"],
            ["Wah classique", "Wah doux", "Wah intense", "Talk box", "Résonateur de note"],
            ["Passe-bas, basses", "Passe-bande, bas-médium", "Passe-bande, médium", "Passe-bande, haut-médium",
             "Passe-bande, aigus", "Passe-haut, extrême aigu"],
            ["Corde de mi grave", "Corde de la", "Corde de sol", "Ré (sous le mi aigu)", "Mi aigu inversé"],
            ["Téléporteur", "Ascension éternelle", "Descente éternelle", "Glissé vers la note", "Intervalles dissonants"]
        ]
    }()

    public static func variationName(effect: Int, variation v: Int) -> String {
        guard effect >= 0, effect < variationNames.count else { return "\(v + 1)" }
        let list = variationNames[effect]
        return v >= 0 && v < list.count ? list[v] : "\(v + 1)"
    }

    /// Sons de batterie (manuel p. 56-57). Valeur de l'octet = son (1-9) × 10 + volume (0-9).
    public static var kickSounds: [String] { kickSoundsFR.map(L) }
    public static let kickSoundsFR = [
        "Profonde, pièce", "Frappe dure, reverb gated", "Années 70, pièce", "Années 80, serrée",
        "Souple, à l'ancienne", "Frappe dure, punchy", "TR-909", "TR-808", "Profonde avec clic"
    ]
    public static var snareSounds: [String] { snareSoundsFR.map(L) }
    public static let snareSoundsFR = [
        "Rimshot, pièce", "Reverb gated", "Profonde, frappe moyenne", "Métal", "Balais",
        "Années 80", "TR-909", "Cross-stick doux", "Ancienne, résonnante"
    ]
    public static var hihatSounds: [String] { hihatSoundsFR.map(L) }
    public static let hihatSoundsFR = [
        "Métallique fermé", "Souffle, entrouvert", "Métallique fermé 2", "Ouvert", "TR-808 fermé",
        "Fermé, pointe", "Shaker", "Ride", "Tambourin"
    ]
    /// Percussions : 5 banques de 3 sons, un seul volume pour la banque.
    public static var percussionBanks: [[String]] { percussionBanksFR.map { $0.map(L) } }
    public static let percussionBanksFR = [
        ["Shaker doux", "Shaker fort", "Charleston ouvert"],
        ["Claps 808", "Effet d'ambiance", "Charleston ouvert 808"],
        ["Tom grave", "Tom médium", "Tambourin"],
        ["Triangle étouffé", "Triangle ouvert", "Cloche"],
        ["Conga aigu", "Conga slap", "Conga grave"]
    ]

    /// Octet 11 du preset (0-39).
    public static var amps: [String] { ampsFR.map(L) }
    public static let ampsFR = [
        "Fender Bassman", "Fender Deluxe Reverb", "Fender Twin Reverb", "Fender Tweed Deluxe", "Fender Champ",
        "Marshall JTM-45", "Marshall Plexi", "Marshall JCM800", "Marshall JCM2000", "Vox AC30", "Vox AC15",
        "Roland Jazz Chorus", "Hiwatt DR103", "Mesa Boogie Mark II", "Mesa Dual Rectifier", "Soldano SLO-100",
        "Bogner Uberschall", "Diezel VH4", "ENGL Powerball", "Peavey 5150 MkII", "Bogner Ecstasy",
        "Budda Twinmaster", "Matchless Chieftain", "RLD Intense", "RLD Mid", "RLD Sizzle", "RLD Plexi (A2)",
        "RLD Scoop", "RLD Crisp", "RLD Hollow", "RLD Bite", "RLD Neck", "RLD Solid", "Acoustic 360",
        "Ampeg SVT", "Gallien-Krueger 800RB", "SWR SM-500", "Fuzz Tone", "Octave Fuzz", "Préampli micro"
    ]

    /// Octet 8 du preset, bits 0-3 (0-10).
    public static var modSources: [String] { modSourcesFR.map(L) }
    public static let modSourcesFR = [
        "Aucune", "Séquenceur", "Générateur d'enveloppe", "LFO", "Enveloppe audio", "Crête maintenue",
        "Enveloppe × LFO", "Enveloppe × crête", "LFO × séquence", "Note MIDI", "Séquence + note MIDI"
    ]

    /// Octet 8 du preset, bits 4-7 (0-4).
    public static var lfoWaves: [String] { lfoWavesFR.map(L) }
    public static let lfoWavesFR = ["Triangle", "Sinus", "Dent de scie", "Carré", "Aléatoire"]

    /// Octet 3 du preset, bits 4-7 (0-9).
    public static var filterTypes: [String] { filterTypesFR.map(L) }
    public static let filterTypesFR = [
        "—", "Passe-bas 2 pôles", "Passe-bas 4 pôles", "Passe-bande", "Coupe-bande", "Passe-haut",
        "Flanger", "Flanger inversé", "Vibrato", "Volume"
    ]

    /// Octet 9 du preset, bits 6-7.
    public static var fxOrders: [String] { fxOrdersFR.map(L) }
    public static let fxOrdersFR = [
        "Mod > Comp > Ampli", "Comp > Ampli > Mod", "Mod > Ampli > Comp", "Ampli > Mod > Comp"
    ]

    /// Octets 27-28 du preset (0-21).
    public static var pedalDestinations: [String] { pedalDestinationsFR.map(L) }
    public static let pedalDestinationsFR = [
        "Aucune", "Mod FX-Dry", "Mod stéréo", "Mod speed", "Mod depth", "Mod fréquence", "Mod résonance",
        "Ampli volume", "Ampli drive", "Ampli basses", "Ampli médiums", "Ampli aigus", "Comp drive",
        "Delay volume", "Delay temps", "Delay répétitions", "Delay stéréo", "Reverb volume",
        "Batterie volume", "Batterie FX Send", "Batterie timebase", "Tempo"
    ]

    /// Octet 29 du preset (manuel p. 44-45).
    public static var effectSwitch: [String] { effectSwitchFR.map(L) }
    public static let effectSwitchFR = [
        "Boost", "Ampli", "Mod FX", "Comp", "Delay", "Reverb",
        "Boost+Mod", "Boost+Comp", "Boost+Delay", "Boost+Reverb", "Ampli+Mod", "Ampli+Comp",
        "Ampli+Delay", "Ampli+Reverb", "Mod+Comp", "Mod+Delay", "Mod+Reverb", "Comp+Delay",
        "Comp+Reverb", "Delay+Reverb",
        "Boost+Mod+Comp", "Boost+Mod+Delay", "Boost+Mod+Reverb", "Boost+Comp+Delay", "Boost+Comp+Reverb",
        "Boost+Delay+Reverb", "Ampli+Mod+Comp", "Ampli+Mod+Delay", "Ampli+Mod+Reverb", "Ampli+Comp+Delay",
        "Ampli+Comp+Reverb", "Ampli+Delay+Reverb", "Mod+Comp+Delay", "Mod+Comp+Reverb", "Mod+Delay+Reverb",
        "Comp+Delay+Reverb",
        "Bypass", "Batterie muette", "Grosse caisse muette", "Caisse claire muette", "Charleston muet",
        "Percussions muettes", "Start/Stop", "Intro/Fin", "Relancer", "Stop", "Tap tempo", "Tap delay",
        "Accordeur", "Dernier drumbeat", "Dernier preset", "Drumbeat +", "Drumbeat −", "Preset +", "Preset −"
    ]

    /// Footswitches (réglages système 32-45) : « Aucune », « Effect Switch », puis la liste ci-dessus (vérifié).
    public static var footSwitchDestinations: [String] { [L("Aucune"), "Effect Switch"] + effectSwitch }

    /// Speed 100-115 : vitesses calées sur le tempo.
    public static var speedRates: [String] { speedRatesFR.map(L) }
    public static let speedRatesFR = [
        "8 mesures", "4 mesures", "2 mesures", "2 mes. triolet", "1 mesure", "1 mes. triolet",
        "1/2", "1/2 triolet", "1/4", "1/4 triolet", "1/8", "1/8 triolet", "1/16", "1/16 triolet",
        "1/32", "1/32 triolet"
    ]

    /// Delay Time 100-118 : durées calées sur le tempo.
    public static var delayRates: [String] { delayRatesFR.map(L) }
    public static let delayRatesFR = [
        "2 mesures", "2 mes. triolet", "1 mesure pointée", "1 mesure", "1 mes. triolet", "1/2 pointée",
        "1/2", "1/2 triolet", "1/4 pointée", "1/4", "1/4 triolet", "1/8 pointée", "1/8", "1/8 triolet",
        "1/16 pointée", "1/16", "1/16 triolet", "1/32", "1/32 triolet"
    ]

    /// Timebase du drumbeat (codes 5-17 annoncés pour un logiciel futur).
    public static let timebases = [
        "8n", "8t", "16n", "16h", "16s", "9", "10", "10h", "10s", "11", "12", "12h", "12s",
        "13", "14", "14h", "14s", "15"
    ]

    /// Reverb Time (octet 24, bits 0-3) : 0-4, affiché 1-5 par SoundTower.
    public static var reverbRooms: [String] { reverbRoomsFR.map(L) }
    public static let reverbRoomsFR = ["Très petite pièce", "Petite pièce", "Pièce moyenne", "Grande pièce", "Très grande pièce"]

    // MARK: - Mise en forme de valeurs

    public static func speed(_ v: Int) -> String {
        v < 100 ? Lf("%d (ou attaque-déclin %d-%d)", v, v / 10, v % 10) : name(speedRates, v - 100)
    }

    public static func delayTime(_ v: Int) -> String {
        v < 100 ? "\(v * 10) ms" : name(delayRates, v - 100)
    }

    /// Pedal Amount : 0-198 = −99…+99 ajouté, 199 = mise à l'échelle.
    public static func pedalAmount(_ v: Int) -> String {
        if v == 199 { return L("échelle") }
        let s = v - 99
        return s > 0 ? "+\(s)" : "\(s)"
    }

    /// Envoi de la batterie : 0-99 délai, 100-199 entrée de la chaîne, 200-249 réverbération.
    public static func drumSend(_ v: Int) -> String {
        switch v {
        case 0..<100: return Lf("délai %d", v)
        case 100..<200: return Lf("entrée %d", v - 100)
        default: return Lf("réverb %d", v - 200)
        }
    }

    /// Treble/Dist : 0 = rien, 1-10 = aigus t0-t90, 11-20 = distorsion d0-d90.
    public static func drumTone(_ v: Int) -> String {
        switch v {
        case 0: return "—"
        case 1...10: return Lf("aigus t%d", (v - 1) * 10)
        case 11...20: return Lf("distorsion d%d", (v - 11) * 10)
        default: return "?\(v)"
        }
    }
}
