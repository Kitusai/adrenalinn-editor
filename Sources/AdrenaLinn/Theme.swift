import SwiftUI
import AppKit
import AdrenaLinnCore

// Textes : L() et Lf() viennent d'AdrenaLinnCore (Localization.swift).

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Couleurs de l'AdrenaLinn III (d'après la photo du dessus de la pédale) :
/// bleu ciel du boîtier, bande noire, matrice gris clair à textes noirs, voyants et afficheur verts, CLIP rouge.
enum Theme {
    // Fonds sombres (bande noire de la pédale)
    static let bg = Color(hex: 0x111315)
    static let panel = Color(hex: 0x181A1D)
    static let stroke = Color.white.opacity(0.07)
    static let dim = Color.white.opacity(0.75)
    // Bleu ciel du boîtier
    static let band = Color(hex: 0x4AB4E6)
    static let bandDeep = Color(hex: 0x1F80BA)
    // Matrice gris clair
    static let cell = Color(hex: 0xC4C8CD)
    static let cellHi = Color(hex: 0xD2D5D9)
    static let ink = Color(hex: 0x141618)
    static let inkDim = Color(hex: 0x3D434A)
    static let rule = Color.black.opacity(0.18)
    // Voyants
    static let led = Color(hex: 0xB4F03A)
    static let ledOff = Color(hex: 0x2B3324)
    static let danger = Color(hex: 0xE2443A)
    static let warn = Color(hex: 0xD9711C)
    // Anciens noms, gardés pour les écrans sombres
    static let accent = band
    static let blue = band
    static let ok = led
    static let cyan = led
}

/// Case de la matrice : gris clair, coins peu arrondis.
struct CardStyle: ViewModifier {
    var highlighted = false
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(highlighted ? Theme.cellHi : Theme.cell)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.black.opacity(0.35), lineWidth: 1))
            // Menus et champs natifs en clair sur le gris : texte noir, lisible.
            .environment(\.colorScheme, .light)
    }
}

extension View {
    func card(highlighted: Bool = false) -> some View { modifier(CardStyle(highlighted: highlighted)) }
}

/// Voyant vert de la pédale (éteint : vert très sombre).
struct LED: View {
    let on: Bool
    var color: Color = Theme.led
    var size: CGFloat = 9
    var body: some View {
        Circle()
            .fill(on ? color : Theme.ledOff)
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 1))
            .shadow(color: on ? color.opacity(0.8) : .clear, radius: on ? 4 : 0)
    }
}

/// Numéro sur l'afficheur vert à 3 chiffres.
struct LEDNumber: View {
    let value: Int
    var size: CGFloat = 22
    var body: some View {
        Text(String(format: "%03d", value))
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundColor(Theme.led)
            .shadow(color: Theme.led.opacity(0.6), radius: 3)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 5))
    }
}

struct Chip: View {
    let text: String
    var color: Color = Color.white.opacity(0.14)
    var textColor: Color = Theme.dim
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(textColor)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color, in: Capsule())
    }
}

/// Puce sélectionnable (filtres, choix de mode). `light` : posée sur une case grise.
struct FilterChip: View {
    let label: String
    let on: Bool
    var color: Color = Theme.band
    var light = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(on ? Theme.ink : (light ? Theme.inkDim : Theme.dim))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(on ? color : (light ? Color.black.opacity(0.10) : Color.white.opacity(0.08)), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Bouton principal : noir comme les boutons de la pédale, texte vert.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(Theme.led)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Theme.ink.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }
}

/// Bouton discret posé sur le bleu ou sur le gris.
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Color.black.opacity(configuration.isPressed ? 0.24 : 0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Bouton discret posé sur le noir.
struct DarkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.white.opacity(configuration.isPressed ? 0.18 : 0.09), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// Mémorise position et dimensions de la fenêtre.
struct WindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.setFrameUsingName("AdrenaLinnMain")
            w.setFrameAutosaveName("AdrenaLinnMain")
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Curseur horizontal (clic/glisser, double-clic = valeur par défaut) — repris du HPD-15

/// Détecte un double-clic à partir d'un geste de glissement.
struct DoubleClickTracker {
    var last: Date?
    mutating func register(moved: CGFloat) -> Bool {
        guard moved < 3 else { last = nil; return false }
        let now = Date()
        defer { last = now }
        if let l = last, now.timeIntervalSince(l) < 0.4 { last = nil; return true }
        return false
    }
}

/// Relie les curseurs au modèle sans les y abonner (un curseur abonné au modèle se redessinerait à chaque changement).
@MainActor
enum LiveEdit {
    static var begin: () -> Void = {}
    static var end: () -> Void = {}
}

struct HSlider: View {
    let value: Int
    let range: ClosedRange<Int>
    var defaultValue: Int
    var step: Int = 1
    var tint: Color = Theme.bandDeep
    /// Valeur de départ du remplissage (0 pour un réglage signé, sinon le minimum).
    var origin: Int? = nil
    var disabled = false
    /// Valeur en cours de glissement (nil au repos), pour l'affichage du chiffre à côté.
    var onLive: ((Int?) -> Void)? = nil
    let onChange: (Int) -> Void

    /// Pendant le glissement, seul ce curseur se redessine : les valeurs partent vers la pédale,
    /// mais le reste de la fenêtre n'est mis à jour qu'au lâcher (voir LiveEdit).
    @State private var drag: Int?
    @State private var clicks = DoubleClickTracker()

    var body: some View {
        let shown = min(range.upperBound, max(range.lowerBound, drag ?? value))
        GeometryReader { geo in
            let w = max(1, geo.size.width - 14)
            let span = Double(max(1, range.upperBound - range.lowerBound))
            let frac = { (v: Int) in CGFloat(Double(v - range.lowerBound) / span) }
            let x = 7 + w * frac(shown)
            let x0 = 7 + w * frac(origin ?? range.lowerBound)
            Canvas { ctx, size in
                let midY = size.height / 2
                ctx.fill(Path(roundedRect: CGRect(x: 7, y: midY - 2, width: w, height: 4), cornerRadius: 2),
                         with: .color(Color.black.opacity(0.22)))
                ctx.fill(Path(CGRect(x: min(x, x0), y: midY - 2, width: abs(x - x0), height: 4)),
                         with: .color(tint.opacity(disabled ? 0.3 : 1)))
                // Bouton noir de la pédale, avec son repère blanc
                ctx.fill(Path(ellipseIn: CGRect(x: x - 7, y: midY - 7, width: 14, height: 14)),
                         with: .color(disabled ? Color(white: 0.55) : Theme.ink))
                ctx.fill(Path(CGRect(x: x - 1, y: midY - 5, width: 2, height: 6)),
                         with: .color(Color.white.opacity(0.85)))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard !disabled else { return }
                    let f = Double(min(max(0, g.location.x - 7), w) / w)
                    var v = Double(range.lowerBound) + f * span
                    v = (v / Double(step)).rounded() * Double(step)
                    let iv = min(range.upperBound, max(range.lowerBound, Int(v)))
                    guard iv != drag else { return }
                    if drag == nil { LiveEdit.begin() }
                    drag = iv
                    onLive?(iv)
                    onChange(iv)
                }
                .onEnded { g in
                    guard !disabled else { return }
                    if clicks.register(moved: hypot(g.translation.width, g.translation.height)) {
                        onChange(defaultValue)
                    }
                    if drag != nil { LiveEdit.end() }
                    drag = nil
                    onLive?(nil)
                })
        }
        .frame(height: 18)
    }
}
