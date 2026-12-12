import SwiftUI
import AppKit
import AdrenaLinnCore

/// Fenêtres à part, redimensionnables, qui gardent leur place d'une fois sur l'autre.
@MainActor
class AuxWindow {
    private var window: NSWindow?
    let name: String
    let title: String
    let size: NSSize
    let minSize: NSSize

    init(name: String, title: String, size: NSSize, minSize: NSSize) {
        self.name = name
        self.title = title
        self.size = size
        self.minSize = minSize
    }

    func content(model: AppModel) -> AnyView { AnyView(EmptyView()) }

    func show(model: AppModel) {
        if let w = window {
            w.makeKeyAndOrderFront(nil)
            return
        }
        let root = LanguageRoot { self.content(model: model) }
            .frame(minWidth: minSize.width, minHeight: minSize.height)
            .preferredColorScheme(.dark)
        let host = NSHostingController(rootView: AnyView(root))
        let w = NSWindow(contentViewController: host)
        w.title = title
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        w.setContentSize(size)
        w.isReleasedWhenClosed = false
        w.setFrameAutosaveName(name)
        window = w
        w.makeKeyAndOrderFront(nil)
    }
}

/// Séquence utilisateur du preset.
final class SequencerWindow: AuxWindow {
    static let shared = SequencerWindow(name: "AdrenaLinnSequencer", title: L("Séquenceur — AdrenaLinn III"),
                                        size: NSSize(width: 1200, height: 600), minSize: NSSize(width: 940, height: 500))
    override func content(model: AppModel) -> AnyView {
        AnyView(SequencerScreen().environmentObject(model))
    }
}

/// Drumbeat (grille façon SoundTower).
final class DrumbeatWindow: AuxWindow {
    static let shared = DrumbeatWindow(name: "AdrenaLinnDrumbeat4", title: L("Drumbeat — AdrenaLinn III"),
                                       size: NSSize(width: 1440, height: 600), minSize: NSSize(width: 1200, height: 575))
    override func content(model: AppModel) -> AnyView {
        AnyView(DrumbeatScreen().environmentObject(model))
    }
}

struct SequencerScreen: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if let p = m.preset {
                SequencerBand(p: p)
                SequencerControls(p: p)
                SequencerTools(p: p)
                BigSequence(p: p, timebase: m.drumbeat?.timebase ?? 2)
                    .padding(16)
                PlayheadHint().padding(.horizontal, 16).padding(.bottom, 4)
                Text(L("Glisser dans la grille : niveau de chaque pas · rangée de voyants : enveloppe du pas (attaque et déclin réglés ci-dessus). Les réglages partent tout de suite dans la pédale."))
                    .font(.system(size: 11)).foregroundColor(Theme.dim)
                    .padding(.horizontal, 16).padding(.bottom, 12)
            } else {
                Spacer()
                Text(L("Aucun preset lu : connectez la pédale dans la fenêtre principale.")).foregroundColor(Theme.dim)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .overlay(alignment: .top) { ToastView() }
    }
}

/// Bande bleue du haut : preset, effet, variation.
struct SequencerBand: View {
    @EnvironmentObject var m: AppModel
    let p: ALPreset

    private var isSequence: Bool { [7, 8, 9].contains(p.modEffect) }

    var body: some View {
        HStack(spacing: 14) {
            Text("SEQUENCER").font(.system(size: 20, weight: .black)).foregroundColor(Theme.ink)
            LEDNumber(value: m.activePreset)
            Text(m.loadedPresetEntry?.item.name ?? m.presetName(m.activePreset))
                .font(.system(size: 16, weight: .bold)).foregroundColor(Theme.ink).lineLimit(1)
            Spacer()
            Picker("", selection: Binding(get: { p.modEffect }, set: { m.setModEffect($0) })) {
                if !isSequence { Text(Tables.name(Tables.modEffects, p.modEffect)).tag(p.modEffect) }
                Text(L("Séquence de trémolo")).tag(7)
                Text(L("Séquence de filtre")).tag(8)
                Text(L("Arpégiateur")).tag(9)
            }
            .labelsHidden().pickerStyle(.menu).frame(width: 190)
            if isSequence {
                Picker("", selection: Binding(get: { p.b(1) }, set: { m.setVariation($0) })) {
                    ForEach(0..<21, id: \.self) { v in
                        Text(Tables.variationName(effect: p.modEffect, variation: v)).tag(v)
                    }
                }
                .labelsHidden().pickerStyle(.menu).frame(width: 150)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Theme.band)
    }
}

/// Réglages qui façonnent la séquence (cases grises, comme la matrice de la pédale).
struct SequencerControls: View {
    @EnvironmentObject var m: AppModel
    let p: ALPreset

