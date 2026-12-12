import SwiftUI
import AppKit
import AdrenaLinnCore

/// Carte de section : titre, interrupteur facultatif, contenu.
struct PanelSection<Content: View>: View {
    let title: String
    var isOn: Bool? = nil
    var onToggle: ((Bool) -> Void)? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(title.uppercased())
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundColor(Theme.ink)
                Spacer()
                if let on = isOn, let toggle = onToggle {
                    Button { toggle(!on) } label: {
                        HStack(spacing: 6) {
                            LED(on: on)
                            Text(on ? "ON" : "OFF").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(Theme.ink)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.black.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(on ? L("En service : cliquer pour couper") : L("Hors service : cliquer pour mettre en service"))
                }
            }
            content()
                .opacity(isOn == false ? 0.5 : 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Libellé à gauche, curseur, valeur affichée, boutons − / + pour le réglage fin.
struct SliderRow: View {
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    var defaultValue: Int? = nil
    var origin: Int? = nil
    var disabled = false
    var display: (Int) -> String = { "\($0)" }
    let onChange: (Int) -> Void
    @State private var live: Int?

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12)).foregroundColor(Theme.inkDim)
                .frame(width: 96, alignment: .leading)
            HSlider(value: value, range: range, defaultValue: defaultValue ?? range.lowerBound,
                    origin: origin, disabled: disabled, onLive: { live = $0 }, onChange: onChange)
            Text(display(live ?? value))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundColor(Theme.ink)
                .frame(width: 62, alignment: .trailing)
            HStack(spacing: 2) {
                stepButton("minus", -1)
                stepButton("plus", 1)
            }
            .opacity(disabled ? 0.3 : 1)
        }
    }

    private func stepButton(_ icon: String, _ delta: Int) -> some View {
        Button {
            let v = min(range.upperBound, max(range.lowerBound, value + delta))
            if v != value && !disabled { onChange(v) }
        } label: {
            Image(systemName: icon).font(.system(size: 9, weight: .bold))
                .frame(width: 18, height: 16)
                .background(Color.black.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .foregroundColor(Theme.ink)
    }
}

/// Libellé à gauche, menu déroulant.
struct MenuRow: View {
    let label: String
    let value: Int
    let options: [(Int, String)]
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12)).foregroundColor(Theme.inkDim)
                .frame(width: 96, alignment: .leading)
            CellMenu(value: value, options: options, onChange: onChange)
        }
    }
}

/// Liste → options numérotées à partir de `start`.
func numbered(_ list: [String], start: Int = 0) -> [(Int, String)] {
    list.enumerated().map { ($0.offset + start, $0.element) }
}

/// Puces de choix de mode (libre / tempo / attaque-déclin…).
struct ModeRow: View {
    let label: String
    let modes: [String]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12)).foregroundColor(Theme.inkDim)
                .frame(width: 96, alignment: .leading)
            HStack(spacing: 6) {
                ForEach(Array(modes.enumerated()), id: \.offset) { i, m in
                    FilterChip(label: m, on: i == selected, light: true) { onSelect(i) }
                }
            }
            Spacer()
        }
    }
}

// MARK: - Cases de la matrice (fenêtre principale)

/// Case de la matrice, comme sur la pédale : réglage principal, et réglage « Details » en italique dessous.
struct MatrixCell<Main: View, Detail: View>: View {
    let title: String
    var detail: String? = nil
    /// Petite étiquette d'avertissement à droite du titre (ex. « MIDI CLOCK »), avec son info-bulle.
    var badge: String? = nil
    var badgeHelp: String? = nil
    /// Le second contrôle est un curseur : son nom s'affiche juste au-dessus de lui (et non dans le titre),
    /// pour qu'on sache quel curseur règle quoi. Pour un menu, sa valeur suffit et le nom reste dans le titre.
    var captionDetail = false
    @ViewBuilder let main: () -> Main
    @AppStorage(CellHelp.key) private var showTips = true
    @ViewBuilder let detailContent: () -> Detail

    private var hasDetailControl: Bool { Detail.self != EmptyView.self }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.ink).lineLimit(1)
                    .toolTip(showTips ? CellHelp.text(title) : nil)
                if let d = detail, !captionDetail {
                    Text(d.uppercased()).font(.system(size: 10, weight: .semibold).italic()).foregroundColor(Theme.inkDim).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let b = badge {
                    Text(b).font(.system(size: 9, weight: .heavy)).foregroundColor(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Theme.warn, in: Capsule())
                        .toolTip(badgeHelp)
                }
            }
            main()
            if hasDetailControl {
                if captionDetail, let d = detail {
                    Text(d.uppercased()).font(.system(size: 9, weight: .semibold).italic()).foregroundColor(Theme.inkDim)
                        .lineLimit(1).padding(.bottom, -3)
                }
                detailContent()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.cell)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .environment(\.colorScheme, .light)
    }
}

