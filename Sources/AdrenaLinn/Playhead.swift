import SwiftUI
import AdrenaLinnCore

/// Position de lecture du drumbeat, d'après l'horloge MIDI que la pédale envoie (SYNC sur Out ou I-O).
/// Les octets temps réel (F8 horloge, FA départ, FB reprise, FC arrêt) sont comptés hors du fil principal ;
/// l'affichage n'est prévenu que lorsque la colonne change (quelques fois par temps), et seuls les petits
/// calques de progression se redessinent.
final class ClockTracker {
    private let lock = NSLock()
    private var running = false
    private var ticks = -1
    private var lastColumns: (Int, Int)? = nil

    /// (colonne en doubles croches, colonne en triolets) ; nil à l'arrêt. Appelé sur le fil principal.
    var onPosition: (((Int, Int)?) -> Void)?
    /// Départ (true) ou arrêt (false) reçu. Appelé sur le fil principal.
    var onRunning: ((Bool) -> Void)?

    func feed(_ bytes: [UInt8]) {
        for b in bytes where b >= 0xF8 {
            switch b {
            case 0xFA: set(running: true, reset: true)
            case 0xFB: set(running: true, reset: false)
            case 0xFC: set(running: false, reset: false)
            case 0xF8: tick()
            default: break
            }
        }
    }

    private func set(running r: Bool, reset: Bool) {
        lock.lock()
        running = r
        if reset { ticks = -1 }
        lastColumns = nil
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.onRunning?(r)
            if !r { self?.onPosition?(nil) }
        }
    }

    private func tick() {
        lock.lock()
        guard running else { lock.unlock(); return }
        ticks = (ticks + 1) % 192                       // 2 mesures de 4 temps, 24 tops par temps
        let t = ticks
        let cols = (t / 6, (t / 24) * 4 + (t % 24) / 8) // doubles croches ; triolets (3 colonnes sur 4)
        let changed = lastColumns.map { $0 != cols } ?? true
        lastColumns = cols
        lock.unlock()
        if changed {
            DispatchQueue.main.async { [weak self] in self?.onPosition?(cols) }
        }
    }
}

/// Colonne en cours, observée seulement par les calques de progression.
final class Playhead: ObservableObject {
    static let shared = Playhead()
    @Published var columns: (Int, Int)? = nil

    /// Colonne de la grille (0-31) selon le timebase du drumbeat.
    func column(timebase: Int) -> Int? {
        guard let c = columns else { return nil }
        return timebase == 1 ? c.1 : c.0
    }
}

/// Barre gris clair sur la colonne jouée. `x(i)` et `width` viennent de la grille qui l'accueille.
struct PlayheadBar: View {
    @ObservedObject private var ph = Playhead.shared
    let timebase: Int
    let x: (Int) -> CGFloat
    let width: CGFloat
    let top: CGFloat
    let height: CGFloat

    var body: some View {
        if let c = ph.column(timebase: timebase) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.white.opacity(0.22))
                .frame(width: width, height: height)
                .offset(x: x(c), y: top)
                .allowsHitTesting(false)
        }
    }
}

/// Rappel affiché sous les grilles quand la pédale n'envoie pas son horloge.
struct PlayheadHint: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        if !m.clockOut {
            Text(L("Pour voir la progression du rythme, réglez SYNC sur I-O dans System : la pédale envoie alors son horloge (et suit toujours celle du DAW)."))
                .font(.system(size: 11)).foregroundColor(Theme.warn)
        }
    }
}
