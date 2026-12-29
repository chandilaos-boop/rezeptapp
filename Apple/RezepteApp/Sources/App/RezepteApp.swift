import SwiftUI

@main
struct RezepteApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(RezepteTheme.accent)
        }
        #if os(macOS)
        .defaultSize(width: 1220, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Neues Rezept") {
                    store.activeSheet = .editor(nil)
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("Rezept importieren…") {
                    store.activeSheet = .importRecipe
                }
                .keyboardShortcut("i", modifiers: [.command])
            }

            CommandMenu("Kochen") {
                Button(store.cookMode ? "Kochmodus beenden" : "Kochmodus starten") {
                    store.toggleCookMode()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button(store.wakeLock.isActive ? "Ruhezustand zulassen" : "Bildschirm wach halten") {
                    store.toggleWakeLock()
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])

                Divider()

                Button("Vault synchronisieren") {
                    Task { await store.refreshFromActiveBackend() }
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(store.activeBackend == .localOnly)
            }
        }
        #endif
    }
}
