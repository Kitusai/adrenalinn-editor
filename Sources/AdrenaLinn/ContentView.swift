import SwiftUI
import CoreMIDI
import AdrenaLinnCore

struct ContentView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        VStack(spacing: 0) {
            MainBand()
            HStack(spacing: 0) {
                LeftColumn(library: m.library, kind: .preset)
                    .frame(width: 250)
                Divider().overlay(Theme.stroke)
                MatrixView()
            }
            FooterBand()
        }
        .background(Theme.bg)
        .background(WindowAccessor())
        .overlay(alignment: .top) {
            if !m.progress.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.6)
                    Text(m.progress).font(.system(size: 12, weight: .medium).monospacedDigit())
                    if m.cancellable {
                        Button(L("Annuler")) { m.cancelLongTask() }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(.regularMaterial, in: Capsule())
                .padding(.top, 10)
            }
        }
        .overlay(alignment: .top) { ToastView() }
        .alert(L("Erreur"), isPresented: Binding(get: { m.errorMessage != nil }, set: { if !$0 { m.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(m.errorMessage ?? "")
        }
        .alert(L("Information"), isPresented: Binding(get: { m.notice != nil }, set: { if !$0 { m.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(m.notice ?? "")
        }
        .alert(L("Modifications non enregistrées"),
               isPresented: Binding(get: { m.pendingSelection != nil }, set: { if !$0 { m.pendingSelection = nil } })) {
            Button(L("Continuer sans enregistrer"), role: .destructive) {
                if let s = m.pendingSelection { m.select(s.screen, s.number) }
            }
            Button(L("Annuler"), role: .cancel) { m.pendingSelection = nil }
        } message: {
            Text(L("Le réglage en cours a été modifié. En changeant d'emplacement, la pédale abandonne ces modifications."))
        }
        .alert(L("Modifications non enregistrées"),
               isPresented: Binding(get: { m.pendingLibraryLoad != nil }, set: { if !$0 { m.pendingLibraryLoad = nil } })) {
            Button(L("Charger sans enregistrer"), role: .destructive) {
                if let e = m.pendingLibraryLoad { m.load(e) }
            }
            Button(L("Annuler"), role: .cancel) { m.pendingLibraryLoad = nil }
        } message: {
            Text(L("Le réglage en cours a été modifié et n'est enregistré ni dans la bibliothèque ni dans la pédale. Le chargement le remplace."))
        }
    }
}

// MARK: - Bandeau bleu du haut : MAIN (preset, drumbeat, tempo, volume) et connexion

struct MainBand: View {
    @EnvironmentObject var m: AppModel
    @State private var showConnection = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("AdrenaLinn III").font(.system(size: 19, weight: .black)).foregroundColor(Theme.ink)
                Text(L("Éditeur")).font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.inkDim)
            }
            .frame(width: 140, alignment: .leading)
            Text("MAIN").font(.system(size: 18, weight: .black)).foregroundColor(Theme.ink)
            HStack(spacing: 4) {
                MatrixCell(title: "PRESET", detail: L("program change")) {
                    HStack(spacing: 6) {
                        LEDNumber(value: m.activePreset, size: 16)
                        Text(m.loadedPresetEntry?.item.name ?? m.presetName(m.activePreset))
                            .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.ink).lineLimit(1)
                        if m.presetDirty { Chip(text: L("modifié"), color: Color.black.opacity(0.8), textColor: Theme.led) }
                        Spacer(minLength: 0)
                    }
                } detailContent: {
                    CellMenu(value: m.systemValue(12) ?? 0,
                             options: numbered([L("Presets 0-99"), L("Presets 100-199"), L("Drumbeats 0-99"),
                                                L("Drumbeats 100-199"), L("Ignorés")]), small: true) { m.setSystem(12, $0) }
                }
                .frame(minWidth: 280)
                MatrixCell(title: "DRUMBEAT", detail: L("preset sets drmbt")) {
                    HStack(spacing: 6) {
                        LEDNumber(value: m.activeDrumbeat, size: 16)
                        Text(m.loadedDrumbeatEntry?.item.name ?? m.drumbeatName(m.activeDrumbeat))
                            .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.ink).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                } detailContent: {
                    CellMenu(value: m.systemValue(5) ?? 1, options: [(0, L("Non")), (1, L("Oui"))], small: true) { m.setSystem(5, $0) }
                }
                .frame(minWidth: 230)
                MatrixCell(title: "TEMPO", detail: L("source"), badge: m.clockIn ? L("HORLOGE MIDI") : nil,
                           badgeHelp: AppModel.clockHelp) {
                    if let t = m.mainTempo {
                        CellSlider(value: t, range: 30...250, defaultValue: 120) { m.setMainTempo($0) }
                    }
                } detailContent: {
                    CellMenu(value: m.systemValue(8) ?? 1, options: numbered([L("Système"), L("Drumbeat"), L("Preset")]), small: true) {
                        m.setSystem(8, $0)
                    }
                }
                MatrixCell(title: "VOLUME", detail: L("mix / sorties")) {
                    CellSlider(value: m.systemValue(3) ?? 60, range: 0...99, defaultValue: 60) { m.setSystem(3, $0) }
                } detailContent: {
                    CellSlider(value: m.systemValue(7) ?? 50, range: 0...101, defaultValue: 50, small: true,
                               display: { v in v == 101 ? "SEP" : (v == 50 ? "EQU" : (v < 50 ? "i\(50 - v)" : "d\(v - 50)")) }) {
                        m.setSystem(7, $0)
                    }
                }
            }
            .frame(height: 78)
            VStack(alignment: .trailing, spacing: 5) {
                Button { showConnection.toggle() } label: {
                    HStack(spacing: 6) {
                        LED(on: true, color: statusColor)
                        Text(statusText).font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(Theme.ink)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showConnection, arrowEdge: .bottom) { ConnectionView().environmentObject(m) }
                Text(m.firmware.map { Lf("Logiciel %@", $0) } ?? "").font(.system(size: 10)).foregroundColor(Theme.inkDim)
                Toggle(isOn: $m.autoRefresh) { Text(L("Suivre la pédale")).font(.system(size: 11)) }
                    .toggleStyle(.switch).controlSize(.mini)
                    .environment(\.colorScheme, .light)
                    .help(L("Relit la pédale toutes les 1,5 s pour suivre les réglages faits sur ses boutons."))
            }
            .frame(width: 150)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Theme.band)
    }

    private var statusColor: Color {
        if !m.connected { return Theme.danger }
        return m.deviceFound ? Theme.led : Theme.warn
    }

    private var statusText: String {
        if !m.connected { return L("Non connecté") }
        return m.deviceFound ? L("Connectée") : L("Non trouvée")
    }
}

