import SwiftUI
import AdrenaLinnCore

// MARK: - En-tête commun des écrans Preset et Drumbeat

struct EditorHeader: View {
    @EnvironmentObject var m: AppModel
    @ObservedObject var library: LibraryStore
    let kind: LibraryKind

    private var number: Int { kind == .preset ? m.activePreset : m.activeDrumbeat }
    private var entry: LibraryStore.Entry? { kind == .preset ? m.loadedPresetEntry : m.loadedDrumbeatEntry }
    private var dirty: Bool { kind == .preset ? m.presetDirty : m.drumbeatDirty }

    var body: some View {
        HStack(spacing: 10) {
            Text(kind == .preset ? "PRESET" : "DRUMBEAT").font(.system(size: 18, weight: .black)).foregroundColor(Theme.ink)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    LEDNumber(value: number)
                    Text(entry?.item.name ?? (kind == .preset ? m.presetName(number) : m.drumbeatName(number)))
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                    if dirty { Chip(text: L("modifié"), color: Color.black.opacity(0.8), textColor: Theme.led) }
                }
                Group {
                    if let e = entry {
                        Text(Lf("%@ · chargé dans le tampon du %03d, rien n'est écrit dans la pédale",
                                m.isBackup(e) ? L("Sauvegarde") : L("Bibliothèque"), AppModel.workSlot))
                            + Text(e.item.details.isEmpty ? "" : " · " + e.item.details)
                    } else {
                        Text(kind == .preset ? m.presetCategory(number) : m.drumbeatCategory(number))
                    }
                }
                .font(.system(size: 12)).foregroundColor(Theme.inkDim).lineLimit(1)
            }
            Spacer()
            Button { m.reread() } label: { Label(L("Relire"), systemImage: "arrow.clockwise") }
                .buttonStyle(SoftButtonStyle())
                .disabled(m.busy)
            SaveButtons(kind: kind)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Theme.band)
    }
}

/// Enregistrer (bibliothèque, ⌘S), Enregistrer sous… (⇧⌘S), Écrire… (mémoire de la pédale).
struct SaveButtons: View {
    @EnvironmentObject var m: AppModel
    let kind: LibraryKind
    @State private var showSaveAs = false
    @State private var showWrite = false

    private var number: Int { kind == .preset ? m.activePreset : m.activeDrumbeat }
    private var hasData: Bool { kind == .preset ? m.preset != nil : m.drumbeat != nil }

    var body: some View {
        HStack(spacing: 8) {
            Button { if !m.saveToLibrary(kind) { showSaveAs = true } } label: {
                Label(L("Enregistrer"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!hasData)
            .help(L("Enregistre dans la bibliothèque du Mac (⌘S)"))
            Button { showSaveAs = true } label: { Text(L("Enregistrer sous…")) }
                .buttonStyle(SoftButtonStyle())
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!hasData)
            Button { showWrite = true } label: { Label(L("Écrire…"), systemImage: "memorychip") }
                .buttonStyle(SoftButtonStyle())
                .disabled(m.busy || !hasData)
                .help(L("Écrit le réglage dans une mémoire de la pédale (199 par défaut)"))
        }
        .sheet(isPresented: $showSaveAs) {
            SaveAsSheet(kind: kind).environmentObject(m)
        }
        .sheet(isPresented: $showWrite) {
            SaveSheet(kind: kind == .preset ? .preset : .drumbeat, current: number) { n in
                if kind == .preset { m.savePreset(to: n) } else { m.saveDrumbeat(to: n) }
            }
            .environmentObject(m)
        }
    }
}

// MARK: - Enregistrer sous… (bibliothèque)

struct SaveAsSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation
    let kind: LibraryKind
    @State private var name = ""
    @State private var details = ""
    @State private var tags = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(kind == .preset ? L("Enregistrer le preset dans la bibliothèque") : L("Enregistrer le drumbeat dans la bibliothèque"))
                .font(.headline)
            Text(L("Le réglage tel qu'il sonne sur la pédale est copié dans un fichier sur le Mac. Rien n'est écrit dans les mémoires de l'AdrenaLinn."))
                .font(.system(size: 12)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            TextField(L("Nom"), text: $name).textFieldStyle(.roundedBorder)
            Text(L("Description")).font(.system(size: 11)).foregroundColor(Theme.dim)
            TextEditor(text: $details).frame(height: 80)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.15)))
            TextField(L("Étiquettes (séparées par des virgules)"), text: $tags).textFieldStyle(.roundedBorder)
            Text(Lf("Dossier : %@", m.library.folder.path)).font(.system(size: 10)).foregroundColor(Theme.dim)
                .lineLimit(1).truncationMode(.head)
            HStack {
                Spacer()
                Button(L("Annuler")) { presentation.wrappedValue.dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Enregistrer")) {
                    m.saveAsToLibrary(kind, name: name, details: details, tags: splitTags(tags))
                    presentation.wrappedValue.dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 480)
        .onAppear {
            name = m.suggestedName(kind)
            let e = kind == .preset ? m.loadedPresetEntry : m.loadedDrumbeatEntry
            details = e?.item.details ?? ""
            tags = e?.item.tags.joined(separator: ", ") ?? ""
        }
    }
}

