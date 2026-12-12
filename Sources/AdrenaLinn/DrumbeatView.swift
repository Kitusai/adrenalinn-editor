import SwiftUI
import AdrenaLinnCore

/// Fenêtre Drumbeat, sur le modèle de SoundTower : trois lignes par instrument
/// (fort / moyen / doux, ou les trois sons des percussions), son et volume à gauche, réglages dessous.
struct DrumbeatScreen: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        VStack(spacing: 0) {
            EditorHeader(library: m.library, kind: .drumbeat)
            HStack(spacing: 0) {
                VStack(spacing: 12) {
                    if let d = m.drumbeat {
                        DrumGrid(d: d)
                        DrumSettingsRow(d: d)
                        Spacer(minLength: 0)
                    } else {
                        Spacer()
                        Text(m.connected ? L("Lecture de la pédale…") : L("Choisissez la connexion MIDI dans la fenêtre principale."))
                            .foregroundColor(Theme.dim)
                        Spacer()
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(Theme.stroke)
                LeftColumn(library: m.library, kind: .drumbeat)
                    .frame(width: 260)
            }
        }
        .background(Theme.bg)
        .overlay(alignment: .top) { ToastView() }
    }
}

/// Couleurs des instruments, comme SoundTower : grosse caisse rouge, caisse claire jaune, charleston vert, percussions bleu.
enum DrumColors {
    static let all = [Theme.danger, Color(hex: 0xF2C230), Theme.led, Theme.band]
}

struct DrumGrid: View {
    @EnvironmentObject var m: AppModel
    let d: ALDrumbeat

    private let names = [L("Grosse caisse"), L("Caisse claire"), L("Charleston"), L("Percussions")]
    @State private var confirmClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: GridGeometry.drumGap) {
                    ForEach(0..<4, id: \.self) { drum in
                        DrumRowHeader(d: d, drum: drum, name: names[drum])
                            .frame(width: 210, height: GridGeometry.blockHeight)
                    }
                }
                .padding(.top, GridGeometry.headerHeight)
                DrumGridCanvas(steps: (0..<32).map { d.b(12 + $0) }, timebase: d.timebase) { drum, step, value in
                    m.setDrumStep(drum, step, value)
                }
                .frame(height: GridGeometry.totalHeight)
                .overlay(alignment: .topLeading) {
                    GeometryReader { geo in
                        let cell = GridGeometry.cellWidth(geo.size.width)
                        PlayheadBar(timebase: d.timebase, x: { GridGeometry.x($0, cell) }, width: cell,
                                    top: GridGeometry.headerHeight - 2,
                                    height: GridGeometry.totalHeight - GridGeometry.headerHeight + 2)
                    }
                }
            }
            PlayheadHint()
            HStack {
                Text(L("Lignes : fort, moyen, doux (percussions : son 1, 2, 3). Un clic pose la note, un second clic l'efface."))
                    .font(.system(size: 11)).foregroundColor(Theme.dim)
                Spacer()
                Button { confirmClear = true } label: { Label(L("Effacer les notes"), systemImage: "eraser") }
                    .buttonStyle(DarkButtonStyle())
            }
            .alert(L("Effacer toutes les notes ?"), isPresented: $confirmClear) {
                Button(L("Annuler"), role: .cancel) {}
                Button(L("Effacer"), role: .destructive) { m.clearDrumbeatNotes() }
            } message: {
                Text(L("Les 32 pas des quatre instruments sont vidés dans le tampon de la pédale. Les sons, volumes et réglages ne changent pas. « Relire » ne les ramène pas : enregistrez d'abord le drumbeat si vous voulez le garder."))
            }
        }
    }
}

/// Dimensions de la grille, communes aux en-têtes et au dessin.
enum GridGeometry {
    static let headerHeight: CGFloat = 34
    static let lineHeight: CGFloat = 22
    static let lineGap: CGFloat = 2
    static let drumGap: CGFloat = 10
    static let beatGap: CGFloat = 5
    static let barGap: CGFloat = 16
    static var blockHeight: CGFloat { 3 * lineHeight + 2 * lineGap }
    static var totalHeight: CGFloat { headerHeight + 4 * blockHeight + 3 * drumGap }

    /// Largeur d'une case pour une largeur totale donnée : toutes les cases sont égales.
    static func cellWidth(_ width: CGFloat) -> CGFloat { (width - 6 * beatGap - barGap) / 32 }

    /// Bord gauche du pas `i` (écarts réguliers entre les temps et entre les deux mesures).
    static func x(_ i: Int, _ cell: CGFloat) -> CGFloat {
        let beatsBefore = (i % 16) / 4 + (i >= 16 ? 3 : 0)
        return CGFloat(i) * cell + CGFloat(beatsBefore) * beatGap + (i >= 16 ? barGap : 0)
    }

