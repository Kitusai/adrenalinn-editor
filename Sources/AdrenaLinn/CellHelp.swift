import SwiftUI
import AppKit
import AdrenaLinnCore

/// Info-bulles des cases (au survol du titre), désactivables dans le panneau de connexion et les Réglages.
/// Placées sur les titres seulement, elles ne ralentissent pas les curseurs.
enum CellHelp {
    static let key = "showTooltips"

    /// Texte de l'info-bulle d'une case, d'après son titre (français ; traduit par L()).
    static func text(_ title: String) -> String? {
        let t = title == "PEDAL 1" ? "PÉDALE 1" : (title == "PEDAL 2" ? "PÉDALE 2" : title)
        return texts[t].map { L($0) }
    }

    private static let texts: [String: String] = [
        "MOD EFFECT": "Effet de modulation du preset : trémolo, filtres, séquences, arpégiateur, chorus, flanger, wah, talk box…",
        "VARIATION": "Variante de l'effet choisi. Pour les séquences, « Utilisateur » joue la séquence de la fenêtre Séquenceur.",
        "FX-DRY": "Mélange entre l'effet de modulation et le son direct. En dessous : l'ordre des effets dans la chaîne.",
        "MOD ON": "Met l'effet de modulation en service. En dessous : la largeur stéréo de l'effet.",
        "SPEED": "Vitesse de l'effet : libre (0-99), calée sur le tempo, ou attaque et déclin pour les effets à enveloppe. En dessous : la source de modulation.",
        "DEPTH": "Profondeur de la modulation, de −99 à +99. En dessous : la forme d'onde du LFO.",
        "FREQ": "Fréquence de base du filtre. En dessous : le type de filtre.",
        "KEY": "Tonalité de l'arpégiateur. En dessous : le type de filtre.",
        "RESON": "Résonance du filtre. En dessous : le volume de l'effet de modulation.",
        "AMP": "Modèle d'ampli, de préampli ou de distorsion. En dessous : le CC MIDI de la pédale d'expression 1.",
        "BOOST": "Gain supplémentaire avant l'ampli. En dessous : ce que la pédale d'expression 1 ajoute (ou « Scale »).",
        "AMP VOL": "Volume de sortie de l'ampli. En dessous : le réglage que commande la pédale d'expression 1.",
        "AMP ON": "Met l'ampli en service. En dessous : ce que le footswitch EFFECT allume ou coupe dans ce preset.",
        "DRIVE": "Saturation de l'ampli. En dessous : le CC MIDI de la pédale d'expression 2.",
        "BASS": "Graves de l'ampli. En dessous : ce que la pédale d'expression 2 ajoute (ou « Scale »).",
        "MID": "Médiums de l'ampli. En dessous : le réglage que commande la pédale d'expression 2.",
        "TREBLE": "Aigus de l'ampli. En dessous : les aigus après l'ampli (correction finale).",
        "DELAY VOL": "Volume des répétitions du delay.",
        "DLY TIME": "Temps du delay, en millisecondes ou calé sur le tempo. En dessous : les aigus des répétitions.",
        "DELAY REPEATS": "Nombre de répétitions (réinjection).",
        "DLY ON": "Met le delay en service. En dessous : la largeur stéréo des répétitions.",
        "COMP DRIVE": "Intensité du compresseur (sustain), avant l'ampli.",
        "COMP ON": "Met le compresseur en service. En dessous : son volume de sortie.",
        "REV VOL": "Volume de la réverb. En dessous : la taille de la pièce.",
        "REV ON": "Met la réverb en service. En dessous : ses aigus.",
        "PRESET": "Preset en cours. En dessous : la banque que sélectionnent les messages Program Change.",
        "DRUMBEAT": "Drumbeat en cours. En dessous : « Preset Sets Drumbeat », qui fait appeler à chaque preset son drumbeat.",
        "TEMPO": "Tempo en BPM. En dessous (fenêtre principale) : d'où vient le tempo — System (unique), Drumbeat (celui de chaque drumbeat) ou Preset (celui de chaque preset).",
        "VOLUME": "Volume général. En dessous : la balance guitare (i) / batterie (d), EQU pour égal, SEP pour des sorties séparées.",
        "CHAN": "Canal MIDI sur lequel la pédale reçoit les Program Change et les CC.",
        "SYNC": "Horloge MIDI : ignorée, reçue (In), envoyée (Out) ou reçue et envoyée (I-O). En Out ou I-O, l'éditeur affiche la progression du rythme.",
        "GATE": "Noise gate de la pédale : arrêt, ou seuil de 1 (très sensible) à 9 (il faut jouer fort).",
        "DIR/AMP": "Égalisation de sortie : pour une console ou des moniteurs (Direct), ou pour un ampli guitare.",
        "MIDI DRUMS": "Joue les sons de batterie avec les notes MIDI 36 à 45 reçues.",
        "PÉDALE 1": "CC MIDI écouté par la pédale d'expression 1 (4 par défaut). Un DAW peut l'automatiser.",
        "PÉDALE 2": "CC MIDI écouté par la pédale d'expression 2 (11 par défaut). Un DAW peut l'automatiser.",
        "PROG CHNG": "Ce que sélectionnent les messages Program Change reçus : presets, drumbeats, ou rien.",
        "FX SEND": "Où la batterie entre dans les effets : delay, entrée de la chaîne, ou réverb, avec sa quantité.",
        "TREBLE/DIST": "Aigus ou distorsion ajoutés à la batterie.",
        "TIMEBASE": "Valeur des pas : croches, triolets, doubles croches, avec ou sans swing. Les séquences suivent aussi ce réglage.",
    ]
}

/// Réglage « Afficher les info-bulles ».
struct TooltipToggle: View {
    @AppStorage(CellHelp.key) private var show = true
    var body: some View { Toggle(L("Afficher les info-bulles"), isOn: $show) }
}

/// Info-bulle AppKit posée sur une vue (plus fiable que `.help` sur un simple texte).
struct ToolTipArea: NSViewRepresentable {
    let text: String
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.toolTip = text.isEmpty ? nil : text
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {
        v.toolTip = text.isEmpty ? nil : text
    }
}

extension View {
    /// Info-bulle (rien si le texte est vide).
    func toolTip(_ text: String?) -> some View {
        overlay(ToolTipArea(text: text ?? ""))
    }
}