extension MatrixCell where Detail == EmptyView {
    /// Case sans réglage « Details » (le sous-titre `detail`, facultatif, reste affiché).
    init(title: String, detail: String? = nil, badge: String? = nil, badgeHelp: String? = nil,
         @ViewBuilder main: @escaping () -> Main) {
        self.title = title
        self.detail = detail
        self.badge = badge
        self.badgeHelp = badgeHelp
        self.main = main
        self.detailContent = { EmptyView() }
    }
}

/// Curseur compact d'une case : curseur + valeur.
struct CellSlider: View {
    let value: Int
    let range: ClosedRange<Int>
    var defaultValue: Int? = nil
    var origin: Int? = nil
    var small = false
    var display: (Int) -> String = { "\($0)" }
    let onChange: (Int) -> Void
    @State private var live: Int?

    var body: some View {
        HStack(spacing: 6) {
            HSlider(value: value, range: range, defaultValue: defaultValue ?? range.lowerBound, origin: origin,
                    onLive: { live = $0 }, onChange: onChange)
            Text(display(live ?? value))
                .font(.system(size: small ? 11 : 13, weight: .bold).monospacedDigit())
                .foregroundColor(small ? Theme.inkDim : Theme.ink)
                .frame(width: small ? 46 : 54, alignment: .trailing)
                .lineLimit(1)
        }
    }
}

/// Menu compact d'une case.
/// Le menu natif (NSPopUpButton) coûte cher à reconstruire : il ne l'est que si sa valeur ou ses options changent.
struct CellMenu: View {
    let value: Int
    let options: [(Int, String)]
    var small = false
    let onChange: (Int) -> Void

    var body: some View {
        MenuCore(value: value, tags: options.map { $0.0 }, labels: options.map { $0.1 }, small: small, onChange: onChange)
            .equatable()
    }
}

/// Menu natif, redessiné seulement quand sa valeur ou ses options changent.
/// Les actions passées ici doivent relire l'état courant du modèle (aucune valeur figée dans la fermeture).
struct MenuCore: View, Equatable {
    let value: Int
    let tags: [Int]
    let labels: [String]
    let small: Bool
    let onChange: (Int) -> Void

    static func == (a: MenuCore, b: MenuCore) -> Bool {
        a.value == b.value && a.small == b.small && a.tags == b.tags && a.labels == b.labels
    }

    /// Un bouton léger qui ressemble au menu natif ; la liste n'est fabriquée qu'au clic.
    /// (Des dizaines de menus natifs de 50 à 100 lignes rendaient l'ouverture des fenêtres lente.)
    var body: some View {
        let label = tags.firstIndex(of: value).map { labels[$0] } ?? Lf("Valeur %d", value)
        Button { MenuPopper.pop(tags: tags, labels: labels, value: value, onChange: onChange) } label: {
            HStack(spacing: 6) {
                Text(label).lineLimit(1).truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: small ? 8 : 9, weight: .semibold))
            }
            .font(.system(size: small ? 11 : 13))
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 8).padding(.vertical, small ? 3 : 4)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.black.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

/// Ouvre un menu AppKit à l'endroit du clic, l'élément choisi sous la souris (comme un menu local de macOS).
@MainActor
enum MenuPopper {
    final class Target: NSObject {
        var pick: (Int) -> Void = { _ in }
        @objc func chosen(_ sender: NSMenuItem) { pick(sender.tag) }
    }

    static func pop(tags: [Int], labels: [String], value: Int, onChange: @escaping (Int) -> Void) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let target = Target()
        target.pick = onChange
        var selected: NSMenuItem?
        for (i, t) in tags.enumerated() {
            let item = NSMenuItem(title: labels[i], action: #selector(Target.chosen(_:)), keyEquivalent: "")
            item.target = target
            item.tag = t
            if t == value { item.state = .on; selected = item }
            menu.addItem(item)
        }
        // popUp est bloquant jusqu'à la fermeture du menu : la cible reste en vie pendant ce temps.
        menu.popUp(positioning: selected, at: NSEvent.mouseLocation, in: nil)
        withExtendedLifetime(target) {}
    }
}

/// Interrupteur d'une case : voyant vert + ON/OFF.
struct CellToggle: View {
    let on: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        Button { onChange(!on) } label: {
            HStack(spacing: 7) {
                LED(on: on, size: 11)
                Text(on ? "ON" : "OFF").font(.system(size: 13, weight: .heavy))
                Spacer(minLength: 0)
            }
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.black.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { i >= 0 && i < count ? self[i] : nil }
}


/// Message d'information passager (AppModel.toast), en haut de la fenêtre. Un clic le ferme.
struct ToastView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        if let t = m.toast, m.progress.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill").foregroundColor(Theme.band)
                Text(t).font(.system(size: 12, weight: .medium)).foregroundColor(.white)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Color.black.opacity(0.85), in: Capsule())
            .overlay(Capsule().stroke(Theme.band.opacity(0.7), lineWidth: 1))
            .padding(.top, 10)
            .onTapGesture { m.toast = nil }
        }
    }
}