    static func y(drum: Int, line: Int) -> CGFloat {
        headerHeight + CGFloat(drum) * (blockHeight + drumGap) + CGFloat(line) * (lineHeight + lineGap)
    }
}

/// La grille entière dessinée d'un bloc (au lieu de 384 boutons) : rapide, cases toutes égales.
struct DrumGridCanvas: View {
    /// Octets 12-43 du drumbeat (2 bits par instrument).
    let steps: [Int]
    let timebase: Int
    /// (instrument, pas, nouvelle valeur 0-3)
    let onSet: (Int, Int, Int) -> Void

    private func enabled(_ i: Int) -> Bool {
        switch timebase {
        case 0: return i % 2 == 0
        case 1: return i % 4 != 3
        default: return true
        }
    }

    private func value(_ drum: Int, _ i: Int) -> Int { (steps[i] >> (2 * drum)) & 3 }

    /// Ligne 0 = fort (3), 1 = moyen (2), 2 = doux (1) ; percussions : ligne = son 1, 2, 3.
    private func level(_ drum: Int, _ line: Int) -> Int { drum == 3 ? line + 1 : 3 - line }

    var body: some View {
        GeometryReader { geo in
            let cell = GridGeometry.cellWidth(geo.size.width)
            Canvas { ctx, _ in
                // Numéros des pas
                for i in 0..<32 {
                    let label = Text("\(i % 16 + 1)")
                        .font(.system(size: 10, weight: i % 4 == 0 ? .bold : .regular))
                        .foregroundColor(i % 4 == 0 ? .white : (enabled(i) ? Color.white.opacity(0.7) : Color.white.opacity(0.3)))
                    ctx.draw(label, at: CGPoint(x: GridGeometry.x(i, cell) + cell / 2, y: GridGeometry.headerHeight - 10))
                }
                // Titres des deux mesures
                for bar in 0..<2 {
                    let t = Text(bar == 0 ? L("MESURE 1") : L("MESURE 2"))
                        .font(.system(size: 10, weight: .bold)).foregroundColor(Theme.dim)
                    ctx.draw(t, at: CGPoint(x: GridGeometry.x(bar * 16, cell) + 2, y: 6), anchor: .leading)
                }
                for drum in 0..<4 {
                    let color = DrumColors.all[drum]
                    for line in 0..<3 {
                        let y = GridGeometry.y(drum: drum, line: line)
                        let lv = level(drum, line)
                        for i in 0..<32 {
                            let r = CGRect(x: GridGeometry.x(i, cell) + 1, y: y, width: cell - 2, height: GridGeometry.lineHeight)
                            let box = Path(roundedRect: r, cornerRadius: 2)
                            // Toutes les cases bien visibles ; celles des temps (1, 5, 9, 13) un peu plus claires.
                            // Les pas inutilisés par la base de temps restent sombres.
                            let beat = i % 4 == 0
                            let fill = enabled(i) ? Color(hex: beat ? 0x383E45 : 0x2E3338) : Color(hex: 0x1A1C1F)
                            ctx.fill(box, with: .color(fill))
                            ctx.stroke(box, with: .color(Color.white.opacity(!enabled(i) ? 0.06 : (beat ? 0.34 : 0.22))), lineWidth: 1)
                            if value(drum, i) == lv {
                                let mark = Path(roundedRect: r.insetBy(dx: max(2, cell * 0.12), dy: 5), cornerRadius: 2)
                                ctx.fill(mark, with: .color(color))
                            }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { g in
                hit(g.location, cell: cell)
            })
        }
    }

    /// Clic : pose la note de la ligne touchée, ou l'efface si elle y est déjà.
    private func hit(_ p: CGPoint, cell: CGFloat) {
        guard let i = (0..<32).first(where: { p.x >= GridGeometry.x($0, cell) && p.x < GridGeometry.x($0, cell) + cell }) else { return }
        for drum in 0..<4 {
            for line in 0..<3 {
                let y = GridGeometry.y(drum: drum, line: line)
                if p.y >= y && p.y < y + GridGeometry.lineHeight + GridGeometry.lineGap {
                    let lv = level(drum, line)
                    onSet(drum, i, value(drum, i) == lv ? 0 : lv)
                    return
                }
            }
        }
    }
}

/// Nom, son et volume d'un instrument (son × 10 + volume dans l'octet).
struct DrumRowHeader: View {
    @EnvironmentObject var m: AppModel
    let d: ALDrumbeat
    let drum: Int
    let name: String

    private var lists: [String] {
        switch drum {
        case 0: return Tables.kickSounds
        case 1: return Tables.snareSounds
        case 2: return Tables.hihatSounds
        default: return Tables.percussionBanks.map { $0.joined(separator: " / ") }
        }
    }

    var body: some View {
        let index = 4 + drum
        let v = d.b(index)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(DrumColors.all[drum]).frame(width: 10, height: 10)
                Text(name).font(.system(size: 13, weight: .heavy)).foregroundColor(.white)
                Spacer()
                Text("\(v % 10)").font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.led)
                    .padding(.horizontal, 5)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 3))
                    .help(L("Volume dans le mélange (0-9)"))
            }
            Picker("", selection: Binding(get: { v / 10 }, set: { m.setDrum(index, $0 * 10 + v % 10) })) {
                ForEach(Array(lists.enumerated()), id: \.offset) { k, n in Text(n).tag(k + 1) }
            }
            .labelsHidden().pickerStyle(.menu).controlSize(.small)
            HSlider(value: v % 10, range: 0...9, defaultValue: 7, tint: DrumColors.all[drum]) { m.setDrum(index, (v / 10) * 10 + $0) }
        }
    }
}

