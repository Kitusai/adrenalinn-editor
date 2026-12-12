import SwiftUI
import AppKit
import AdrenaLinnCore

@main
struct AdrenaLinnApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    init() {
        // Nécessaire quand l'exécutable est lancé par `swift run` : fenêtre au premier plan, menu visible.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup(L("Éditeur AdrenaLinn III")) {
            LanguageRoot { ContentView() }
                .environmentObject(model)
                .frame(minWidth: 1360, minHeight: 765)
                .preferredColorScheme(.dark)
        }
        Settings {
            VStack(alignment: .leading, spacing: 12) {
                LanguagePicker()
                TooltipToggle()
            }
                .padding(20)
                .frame(width: 360)
        }
    }
}


/// Redessine toute la fenêtre quand la langue de l'interface change.
struct LanguageRoot<Content: View>: View {
    @AppStorage(AppLanguage.key) private var language = "auto"
    @ViewBuilder let content: () -> Content
    var body: some View { content().id(language) }
}

/// Choix de la langue : automatique (langue du Mac), anglais ou français.
struct LanguagePicker: View {
    @AppStorage(AppLanguage.key) private var language = "auto"
    var body: some View {
        Picker(L("Langue de l'interface"), selection: $language) {
            Text(L("Automatique (langue du Mac)")).tag("auto")
            Text("English").tag("en")
            Text("Français").tag("fr")
        }
    }
}

/// Fermer la dernière fenêtre quitte l'application (pas de menu restant seul à l'écran).
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