    var body: some View {
        let speed = p.b(4)
        VStack(alignment: .leading, spacing: 8) {
            if [7, 8, 9].contains(p.modEffect) && p.b(1) != 20 {
                HStack {
                    LED(on: true, color: Theme.warn)
                    Text(L("La pédale joue une séquence d'usine : la grille ci-dessous (séquence utilisateur) ne s'entend qu'avec la variation « Utilisateur »."))
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.ink)
                    Spacer()
                    Button(L("Passer en « Utilisateur »")) { m.setVariation(20) }.buttonStyle(SoftButtonStyle())
                }
            }
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 8) {
                    if speed < 100 {
                        SliderRow(label: L("Attaque"), value: speed / 10, range: 0...9, defaultValue: 2) { m.setPreset(4, $0 * 10 + speed % 10) }
                        SliderRow(label: L("Déclin"), value: speed % 10, range: 0...9, defaultValue: 5) { m.setPreset(4, (speed / 10) * 10 + $0) }
                    } else {
                        MenuRow(label: L("Vitesse"), value: speed, options: numbered(Tables.speedRates, start: 100)) { m.setPreset(4, $0) }
                    }
                }
                VStack(spacing: 8) {
                    SliderRow(label: L("Profondeur"), value: p.b(5) - 99, range: -99...99, defaultValue: 0, origin: 0,
                              display: { $0 > 0 ? "+\($0)" : "\($0)" }) { m.setPreset(5, $0 + 99) }
                    SliderRow(label: L("Effet / direct"), value: p.b(2), range: 0...99, defaultValue: 99) { m.setPreset(2, $0) }
                }
                VStack(spacing: 8) {
                    SliderRow(label: p.modEffect == 9 ? L("Tonalité") : L("Fréquence"), value: p.b(6), range: 0...99, defaultValue: 50) { m.setPreset(6, $0) }
                    SliderRow(label: L("Résonance"), value: p.b(7), range: 0...99, defaultValue: 0) { m.setPreset(7, $0) }
                }
            }
        }
        .padding(14)
        .background(Theme.cell)
    }
}

/// Outils : effacer, copier une mesure, décaler, inverser, hasard.
struct SequencerTools: View {
    @EnvironmentObject var m: AppModel
    let p: ALPreset

    private var levels: [Int] { (0..<32).map { p.b(32 + $0) & 0x7F } }
    private var envs: [Bool] { (0..<32).map { (p.b(32 + $0) >> 7) & 1 == 1 } }

    @State private var askName = false
    @State private var name = ""

    var body: some View {
        HStack(spacing: 8) {
            tool(L("Effacer"), "trash") { m.setSequence(levels: Array(repeating: 0, count: 32)) }
            tool(L("Sans enveloppes"), "circle") { m.setSequence(envelopes: Array(repeating: false, count: 32)) }
            tool(L("Toutes enveloppes"), "circle.fill") { m.setSequence(envelopes: Array(repeating: true, count: 32)) }
            tool(L("Mesure 1 → 2"), "doc.on.doc") {
                m.setSequence(levels: Array(levels[0..<16]) + Array(levels[0..<16]),
                              envelopes: Array(envs[0..<16]) + Array(envs[0..<16]))
            }
            tool(L("Décaler"), "arrow.left") {
                m.setSequence(levels: Array(levels[1...]) + [levels[0]], envelopes: Array(envs[1...]) + [envs[0]])
            }
            tool(L("Décaler"), "arrow.right") {
                m.setSequence(levels: [levels[31]] + Array(levels[..<31]), envelopes: [envs[31]] + Array(envs[..<31]))
            }
            tool(L("Inverser"), "arrow.up.arrow.down") { m.setSequence(levels: levels.map { 99 - $0 }) }
            tool(L("Hasard"), "dice") { m.setSequence(levels: AppModel.randomSequence()) }
            Divider().frame(height: 20).overlay(Theme.stroke)
            tool(L("Enregistrer la séquence…"), "square.and.arrow.down") { name = ""; askName = true }
            Button {
                let list = m.sequences
                guard !list.isEmpty else { m.showToast(L("Aucune séquence dans la bibliothèque : « Enregistrer la séquence… » en crée une.")); return }
                MenuPopper.pop(tags: Array(list.indices), labels: list.map { $0.item.name }, value: -1) { i in
                    if i >= 0, i < list.count { m.applySequence(list[i]) }
                }
            } label: { Label(L("Charger une séquence"), systemImage: "square.and.arrow.up") }
                .buttonStyle(DarkButtonStyle())
            Spacer()
            if let d = m.drumbeat {
                Chip(text: Lf("Timebase %@ (drumbeat %03d)", Tables.name(Tables.timebases, d.timebase), m.activeDrumbeat),
                     color: Color.white.opacity(0.10), textColor: Theme.dim)
                    .help(L("La séquence suit le timebase du drumbeat en cours : croches, triolets ou doubles croches, avec ou sans swing."))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .sheet(isPresented: $askName) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Enregistrer la séquence")).font(.headline)
                Text(L("La séquence User de ce preset (32 niveaux et enveloppes) est copiée seule dans la bibliothèque. Vous pourrez la recharger dans n'importe quel preset."))
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                TextField(L("Nom"), text: $name)
                HStack {
                    Spacer()
                    Button(L("Annuler")) { askName = false }.keyboardShortcut(.cancelAction)
                    Button(L("Enregistrer")) { m.saveSequence(name: name); askName = false }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(20).frame(width: 420)
        }
    }

    private func tool(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon) }
            .buttonStyle(DarkButtonStyle())
    }
}