// MARK: - Informations d'un fichier

struct EntryInfoSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation
    let entry: LibraryStore.Entry
    @State private var name = ""
    @State private var details = ""
    @State private var tags = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Informations")).font(.headline)
            TextField(L("Nom"), text: $name).textFieldStyle(.roundedBorder)
            Text(L("Description")).font(.system(size: 11)).foregroundColor(Theme.dim)
            TextEditor(text: $details).frame(height: 80)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.15)))
            TextField(L("Étiquettes (séparées par des virgules)"), text: $tags).textFieldStyle(.roundedBorder)
            Text(entry.item.displaySummary).font(.system(size: 11)).foregroundColor(Theme.dim)
            Text(Lf("Origine : %@ · fichier : %@", entry.item.origin, entry.url.lastPathComponent))
                .font(.system(size: 10)).foregroundColor(Theme.dim).lineLimit(1).truncationMode(.middle)
            HStack {
                Spacer()
                Button(L("Annuler")) { presentation.wrappedValue.dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Enregistrer")) {
                    m.updateInfo(entry, name: name, details: details, tags: splitTags(tags))
                    presentation.wrappedValue.dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 480)
        .onAppear {
            name = entry.item.name
            details = entry.item.details
            tags = entry.item.tags.joined(separator: ", ")
        }
    }
}

// MARK: - Liste de la bibliothèque ou des sauvegardes (colonne de gauche)

struct LibraryListView: View {
    @EnvironmentObject var m: AppModel
    @ObservedObject var library: LibraryStore
    let kind: LibraryKind
    /// Sauvegardes de la pédale : groupées par date, jamais modifiées, copiables dans la bibliothèque.
    var isBackup = false
    @State private var search = ""
    @State private var info: LibraryStore.Entry?
    @State private var toTrash: LibraryStore.Entry?
    @State private var groupToTrash: String?
    @State private var confirmBackup = false

    private var loadedID: UUID? {
        kind == .preset ? m.loadedPresetEntry?.id : m.loadedDrumbeatEntry?.id
    }

