import SwiftUI
import AdrenaLinnCore

/// Réglages système (rangée SYSTEM de la pédale et ses « Details ») : envoyés en direct, mémorisés par la pédale.
struct SystemView: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation

    private let footSources: [(Int, String)] = [
        (32, L("Footswitch gauche (START)")), (33, L("Gauche, maintenu")),
        (34, L("Footswitch droit (EFFECT)")), (35, L("Droit, maintenu")),
        (36, "CC 64"), (37, "CC 65"), (38, "CC 66"), (39, "CC 67"), (40, "CC 68"), (41, "CC 69"),
        (42, "CC 80"), (43, "CC 81"), (44, "CC 82"), (45, "CC 83")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SYSTEM").font(.system(size: 18, weight: .black)).foregroundColor(Theme.ink)
                Text(L("Réglages globaux : la pédale les garde, quel que soit le preset."))
                    .font(.system(size: 12)).foregroundColor(Theme.inkDim)
                Spacer()
                Button(L("Fermer")) { presentation.wrappedValue.dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
            .background(Theme.band)

            HStack(spacing: 4) {
                MatrixCell(title: "CHAN", detail: L("canal MIDI reçu")) {
                    menu(10, [(0, L("Tous"))] + (1...16).map { ($0, Lf("Canal %d", $0)) })
                }
                MatrixCell(title: "SYNC", detail: L("horloge MIDI")) {
                    menu(11, [(0, L("Ignorée")), (1, L("Reçue (In)")), (2, L("Envoyée (Out)")), (3, L("Reçue et envoyée (I-O)"))])
                }
                MatrixCell(title: "GATE", detail: L("noise gate")) {
                    menu(6, [(0, L("Arrêt"))] + (1...9).map { ($0, Lf("Seuil %d", $0)) })
                }
                MatrixCell(title: "DIR/AMP", detail: L("sortie")) {
                    menu(9, [(0, L("Direct (console, moniteurs)")), (1, L("Ampli guitare"))])
                }
            }
            .frame(height: 70)
            .padding(.horizontal, 12)

            HStack(spacing: 4) {
                MatrixCell(title: "MIDI DRUMS", detail: L("notes 36-45")) {
                    menu(16, [(0, L("Arrêt")), (1, L("Marche"))])
                }
                MatrixCell(title: L("PÉDALE 1"), detail: L("source")) {
                    PedalSourceMenu(index: 14)
                }
                MatrixCell(title: L("PÉDALE 2"), detail: L("source")) {
                    PedalSourceMenu(index: 15)
                }
                MatrixCell(title: "PROG CHNG", detail: L("program change")) {
                    menu(12, numbered([L("Presets 0-99"), L("Presets 100-199"), L("Drumbeats 0-99"),
                                       L("Drumbeats 100-199"), L("Ignorés")]))
                }
            }
            .frame(height: 70)
            .padding(.horizontal, 12)

            Text(L("FOOTSWITCHES : FONCTION DE CHAQUE COMMUTATEUR (PÉDALE OU CC MIDI)"))
                .font(.system(size: 12, weight: .heavy)).foregroundColor(.white)
                .padding(.horizontal, 12).padding(.top, 6)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                ForEach(footSources, id: \.0) { src in
                    HStack(spacing: 8) {
                        Text(src.1).font(.system(size: 12, weight: .bold)).foregroundColor(Theme.ink)
                            .frame(width: 190, alignment: .leading)
                        CellMenu(value: m.systemValue(src.0) ?? 0, options: numbered(Tables.footSwitchDestinations), small: true) {
                            m.setSystem(src.0, $0)
                        }
                    }
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Theme.cell, in: RoundedRectangle(cornerRadius: 4))
                    .environment(\.colorScheme, .light)
                }
            }
            .padding(.horizontal, 12)
            Text(L("Évitez d'utiliser les mêmes CC pour les footswitches et pour les pédales d'expression."))
                .font(.system(size: 11)).foregroundColor(Theme.dim)
                .padding(.horizontal, 12).padding(.bottom, 12)
        }
        .frame(width: 880)
        .background(Theme.bg)
    }

    private func menu(_ index: Int, _ options: [(Int, String)]) -> some View {
        CellMenu(value: m.systemValue(index) ?? 0, options: options) { m.setSystem(index, $0) }
    }
}