/// Réglages du drumbeat, en cases grises sous la grille, avec START.
struct DrumSettingsRow: View {
    @EnvironmentObject var m: AppModel
    let d: ALDrumbeat

    var body: some View {
        let send = d.b(1)
        let sendMode = send < 100 ? 0 : (send < 200 ? 1 : 2)
        let tone = d.b(2)
        let toneMode = tone == 0 ? 0 : (tone <= 10 ? 1 : 2)
        HStack(spacing: 4) {
            StartButton()
                .frame(width: 110)
            MatrixCell(title: "VOLUME") {
                CellSlider(value: d.b(0), range: 0...99, defaultValue: 80) { m.setDrum(0, $0) }
            }
            MatrixCell(title: "FX SEND") {
                HStack(spacing: 3) {
                    ForEach(Array([L("Delay"), L("Entrée"), L("Reverb")].enumerated()), id: \.offset) { i, label in
                        FilterChip(label: label, on: i == sendMode, light: true) {
                            m.setDrum(1, i * 100 + min(i == 2 ? 49 : 99, send % 100))
                        }
                    }
                }
                CellSlider(value: send % 100, range: 0...(sendMode == 2 ? 49 : 99), defaultValue: 0) { m.setDrum(1, sendMode * 100 + $0) }
            }
            MatrixCell(title: "TREBLE/DIST") {
                HStack(spacing: 3) {
                    ForEach(Array([L("Aucun"), L("Aigus"), L("Distorsion")].enumerated()), id: \.offset) { i, label in
                        FilterChip(label: label, on: i == toneMode, light: true) {
                            m.setDrum(2, i == 0 ? 0 : (i == 1 ? 10 : 11))
                        }
                    }
                }
                if toneMode != 0 {
                    CellSlider(value: toneMode == 1 ? tone - 1 : tone - 11, range: 0...9, defaultValue: toneMode == 1 ? 9 : 0,
                               display: { "\($0 * 10)" }) { m.setDrum(2, (toneMode == 1 ? 1 : 11) + $0) }
                }
            }
            MatrixCell(title: "TIMEBASE") {
                CellMenu(value: d.timebase,
                         options: numbered([L("Croches (8n)"), L("Triolets (8t)"), L("Doubles (16n)"),
                                            L("Doubles, demi-swing (16h)"), L("Doubles, swing (16s)")])) { m.setDrum(3, $0) }
            }
            MatrixCell(title: "TEMPO", badge: m.clockIn ? L("HORLOGE MIDI") : nil, badgeHelp: AppModel.clockHelp) {
                CellSlider(value: d.tempo, range: 30...250, defaultValue: 120, display: { "\($0)" }) { m.setDrum(8, $0) }
            }
        }
        .frame(height: 96)
    }
}

/// Commutateur START : voyant + bouton noir, comme le footswitch de la pédale.
struct StartButton: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        Button { m.toggleStart() } label: {
            HStack(spacing: 8) {
                LED(on: m.drumPlaying, size: 11)
                Text("START").font(.system(size: 14, weight: .black))
            }
            .foregroundColor(Theme.led)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .help(L("Lance ou arrête le drumbeat"))
    }
}

/// Commutateur EFFECT : allume ou coupe les effets associés au footswitch dans le preset.
struct EffectButton: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let parts = m.effectParts
        Button { m.pressEffect() } label: {
            HStack(spacing: 8) {
                Text("EFFECT").font(.system(size: 14, weight: .black))
                LED(on: m.effectOn, size: 11)
            }
            .foregroundColor(parts.supported ? Theme.led : Theme.dim)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .disabled(!parts.supported)
        .help(parts.supported
              ? Lf("Effect Switch de ce preset : %@", Tables.name(Tables.effectSwitch, m.preset?.effectSwitch ?? 0))
              : L("La fonction du footswitch de ce preset ne se commande pas depuis l'éditeur."))
    }
}