/// Grande grille : 2 mesures de 16 pas, dans une fenêtre noire façon afficheur.
struct BigSequence: View {
    @EnvironmentObject var m: AppModel
    let p: ALPreset
    let timebase: Int
    @State private var hover: Int?

    private func enabled(_ i: Int) -> Bool {
        switch timebase {
        case 0: return i % 2 == 0
        case 1: return i % 4 != 3
        default: return true
        }
    }


    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 18                       // espace entre les deux mesures
            let colW = (geo.size.width - gap) / 32
            let x = { (i: Int) -> CGFloat in CGFloat(i) * colW + (i >= 16 ? gap : 0) }
            let barTop: CGFloat = 44
            let barH = max(60, geo.size.height - barTop - 26)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color.black)
                // Titres des mesures
                Text(L("MESURE 1")).font(.system(size: 11, weight: .bold)).foregroundColor(Theme.dim).offset(x: 6, y: 4)
                Text(L("MESURE 2")).font(.system(size: 11, weight: .bold)).foregroundColor(Theme.dim).offset(x: x(16) + 6, y: 4)
                // Voyants d'enveloppe
                ForEach(0..<32, id: \.self) { i in
                    let env = (p.b(32 + i) >> 7) & 1 == 1
                    Button { m.setSequenceStep(i, envelope: !env) } label: {
                        LED(on: env, size: 12)
                            .frame(width: colW, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: x(i), y: 20)
                    .help(L("Enveloppe de ce pas"))
                }
                // Lignes de repère (25, 50, 75 %)
                ForEach([0.25, 0.5, 0.75], id: \.self) { f in
                    Rectangle().fill(Color.white.opacity(0.07))
                        .frame(width: geo.size.width - 12, height: 1)
                        .offset(x: 6, y: barTop + barH * (1 - CGFloat(f)))
                }
                // Barres
                ForEach(0..<32, id: \.self) { i in
                    let level = p.b(32 + i) & 0x7F
                    let h = barH * CGFloat(level) / 99
                    ZStack(alignment: .bottom) {
                        Rectangle().fill(Color.white.opacity(i % 4 == 0 ? 0.06 : 0.03))
                        Rectangle()
                            .fill(enabled(i) ? Theme.band : Color.white.opacity(0.18))
                            .frame(height: max(2, h))
                        Text("\(level)")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundColor(hover == i ? Theme.led : Theme.dim)
                            .offset(y: -max(2, h) - 2)
                            .opacity(level > 0 || hover == i ? 1 : 0)
                    }
                    .frame(width: max(4, colW - 4), height: barH)
                    .offset(x: x(i) + 2, y: barTop)
                }
                // Barre de progression (horloge MIDI envoyée par la pédale)
                PlayheadBar(timebase: timebase, x: x, width: colW, top: barTop - 4, height: barH + 8)
                // Temps sous la grille
                ForEach(0..<32, id: \.self) { i in
                    Text("\(i % 16 + 1)")
                        .font(.system(size: 11, weight: i % 4 == 0 ? .bold : .regular))
                        .foregroundColor(i % 4 == 0 ? .white : Theme.dim)
                        .frame(width: colW)
                        .offset(x: x(i), y: barTop + barH + 6)
                }
                // Zone de dessin : glisser pour régler les niveaux
                Color.clear
                    .frame(width: geo.size.width, height: barH)
                    .contentShape(Rectangle())
                    .offset(y: barTop)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                        let gx = g.location.x
                        let i = gx < x(16) ? Int(gx / colW) : 16 + Int((gx - x(16)) / colW)
                        guard i >= 0, i < 32 else { return }
                        hover = i
                        let level = Int(((1 - g.location.y / barH) * 99).rounded())
                        m.setSequenceStep(i, level: max(0, min(99, level)))
                    }.onEnded { _ in hover = nil })
            }
        }
        .frame(minHeight: 260)
    }
}