// MARK: - Bandeau bleu du bas : START, fenêtres, enregistrement, EFFECT

struct FooterBand: View {
    @EnvironmentObject var m: AppModel
    @State private var showSystem = false

    var body: some View {
        HStack(spacing: 10) {
            StartButton().frame(width: 120, height: 40)
            Button { SequencerWindow.shared.show(model: m) } label: { Label(L("Séquenceur"), systemImage: "chart.bar.fill") }
                .buttonStyle(SoftButtonStyle())
            Button { DrumbeatWindow.shared.show(model: m) } label: { Label(L("Drumbeat"), systemImage: "square.grid.3x3.fill") }
                .buttonStyle(SoftButtonStyle())
            Button { showSystem = true } label: { Label(L("Système"), systemImage: "gearshape") }
                .buttonStyle(SoftButtonStyle())
            Spacer()
            Button { m.reread() } label: { Label(L("Relire"), systemImage: "arrow.clockwise") }
                .buttonStyle(SoftButtonStyle())
                .disabled(m.busy)
            SaveButtons(kind: .preset)
            EffectButton().frame(width: 120, height: 40)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Theme.band)
        .sheet(isPresented: $showSystem) { SystemView().environmentObject(m) }
    }
}

// MARK: - Colonne de liste : pédale ou bibliothèque

struct LeftColumn: View {
    @EnvironmentObject var m: AppModel
    @ObservedObject var library: LibraryStore
    let kind: LibraryKind
    @State private var source: ListSource = .pedal

    private func sourceTab(_ label: String, _ value: ListSource) -> some View {
        let on = source == value
        return Button { source = value } label: {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.75)
                .foregroundColor(on ? Theme.ink : Theme.dim)
                .frame(maxWidth: .infinity).padding(.vertical, 4)
                .background(on ? Theme.band : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Trois onglets de même largeur, toujours sur une ligne.
            HStack(spacing: 3) {
                sourceTab(L("Pédale"), .pedal)
                sourceTab(L("Bibliothèque"), .library)
                sourceTab(L("Sauvegardes"), .backups)
            }
            .padding(3)
            .background(Color.white.opacity(0.06), in: Capsule())
            .padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 8)
            switch source {
            case .pedal:
                SlotListView(screen: kind == .preset ? .preset : .drumbeat)
            case .library:
                LibraryListView(library: library, kind: kind)
            case .backups:
                LibraryListView(library: m.backups, kind: kind, isBackup: true)
            }
        }
        .background(Theme.panel)
    }
}

// MARK: - Liste des emplacements

struct SlotListView: View {
    @EnvironmentObject var m: AppModel
    let screen: Screen
    @State private var search = ""