    private var filtered: [LibraryStore.Entry] {
        var all = library.entries(kind)
        if isBackup {
            // Sauvegarde la plus récente d'abord, puis par numéro d'emplacement.
            all.sort { a, b in
                let ga = library.group(of: a), gb = library.group(of: b)
                return ga != gb ? ga > gb : a.item.name.localizedStandardCompare(b.item.name) == .orderedAscending
            }
        }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { e in
            e.item.name.lowercased().contains(q) || e.item.details.lowercased().contains(q)
                || e.item.displaySummary.lowercased().contains(q) || e.item.tags.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        let list = filtered
        VStack(spacing: 0) {
            SearchField(placeholder: isBackup ? L("Chercher dans les sauvegardes")
                        : (kind == .preset ? L("Chercher dans les presets") : L("Chercher dans les drumbeats")),
                        text: $search)
            if let p = library.problem {
                Text(p).font(.system(size: 10)).foregroundColor(Theme.danger).padding(.horizontal, 12)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { k, e in
                        if isBackup, k == 0 || library.group(of: list[k - 1]) != library.group(of: e) {
                            groupHeader(library.group(of: e))
                        }
                        row(e)
                    }
                    if list.isEmpty {
                        Text(emptyText)
                            .font(.system(size: 12)).foregroundColor(Theme.dim).multilineTextAlignment(.center).padding(20)
                    }
                }
                .padding(.bottom, 10)
            }
            Divider().overlay(Theme.stroke)
            VStack(alignment: .leading, spacing: 6) {
                if isBackup {
                    Button { confirmBackup = true } label: {
                        Label(L("Sauvegarder la pédale"), systemImage: "externaldrive.badge.plus")
                    }
                    .buttonStyle(DarkButtonStyle())
                    .disabled(m.busy || !m.deviceFound)
                }
                HStack(spacing: 4) {
                    Text(library.folder.path).lineLimit(1).truncationMode(.head)
                    Spacer()
                    Button(L("Changer…")) { library.chooseFolder() }.buttonStyle(.plain).foregroundColor(Theme.accent)
                }
                .font(.system(size: 10)).foregroundColor(Theme.dim)
            }
            .padding(10)
        }
        .sheet(item: $info) { e in EntryInfoSheet(entry: e).environmentObject(m) }
        .alert(L("Mettre à la corbeille ?"), isPresented: Binding(get: { toTrash != nil }, set: { if !$0 { toTrash = nil } })) {
            Button(L("Annuler"), role: .cancel) { toTrash = nil }
            Button(L("Mettre à la corbeille"), role: .destructive) {
                if let e = toTrash { library.trash(e) }
                toTrash = nil
            }
        } message: {
            Text(toTrash.map { Lf("Le fichier « %@ » sera déplacé dans la corbeille du Mac.", $0.url.lastPathComponent) } ?? "")
        }
        .alert(L("Mettre toute la sauvegarde à la corbeille ?"),
               isPresented: Binding(get: { groupToTrash != nil }, set: { if !$0 { groupToTrash = nil } })) {
            Button(L("Annuler"), role: .cancel) { groupToTrash = nil }
            Button(L("Mettre à la corbeille"), role: .destructive) {
                if let g = groupToTrash { library.trashGroup(g) }
                groupToTrash = nil
            }
        } message: {
            Text(groupToTrash.map { Lf("Le dossier « %@ » (presets, drumbeats et fichier .syx) sera déplacé dans la corbeille du Mac.", $0) } ?? "")
        }
        .alert(L("Sauvegarder toute la pédale ?"), isPresented: $confirmBackup) {
            Button(L("Annuler"), role: .cancel) {}
            Button(L("Sauvegarder")) { m.backupPedal() }
        } message: {
            Text(L("Les 200 presets et les 200 drumbeats sont lus (la pédale n'est pas modifiée) et rangés dans un nouveau dossier daté des sauvegardes, avec un fichier .syx de l'ensemble. Comptez une demi-minute ; vous pouvez annuler en cours de route."))
        }
    }

    private var emptyText: String {
        if !library.entries(kind).isEmpty { return L("Aucun résultat") }
        return isBackup
            ? L("Aucune sauvegarde.\n« Sauvegarder la pédale » copie ici ses 200 presets et 200 drumbeats, sans rien changer dans la pédale.")
            : L("La bibliothèque est vide.\n« Enregistrer sous… » y copie le réglage en cours, et une sauvegarde peut y être copiée élément par élément.")
    }

    private func groupHeader(_ g: String) -> some View {
        HStack {
            Text((g.isEmpty ? L("Sans dossier") : g).uppercased())
                .font(.system(size: 10, weight: .bold)).foregroundColor(Theme.band)
            Spacer()
            if !g.isEmpty {
                Button { groupToTrash = g } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).foregroundColor(Theme.dim)
                    .help(L("Mettre toute cette sauvegarde à la corbeille"))
            }
        }
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 4)
    }

    private func row(_ e: LibraryStore.Entry) -> some View {
        let isLoaded = e.id == loadedID
        return Button { if !isLoaded { m.requestLoad(e) } } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(e.item.name)
                    .font(.system(size: 12, weight: isLoaded ? .semibold : .regular))
                    .foregroundColor(isLoaded ? Theme.led : .white.opacity(0.9))
                    .lineLimit(1)
                Text(e.item.displaySummary + (e.item.tags.isEmpty || isBackup ? "" : " · " + e.item.tags.joined(separator: ", ")))
                    .font(.system(size: 10)).foregroundColor(Theme.dim).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(isLoaded ? Color.white.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .disabled(m.busy || !m.deviceFound)
        .contextMenu {
            Button(L("Charger dans le 199")) { m.requestLoad(e) }
            if isBackup {
                Button(L("Copier dans la bibliothèque")) { m.copyToLibrary(e) }
            } else {
                Button(L("Informations…")) { info = e }
                Button(L("Dupliquer")) { try? library.duplicate(e) }
            }
            Button(L("Afficher dans le Finder")) { library.reveal(e) }
            if !isBackup {
                Divider()
                Button(L("Mettre à la corbeille")) { toTrash = e }
            }
        }
    }
}

/// Champ de recherche de la colonne de gauche.
struct SearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundColor(Theme.dim)
            TextField(placeholder, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundColor(Theme.dim)
            }
        }
        .padding(8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 10).padding(.bottom, 8)
    }
}
