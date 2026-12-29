import SwiftUI
import UniformTypeIdentifiers
import RezepteCore

/// Adaptiver Einstiegspunkt:
/// - iPhone (kompakte Breite): dedizierte iPhone-Küchenansicht mit Bottom-Tabs & Schritt-Fokus
/// - iPad & macOS (reguläre Breite): Split-View mit Sidebar, Detail & Vollbild-Kochmodus
struct RootView: View {
    @Environment(AppStore.self) private var store
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    private var useCompactIPhoneLayout: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    var body: some View {
        @Bindable var bindableStore = store

        ZStack(alignment: .bottomTrailing) {
            Group {
                if useCompactIPhoneLayout {
                    IPhoneRootView()
                } else {
                    SplitRootView()
                }
            }
            .background(RezepteTheme.canvas)

            // Floating cooking timers dock
            if !store.timerService.timers.isEmpty {
                TimerDockView(
                    timers: store.timerService.timers,
                    onTogglePause: { store.timerService.togglePause(id: $0) },
                    onReset: { store.timerService.reset(id: $0) },
                    onRemove: { store.timerService.remove(id: $0) }
                )
                .padding(.trailing, 16)
                .padding(.bottom, useCompactIPhoneLayout ? 72 : 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Toast notification banner
            if let message = store.toastMessage {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text(message)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color(hex: 0x1C1917).opacity(0.92))
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                        Spacer()
                    }
                    .padding(.bottom, useCompactIPhoneLayout ? 78 : 22)
                }
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toastMessage)
        .animation(.easeInOut(duration: 0.2), value: store.timerService.timers.count)
        .sheet(item: $bindableStore.activeSheet) { sheet in
            switch sheet {
            case .editor(let recipe):
                RecipeEditorSheet(editingRecipe: recipe)
                    .environment(store)
            case .importRecipe:
                ImportRecipeSheet()
                    .environment(store)
            case .nutrition(let initialQuery):
                NutritionDBSheet(initialQuery: initialQuery)
                    .environment(store)
            case .syncSettings:
                SyncSettingsSheet()
                    .environment(store)
            case .todoist(let recipe):
                TodoistSheet(recipe: recipe)
                    .environment(store)
            }
        }
        .fileImporter(
            isPresented: $bindableStore.isImportingMarkdownFiles,
            allowedContentTypes: [UTType(filenameExtension: "md") ?? .plainText, .plainText],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                store.importMarkdownFileURLs(urls)
            }
        }
        .fileImporter(
            isPresented: $bindableStore.isPickingObsidianFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let folder = urls.first {
                store.connectObsidianFolder(folder)
            }
        }
        .fileExporter(
            isPresented: $bindableStore.isExportingMarkdown,
            document: store.markdownExportDocument,
            contentType: .plainText,
            defaultFilename: store.markdownExportFilename
        ) { result in
            switch result {
            case .success:
                store.showToast("Markdown-Datei exportiert")
            case .failure(let error):
                store.showToast("Export fehlgeschlagen: \(error.localizedDescription)")
            }
        }
    }
}