    private var active: Int { screen == .preset ? m.activePreset : m.activeDrumbeat }

    private func name(_ n: Int) -> String { screen == .preset ? m.presetName(n) : m.drumbeatName(n) }
    private func category(_ n: Int) -> String { screen == .preset ? m.presetCategory(n) : m.drumbeatCategory(n) }

    private var numbers: [Int] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return Array(0..<200) }
        if let n = Int(q) { return (0..<200).filter { String($0).hasPrefix(String(n)) || name($0).lowercased().contains(q) } }
        return (0..<200).filter { name($0).lowercased().contains(q) || category($0).lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            SearchField(placeholder: screen == .preset ? L("Chercher un preset") : L("Chercher un drumbeat"), text: $search)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(numbers, id: \.self) { n in
                            let first = n == numbers.first || category(n) != category(n - 1)
                            if first && search.isEmpty {
                                Text(category(n).uppercased())
                                    .font(.system(size: 10, weight: .bold)).foregroundColor(Theme.dim)
                                    .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 4)
                            }
                            row(n).id(n)
                        }
                    }
                    .padding(.bottom, 10)
                }
                .onAppear { proxy.scrollTo(active, anchor: .center) }
                .onChange(of: active) { a in withAnimation { proxy.scrollTo(a, anchor: .center) } }
            }
        }
    }

    private func row(_ n: Int) -> some View {
        let isActive = n == active
        return Button { if !isActive { m.requestSelect(screen, n) } } label: {
            HStack(spacing: 8) {
                Text(String(format: "%03d", n))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(isActive ? Theme.led : Theme.dim)
                Text(name(n).isEmpty ? "—" : name(n))
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                    .foregroundColor(isActive ? .white : .white.opacity(0.85))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(isActive ? Color.white.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .disabled(m.busy || !m.deviceFound)
    }
}

// MARK: - Enregistrement

struct SaveSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation
    let kind: Screen
    let current: Int
    let onSave: (Int) -> Void
    @State private var target: Int = -1

    private func name(_ n: Int) -> String { kind == .preset ? m.presetName(n) : m.drumbeatName(n) }

    var body: some View {
        let t = target < 0 ? AppModel.workSlot : target
        VStack(alignment: .leading, spacing: 14) {
            Text(kind == .preset ? L("Écrire le preset dans la mémoire de la pédale") : L("Écrire le drumbeat dans la mémoire de la pédale"))
                .font(.headline)
            Text(L("Pour garder un réglage, la bibliothèque du Mac (« Enregistrer ») suffit. N'écrivez dans la pédale que ce que vous voulez rappeler sans l'ordinateur."))
                .font(.system(size: 12)).foregroundColor(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
            Picker(L("Emplacement"), selection: Binding(get: { t }, set: { target = $0 })) {
                ForEach(0..<200, id: \.self) { n in
                    Text(String(format: "%03d  ", n) + name(n) + (n == current ? L("  (actuel)") : "")).tag(n)
                }
            }
            Text(Lf("Le contenu de l'emplacement %03d « %@ » sera remplacé dans la mémoire de l'AdrenaLinn. Une sauvegarde de la pédale (onglet Sauvegardes) permet de le retrouver.", t, name(t)))
                .font(.system(size: 12)).foregroundColor(t < 190 ? Theme.warn : Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
            if t < 190 {
                Text(L("Attention : c'est un emplacement d'usine."))
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.warn)
            }
            HStack {
                Spacer()
                Button(L("Annuler")) { presentation.wrappedValue.dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(Lf("Écrire dans %03d", t)) {
                    presentation.wrappedValue.dismiss()
                    onSave(t)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

// MARK: - Connexion et journal

/// Valeur « aucun port » typée pour les sélecteurs.
let MIDIEndpointRefZero: MIDIEndpointRef = 0

struct ConnectionView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Connexion MIDI")).font(.headline)
            Picker(L("Entrée"), selection: $m.selectedSource) {
                Text("—").tag(MIDIEndpointRefZero)
                ForEach(m.sources) { Text($0.name).tag($0.ref) }
            }
            Picker(L("Sortie"), selection: $m.selectedDestination) {
                Text("—").tag(MIDIEndpointRefZero)
                ForEach(m.destinations) { Text($0.name).tag($0.ref) }
            }
            Text(L("Reliez le MIDI OUT de la pédale au MIDI IN de l'interface, et le MIDI OUT de l'interface au MIDI IN de la pédale."))
                .font(.system(size: 11)).foregroundColor(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            LanguagePicker()
            TooltipToggle()
            HStack {
                Button(L("Actualiser")) { m.refreshPorts() }
                Button(L("Connecter et lire")) { m.connect(); m.readAll() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(16)
        .frame(width: 380)
    }
}
