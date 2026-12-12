import SwiftUI
import AdrenaLinnCore

/// Matrice du preset, disposée comme sur la pédale (6 rangées × 4 cases, réglage + « Details » en italique).
struct MatrixView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        Group {
            if let p = m.preset {
                VStack(spacing: 4) {
                    modRow1(p)
                    modRow2(p)
                    ampRow1(p)
                    ampRow2(p)
                    delayRow(p)
                    compRevRow(p)
                    if p.isOn(4), p.b(20) < 100, p.b(20) >= 70 {
                        Text(L("Avec la reverb en service, le delay est limité à 700 ms."))
                            .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.warn)
                    }
                }
                .padding(10)
            } else {
                VStack {
                    Spacer()
                    Text(m.connected ? L("Lecture de la pédale…") : L("Choisissez la connexion MIDI en haut à droite."))
                        .foregroundColor(Theme.dim)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    private func modRow1(_ p: ALPreset) -> some View {
            row(L("MOD FX"), on: p.isOn(0), bits: [0]) {
                MatrixCell(title: "MOD EFFECT") {
                    CellMenu(value: p.modEffect, options: numbered(Tables.modEffects)) { m.setModEffect($0) }
                }
                MatrixCell(title: "VARIATION") {
                    CellMenu(value: p.b(1), options: numbered(Tables.variationNames[safe: p.modEffect] ?? [])) { m.setVariation($0) }
                }
                MatrixCell(title: "FX-DRY", detail: L("ordre")) {
                    CellSlider(value: p.b(2), range: 0...99, defaultValue: 99,
                               display: { $0 == 99 ? L("effet") : ($0 == 0 ? L("direct") : "\($0)") }) { m.setPreset(2, $0) }
                } detailContent: {
                    CellMenu(value: p.fxOrder, options: numbered(Tables.fxOrders), small: true) { m.setFxOrder($0) }
                }
                MatrixCell(title: "MOD ON", detail: L("stéréo"), captionDetail: true) {
                    CellToggle(on: p.isOn(0)) { m.setPresetBit(9, bit: 0, $0) }
                } detailContent: {
                    CellSlider(value: p.nibble(3, high: false), range: 0...9, defaultValue: 0, small: true,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(3, high: false, $0) }
                }
            }
    }

    private func modRow2(_ p: ALPreset) -> some View {
            row("", on: nil) {
                MatrixCell(title: "SPEED", detail: L("source")) {
                    SpeedCell(value: p.b(4), envelopeEffect: [7, 8, 9, 12].contains(p.modEffect)) { m.setPreset(4, $0) }
                } detailContent: {
                    CellMenu(value: p.nibble(8, high: false), options: numbered(Tables.modSources), small: true) {
                        m.setPresetNibble(8, high: false, $0)
                    }
                }
                MatrixCell(title: "DEPTH", detail: L("onde du LFO")) {
                    CellSlider(value: p.b(5) - 99, range: -99...99, defaultValue: 0, origin: 0,
                               display: { $0 > 0 ? "+\($0)" : "\($0)" }) { m.setPreset(5, $0 + 99) }
                } detailContent: {
                    CellMenu(value: p.nibble(8, high: true), options: numbered(Tables.lfoWaves), small: true) {
                        m.setPresetNibble(8, high: true, $0)
                    }
                }
                MatrixCell(title: p.modEffect == 9 ? "KEY" : "FREQ", detail: L("type de filtre")) {
                    CellSlider(value: p.b(6), range: 0...99, defaultValue: 50) { m.setPreset(6, $0) }
                } detailContent: {
                    CellMenu(value: p.nibble(3, high: true), options: numbered(Tables.filterTypes), small: true) {
                        m.setPresetNibble(3, high: true, $0)
                    }
                }
                MatrixCell(title: "RESON", detail: L("volume"), captionDetail: true) {
                    CellSlider(value: p.b(7), range: 0...99, defaultValue: 0) { m.setPreset(7, $0) }
                } detailContent: {
                    CellSlider(value: p.b(10), range: 0...99, defaultValue: 50, small: true) { m.setPreset(10, $0) }
                }
            }
    }

    private func ampRow1(_ p: ALPreset) -> some View {
            row(L("AMP"), on: p.isOn(1), bits: [1]) {
                MatrixCell(title: "AMP", detail: L("source pédale 1")) {
                    CellMenu(value: p.amp, options: numbered(Tables.amps)) { m.setPreset(11, $0) }
                } detailContent: {
                    PedalSourceMenu(index: 14)
                }
                MatrixCell(title: "BOOST", detail: L("quantité pédale 1"), captionDetail: true) {
                    CellSlider(value: p.nibble(18, high: true), range: 0...8, defaultValue: 4,
                               display: { "+\(($0 + 1) * 10)" }) { m.setPresetNibble(18, high: true, $0) }
                } detailContent: {
                    PedalAmount(index: 25)
                }
                MatrixCell(title: "AMP VOL", detail: L("destination pédale 1")) {
                    CellSlider(value: p.b(17), range: 0...99, defaultValue: 50) { m.setPreset(17, $0) }
                } detailContent: {
                    CellMenu(value: p.b(27), options: numbered(Tables.pedalDestinations), small: true) { m.setPreset(27, $0) }
                }
                MatrixCell(title: "AMP ON", detail: L("effect switch")) {
                    CellToggle(on: p.isOn(1)) { m.setPresetBit(9, bit: 1, $0) }
                } detailContent: {
                    CellMenu(value: p.effectSwitch, options: numbered(Tables.effectSwitch), small: true) { m.setPreset(29, $0) }
                }
            }
    }

    private func ampRow2(_ p: ALPreset) -> some View {
            row(L("PEDALS"), on: nil) {
                MatrixCell(title: "DRIVE", detail: L("source pédale 2")) {
                    CellSlider(value: p.b(12), range: 0...99, defaultValue: 30) { m.setPreset(12, $0) }
                } detailContent: {
                    PedalSourceMenu(index: 15)
                }
                MatrixCell(title: "BASS", detail: L("quantité pédale 2"), captionDetail: true) {
                    CellSlider(value: p.b(13), range: 0...99, defaultValue: 50) { m.setPreset(13, $0) }
                } detailContent: {
                    PedalAmount(index: 26)
                }
                MatrixCell(title: "MID", detail: L("destination pédale 2")) {
                    CellSlider(value: p.b(14), range: 0...99, defaultValue: 50) { m.setPreset(14, $0) }
                } detailContent: {
                    CellMenu(value: p.b(28), options: numbered(Tables.pedalDestinations), small: true) { m.setPreset(28, $0) }
                }
                MatrixCell(title: "TREBLE", detail: L("aigus après"), captionDetail: true) {
                    CellSlider(value: p.b(15), range: 0...99, defaultValue: 50) { m.setPreset(15, $0) }
                } detailContent: {
                    CellSlider(value: p.nibble(16, high: true), range: 0...9, defaultValue: 9, small: true,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(16, high: true, $0) }
                }
            }
    }

    private func delayRow(_ p: ALPreset) -> some View {
            row(L("DELAY"), on: p.isOn(3), bits: [3]) {
                MatrixCell(title: "DELAY VOL") {
                    CellSlider(value: p.b(19), range: 0...99, defaultValue: 40) { m.setPreset(19, $0) }
                }
                MatrixCell(title: "DLY TIME", detail: L("aigus"), captionDetail: true) {
                    DelayTimeCell(value: p.b(20)) { m.setPreset(20, $0) }
                } detailContent: {
                    CellSlider(value: p.nibble(22, high: true), range: 0...9, defaultValue: 9, small: true,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(22, high: true, $0) }
                }
                MatrixCell(title: "DELAY REPEATS") {
                    CellSlider(value: p.b(21), range: 0...99, defaultValue: 20) { m.setPreset(21, $0) }
                }
                MatrixCell(title: "DLY ON", detail: L("stéréo"), captionDetail: true) {
                    CellToggle(on: p.isOn(3)) { m.setPresetBit(9, bit: 3, $0) }
                } detailContent: {
                    CellSlider(value: p.nibble(22, high: false), range: 0...9, defaultValue: 0, small: true,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(22, high: false, $0) }
                }
            }
    }

    private func compRevRow(_ p: ALPreset) -> some View {
            row(L("CMP REV"), on: p.isOn(2) || p.isOn(4), bits: [2, 4]) {
                MatrixCell(title: "COMP DRIVE") {
                    CellSlider(value: p.nibble(18, high: false), range: 0...9, defaultValue: 5,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(18, high: false, $0) }
                }
                MatrixCell(title: "COMP ON", detail: L("volume"), captionDetail: true) {
                    CellToggle(on: p.isOn(2)) { m.setPresetBit(9, bit: 2, $0) }
                } detailContent: {
                    CellSlider(value: p.nibble(16, high: false), range: 0...9, defaultValue: 5, small: true,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(16, high: false, $0) }
                }
                MatrixCell(title: "REV VOL", detail: L("pièce")) {
                    CellSlider(value: p.b(23), range: 0...99, defaultValue: 20) { m.setPreset(23, $0) }
                } detailContent: {
                    CellMenu(value: p.nibble(24, high: false), options: numbered(Tables.reverbRooms), small: true) {
                        m.setPresetNibble(24, high: false, $0)
                    }
                }
                MatrixCell(title: "REV ON", detail: L("aigus"), captionDetail: true) {
                    CellToggle(on: p.isOn(4)) { m.setPresetBit(9, bit: 4, $0) }
                } detailContent: {
                    CellSlider(value: p.nibble(24, high: true), range: 0...9, defaultValue: 9, small: true,
                               display: { "\($0 * 10)" }) { m.setPresetNibble(24, high: true, $0) }
                }
            }
    }

    /// Une rangée : étiquette avec son voyant, puis 4 cases.
    /// `bits` : bits de l'octet 9 que le voyant met en service ou hors service (un clic sur le voyant ou le nom).
    private func row<Content: View>(_ label: String, on: Bool?, bits: [Int] = [],
                                    @ViewBuilder _ cells: () -> Content) -> some View {
        HStack(spacing: 4) {
            Button { if !bits.isEmpty { m.toggleEffects(bits: bits) } } label: {
                HStack(spacing: 6) {
                    if let o = on { LED(on: o, size: 10) } else { Color.clear.frame(width: 10, height: 10) }
                    Text(label).font(.system(size: 12, weight: .heavy)).foregroundColor(.white)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(width: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(bits.isEmpty)
            cells()
        }
        .frame(maxHeight: .infinity)
    }
}

/// Speed : vitesse libre (0-99), calée sur le tempo (100-115) ou attaque-déclin (dizaines/unités).
struct SpeedCell: View {
    let value: Int
    let envelopeEffect: Bool
    let onChange: (Int) -> Void
    @State private var forced: Int?

    private var mode: Int {
        if value >= 100 { return 1 }
        return forced ?? (envelopeEffect ? 2 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(Array([L("Libre"), L("Tempo"), L("Att.-Décl.")].enumerated()), id: \.offset) { i, label in
                    FilterChip(label: label, on: i == mode, light: true) {
                        forced = i
                        if i == 1 && value < 100 { onChange(110) }
                        if i != 1 && value >= 100 { onChange(i == 2 ? 25 : 50) }
                    }
                }
            }
            switch mode {
            case 1:
                CellMenu(value: value, options: numbered(Tables.speedRates, start: 100)) { onChange($0) }
            case 2:
                HStack(spacing: 6) {
                    CellSlider(value: value / 10, range: 0...9, defaultValue: 2, display: { "A \($0)" }) { onChange($0 * 10 + value % 10) }
                    CellSlider(value: value % 10, range: 0...9, defaultValue: 5, display: { "D \($0)" }) { onChange((value / 10) * 10 + $0) }
                }
            default:
                CellSlider(value: value, range: 0...99, defaultValue: 50) { onChange($0) }
            }
        }
    }
}

/// Temps du delay : libre (0-990 ms) ou calé sur le tempo.
struct DelayTimeCell: View {
    let value: Int
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            FilterChip(label: value >= 100 ? L("Tempo") : L("ms"), on: true, light: true) {
                onChange(value >= 100 ? 30 : 112)
            }
            .help(L("Basculer entre un temps libre et un temps calé sur le tempo"))
            if value >= 100 {
                CellMenu(value: value, options: numbered(Tables.delayRates, start: 100)) { onChange($0) }
            } else {
                CellSlider(value: value, range: 0...99, defaultValue: 30, display: { "\($0 * 10)" }) { onChange($0) }
            }
        }
    }
}

/// Source d'une pédale MIDI (réglage système : CC 1-99, « aucune »).
struct PedalSourceMenu: View {
    @EnvironmentObject var m: AppModel
    let index: Int

    var body: some View {
        CellMenu(value: m.systemValue(index) ?? 0,
                 options: [(0, L("Aucune"))] + (1...99).map { ($0, Lf("CC %d", $0)) }, small: true) { m.setSystem(index, $0) }
    }
}

/// Quantité d'une pédale MIDI : −99…+99 ajouté, ou « échelle ».
struct PedalAmount: View {
    @EnvironmentObject var m: AppModel
    let index: Int

    var body: some View {
        let a = m.preset?.b(index) ?? 99
        let scale = a == 199
        HStack(spacing: 4) {
            FilterChip(label: L("Éch."), on: scale, light: true) { m.setPreset(index, scale ? 149 : 199) }
                .help(L("Échelle : la pédale fait varier le réglage de 0 à sa valeur actuelle. Sinon, elle ajoute la quantité choisie."))
            if scale {
                Spacer(minLength: 0)
            } else {
                CellSlider(value: a - 99, range: -99...99, defaultValue: 0, origin: 0, small: true,
                           display: { $0 > 0 ? "+\($0)" : "\($0)" }) { m.setPreset(index, $0 + 99) }
            }
        }
    }
}
