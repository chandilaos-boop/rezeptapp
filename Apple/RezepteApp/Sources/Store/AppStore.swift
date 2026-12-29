import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers
import RezepteCore

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

enum ActiveSheet: Identifiable {
    case editor(Recipe?)
    case importRecipe
    case nutrition(initialQuery: String)
    case syncSettings
    case todoist(Recipe)

    var id: String {
        switch self {
        case .editor(let r): return "editor-\(r?.id ?? "new")"
        case .importRecipe: return "import"
        case .nutrition(let q): return "nutrition-\(q)"
        case .syncSettings: return "sync"
        case .todoist(let r): return "todoist-\(r.id)"
        }
    }
}

enum SyncBackendKind: Equatable {
    case localOnly
    case obsidianFolder(URL)
    case localServer(LocalServerConfig)
    case github(GitHubSyncConfig)
}

enum IPhoneTab: String, CaseIterable, Identifiable {
    case ingredients
    case directions
    case nutrition
    case info

    var id: String { rawValue }
}

/// Zentraler Zustandscontainer der nativen Multiplatform-App (macOS, iPhone, iPad).
@Observable
@MainActor
final class AppStore {
    let persistence = LocalPersistence()
    let wakeLock = WakeLockService()
    let timerService = TimerService()

    private let folderRepository = ObsidianFolderRepository()
    private let localServerClient = LocalServerClient()
    private let todoistClient = TodoistClient()
    private let githubClient: GitHubSyncClient

    var recipes: [Recipe] = []
    var selectedRecipeID: String?
    var searchQuery: String = ""
    var selectedCategory: String = "Alle"

    var servingsMap: [String: Double] = [:]
    var checkedIngredients: Set<String> = []
    var activeStepMap: [String: Int] = [:]
    var doneSteps: Set<String> = []

    var cookMode: Bool = false
    var iphoneStepFocus: Bool = true
    var iphoneSelectedTab: IPhoneTab = .ingredients
    var showNutritionBreakdown: Bool = false
    var showMarkdownPreview: Bool = false

    var customNutritionEntries: [NutritionEntry] = []

    // Sync state
    var activeBackend: SyncBackendKind = .localOnly
    var vaultName: String? = nil
    var isSyncing: Bool = false
    var syncError: String? = nil

    // Todoist state
    var todoistProjects: [TodoistProject] = []
    var isTodoistLoading: Bool = false
    var todoistError: String? = nil

    // Sheets & file pickers
    var activeSheet: ActiveSheet? = nil
    var isImportingMarkdownFiles: Bool = false
    var isPickingObsidianFolder: Bool = false
    var markdownExportDocument: MarkdownExportDocument? = nil
    var markdownExportFilename: String = "rezept.md"
    var isExportingMarkdown: Bool = false

    // Toast
    var toastMessage: String? = nil
    private var toastTask: Task<Void, Never>?

    init() {
        githubClient = GitHubSyncClient(imageCacheDirectory: persistence.gitHubImageCacheDirectory)
        recipes = persistence.loadRecipes()
        customNutritionEntries = persistence.loadCustomNutrition()
        selectedRecipeID = recipes.first?.id
        restoreSavedSyncBackend()
    }

    // MARK: - Derived State

    var selectedRecipe: Recipe? {
        if let id = selectedRecipeID, let found = recipes.first(where: { $0.id == id }) {
            return found
        }
        return recipes.first
    }

    var allCategories: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for recipe in recipes {
            for cat in recipe.categories {
                counts[cat, default: 0] += 1
            }
        }
        return counts
            .map { (name: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            }
    }

    var filteredRecipes: [Recipe] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return recipes.filter { recipe in
            if selectedCategory == "Favoriten" && !recipe.favorite {
                return false
            }
            if selectedCategory != "Alle" && selectedCategory != "Favoriten" && !recipe.categories.contains(selectedCategory) {
                return false
            }
            guard !q.isEmpty else { return true }
            if recipe.title.lowercased().contains(q) { return true }
            if recipe.categories.contains(where: { $0.lowercased().contains(q) }) { return true }
            if recipe.ingredients.contains(where: { $0.lowercased().contains(q) }) { return true }
            return false
        }
    }

    func currentServings(for recipe: Recipe) -> Double {
        servingsMap[recipe.id] ?? (recipe.servings > 0 ? recipe.servings : 4)
    }

    func scalingFactor(for recipe: Recipe) -> Double {
        let base = recipe.servings > 0 ? recipe.servings : 4
        return currentServings(for: recipe) / base
    }

    func nutritionSummary(for recipe: Recipe, servings: Double? = nil) -> RecipeNutritionSummary {
        NutritionCalculator.calculate(
            recipe: recipe,
            targetServings: servings ?? currentServings(for: recipe),
            customEntries: customNutritionEntries
        )
    }

    func activeStep(for recipe: Recipe) -> Int {
        let raw = activeStepMap[recipe.id] ?? 0
        guard !recipe.directions.isEmpty else { return 0 }
        return min(max(0, raw), recipe.directions.count - 1)
    }

    // MARK: - Selection & Cooking Interactions

    func selectRecipe(_ recipe: Recipe) {
        selectedRecipeID = recipe.id
        showNutritionBreakdown = false
        showMarkdownPreview = false
    }

    func setServings(_ value: Double, for recipe: Recipe) {
        servingsMap[recipe.id] = max(0.5, value)
    }

    func stepServings(by delta: Double, for recipe: Recipe) {
        let curr = currentServings(for: recipe)
        let next = max(1, (curr + delta).rounded())
        servingsMap[recipe.id] = next
    }

    func ingredientKey(recipeID: String, index: Int) -> String {
        "\(recipeID)::\(index)"
    }

    func isIngredientChecked(recipeID: String, index: Int) -> Bool {
        checkedIngredients.contains(ingredientKey(recipeID: recipeID, index: index))
    }

    func toggleIngredient(recipeID: String, index: Int) {
        let key = ingredientKey(recipeID: recipeID, index: index)
        if checkedIngredients.contains(key) {
            checkedIngredients.remove(key)
        } else {
            checkedIngredients.insert(key)
        }
    }

    func clearCheckedIngredients(for recipeID: String) {
        checkedIngredients = checkedIngredients.filter { !$0.hasPrefix("\(recipeID)::") }
    }

    func stepDoneKey(recipeID: String, index: Int) -> String {
        "\(recipeID)::step::\(index)"
    }

    func isStepDone(recipeID: String, index: Int) -> Bool {
        doneSteps.contains(stepDoneKey(recipeID: recipeID, index: index))
    }

    func toggleStepDone(recipeID: String, index: Int) {
        let key = stepDoneKey(recipeID: recipeID, index: index)
        if doneSteps.contains(key) {
            doneSteps.remove(key)
        } else {
            doneSteps.insert(key)
        }
    }

    func setActiveStep(_ index: Int, for recipe: Recipe) {
        guard !recipe.directions.isEmpty else { return }
        activeStepMap[recipe.id] = min(max(0, index), recipe.directions.count - 1)
    }

    func toggleCookMode() {
        cookMode.toggle()
        if cookMode {
            wakeLock.acquire()
        } else {
            wakeLock.release()
        }
    }

    func toggleWakeLock() {
        let active = wakeLock.toggle()
        showToast(active ? "Bildschirm bleibt beim Kochen aktiv" : "Ruhezustand wieder erlaubt")
    }

    func startTimer(label: String, seconds: Int) {
        timerService.start(label: label, seconds: seconds)
        showToast("Timer gestartet: \(label)")
    }

    // MARK: - Recipe CRUD

    func toggleFavorite(_ recipe: Recipe) {
        guard let idx = recipes.firstIndex(where: { $0.id == recipe.id }) else { return }
        recipes[idx].favorite.toggle()
        let updated = recipes[idx]
        persistence.saveRecipes(recipes)
        Task { await syncSingleRecipeToBackend(updated) }
    }

    func setRating(_ rating: Int, for recipe: Recipe) {
        guard let idx = recipes.firstIndex(where: { $0.id == recipe.id }) else { return }
        recipes[idx].rating = min(5, max(0, rating))
        let updated = recipes[idx]
        persistence.saveRecipes(recipes)
        Task { await syncSingleRecipeToBackend(updated) }
    }

    func saveRecipe(_ recipe: Recipe, isNew: Bool) {
        if isNew {
            recipes.insert(recipe, at: 0)
        } else if let idx = recipes.firstIndex(where: { $0.id == recipe.id }) {
            recipes[idx] = recipe
        } else {
            recipes.insert(recipe, at: 0)
        }
        selectedRecipeID = recipe.id
        persistence.saveRecipes(recipes)
        showToast("Rezept gespeichert")
        Task { await syncSingleRecipeToBackend(recipe) }
    }

    func deleteRecipe(_ recipe: Recipe) {
        recipes.removeAll { $0.id == recipe.id }
        persistence.saveRecipes(recipes)
        if selectedRecipeID == recipe.id {
            selectedRecipeID = recipes.first?.id
        }
        showToast("Rezept gelöscht")
        Task { await deleteRecipeFromBackend(recipe) }
    }

    // MARK: - Markdown Clipboard & Export / Import

    func copyMarkdown(for recipe: Recipe) {
        let md = ObsidianMarkdown.serializeRecipe(recipe)
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #elseif os(iOS)
        UIPasteboard.general.string = md
        #endif
        showToast("Obsidian Markdown kopiert")
    }

    func prepareMarkdownExport(for recipe: Recipe) {
        let md = ObsidianMarkdown.serializeRecipe(recipe)
        let name = recipe.fileName.lowercased().hasSuffix(".md")
            ? recipe.fileName
            : "\(ObsidianMarkdown.slugify(recipe.title)).md"
        markdownExportDocument = MarkdownExportDocument(text: md)
        markdownExportFilename = name
        isExportingMarkdown = true
    }

    func importMarkdownFileURLs(_ urls: [URL]) {
        var imported: [Recipe] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let name = url.lastPathComponent
            guard name.lowercased().hasSuffix(".md"),
                  let text = try? String(contentsOf: url, encoding: .utf8),
                  !ObsidianMarkdown.isNonRecipeNote(fileName: name, content: text) else {
                continue
            }
            let baseId = name.replacingOccurrences(of: #"\.md$"#, with: "", options: [.regularExpression, .caseInsensitive])
            let parsed = ObsidianMarkdown.parseRecipe(
                text,
                meta: .init(fileName: name, relPath: name, id: ObsidianMarkdown.slugify(baseId))
            )
            imported.append(parsed)
        }
        guard !imported.isEmpty else {
            showToast("Keine gültigen Rezept-Dateien (.md) gefunden")
            return
        }
        for recipe in imported {
            if let idx = recipes.firstIndex(where: { $0.id == recipe.id }) {
                recipes[idx] = recipe
            } else {
                recipes.insert(recipe, at: 0)
            }
        }
        selectedRecipeID = imported.first?.id
        persistence.saveRecipes(recipes)
        showToast("\(imported.count) Rezept(e) importiert")
        Task {
            for r in imported { await syncSingleRecipeToBackend(r) }
        }
    }

    func importFromURL(_ urlString: String) async throws {
        let imported = try await RecipeImporter.importRecipeFromURL(urlString)
        recipes.insert(imported, at: 0)
        selectedRecipeID = imported.id
        persistence.saveRecipes(recipes)
        showToast("„\(imported.title)“ importiert")
        await syncSingleRecipeToBackend(imported)
    }

    func importFromText(_ rawText: String) throws {
        let imported = try RecipeImporter.importRecipeFromText(rawText)
        recipes.insert(imported, at: 0)
        selectedRecipeID = imported.id
        persistence.saveRecipes(recipes)
        showToast("„\(imported.title)“ importiert")
        Task { await syncSingleRecipeToBackend(imported) }
    }

    // MARK: - Custom Nutrition DB

    func saveCustomNutritionEntry(_ entry: NutritionEntry) {
        var normalized = entry
        normalized.custom = true
        if normalized.aliases.isEmpty {
            normalized.aliases = [normalized.name.lowercased()]
        }
        if let idx = customNutritionEntries.firstIndex(where: {
            $0.id == normalized.id || $0.name.lowercased() == normalized.name.lowercased()
        }) {
            customNutritionEntries[idx] = normalized
        } else {
            customNutritionEntries.insert(normalized, at: 0)
        }
        persistence.saveCustomNutrition(customNutritionEntries)
        showToast("„\(normalized.name)“ gespeichert")
    }

    func deleteCustomNutritionEntry(id: String) {
        customNutritionEntries.removeAll { $0.id == id }
        persistence.saveCustomNutrition(customNutritionEntries)
        showToast("Zutat entfernt")
    }

    // MARK: - Sync Backends (Obsidian Folder, Local Server, GitHub)

    private func restoreSavedSyncBackend() {
        if let folderURL = persistence.resolveObsidianFolderURL() {
            activeBackend = .obsidianFolder(folderURL)
            vaultName = "\(folderURL.lastPathComponent) (Ordner)"
            Task { await refreshFromActiveBackend(silent: true) }
            return
        }
        if let serverCfg = persistence.loadLocalServerConfig() {
            activeBackend = .localServer(serverCfg)
            vaultName = "Lokaler Server"
            Task { await refreshFromActiveBackend(silent: true) }
            return
        }
        if let ghCfg = persistence.loadGitHubConfig() {
            activeBackend = .github(ghCfg)
            vaultName = "\(ghCfg.repo) (GitHub)"
            Task { await refreshFromActiveBackend(silent: true) }
            return
        }
        #if os(macOS)
        if !persistence.hasUserDisconnectedSync,
           let defaultFolder = persistence.defaultMacOSObsidianFolderURL() {
            activeBackend = .obsidianFolder(defaultFolder)
            vaultName = "\(defaultFolder.lastPathComponent) (Obsidian)"
            Task { await refreshFromActiveBackend(silent: true) }
        }
        #endif
    }

    func connectObsidianFolder(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        persistence.saveObsidianFolderURL(url)
        persistence.clearLocalServerConfig()
        persistence.clearGitHubConfig()

        activeBackend = .obsidianFolder(url)
        vaultName = "\(url.lastPathComponent) (Ordner)"

        do {
            let loaded = try folderRepository.loadRecipes(from: url)
            if !loaded.isEmpty {
                recipes = loaded
                if selectedRecipeID == nil || !recipes.contains(where: { $0.id == selectedRecipeID }) {
                    selectedRecipeID = recipes.first?.id
                }
                persistence.saveRecipes(recipes)
            }
            showToast("Obsidian-Ordner „\(url.lastPathComponent)“ verbunden (\(loaded.count) Rezepte)")
        } catch {
            syncError = error.localizedDescription
            showToast("Ordner konnte nicht gelesen werden")
        }
    }

    func connectLocalServer(_ config: LocalServerConfig) async throws {
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        let (name, loaded) = try await localServerClient.fetchRecipes(config: config)
        persistence.saveLocalServerConfig(config)
        persistence.clearObsidianFolderBookmark()
        persistence.clearGitHubConfig()

        activeBackend = .localServer(config)
        vaultName = name
        if !loaded.isEmpty {
            recipes = loaded
            if selectedRecipeID == nil || !recipes.contains(where: { $0.id == selectedRecipeID }) {
                selectedRecipeID = recipes.first?.id
            }
            persistence.saveRecipes(recipes)
        }
        showToast("Server verbunden (\(loaded.count) Rezepte)")
    }

    func connectGitHub(_ config: GitHubSyncConfig) async throws {
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        let loaded = try await githubClient.fetchRecipes(cfg: config)
        persistence.saveGitHubConfig(config)
        persistence.clearObsidianFolderBookmark()
        persistence.clearLocalServerConfig()

        activeBackend = .github(config)
        vaultName = "\(config.repo) (GitHub)"
        if !loaded.isEmpty {
            recipes = loaded
            if selectedRecipeID == nil || !recipes.contains(where: { $0.id == selectedRecipeID }) {
                selectedRecipeID = recipes.first?.id
            }
            persistence.saveRecipes(recipes)
        }
        showToast("GitHub verbunden (\(loaded.count) Rezepte)")
    }

    func disconnectSyncBackend() {
        persistence.clearObsidianFolderBookmark()
        persistence.clearLocalServerConfig()
        persistence.clearGitHubConfig()
        persistence.setUserDisconnectedSync(true)
        activeBackend = .localOnly
        vaultName = nil
        syncError = nil
        showToast("Sync getrennt (lokaler Speicher aktiv)")
    }

    func refreshFromActiveBackend(silent: Bool = false) async {
        guard activeBackend != .localOnly else { return }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        do {
            switch activeBackend {
            case .localOnly:
                break
            case .obsidianFolder(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let loaded = try folderRepository.loadRecipes(from: url)
                if !loaded.isEmpty {
                    recipes = loaded
                    if selectedRecipeID == nil || !recipes.contains(where: { $0.id == selectedRecipeID }) {
                        selectedRecipeID = recipes.first?.id
                    }
                    persistence.saveRecipes(recipes)
                }
                if !silent { showToast("\(loaded.count) Rezepte aus Ordner geladen") }
            case .localServer(let cfg):
                let (name, loaded) = try await localServerClient.fetchRecipes(config: cfg)
                vaultName = name
                if !loaded.isEmpty {
                    recipes = loaded
                    if selectedRecipeID == nil || !recipes.contains(where: { $0.id == selectedRecipeID }) {
                        selectedRecipeID = recipes.first?.id
                    }
                    persistence.saveRecipes(recipes)
                }
                if !silent { showToast("\(loaded.count) Rezepte vom Server geladen") }
            case .github(let cfg):
                let loaded = try await githubClient.fetchRecipes(cfg: cfg)
                vaultName = "\(cfg.repo) (GitHub)"
                if !loaded.isEmpty {
                    recipes = loaded
                    if selectedRecipeID == nil || !recipes.contains(where: { $0.id == selectedRecipeID }) {
                        selectedRecipeID = recipes.first?.id
                    }
                    persistence.saveRecipes(recipes)
                }
                if !silent { showToast("\(loaded.count) Rezepte von GitHub synchronisiert") }
            }
        } catch {
            syncError = error.localizedDescription
            if !silent {
                showToast(error.localizedDescription)
            }
        }
    }

    func pushAllRecipesToBackend() async {
        guard activeBackend != .localOnly else { return }
        isSyncing = true
        defer { isSyncing = false }
        var okCount = 0
        for recipe in recipes {
            if await syncSingleRecipeToBackend(recipe) {
                okCount += 1
            }
        }
        showToast("\(okCount) Rezepte im Vault gespeichert")
    }

    @discardableResult
    private func syncSingleRecipeToBackend(_ recipe: Recipe) async -> Bool {
        switch activeBackend {
        case .localOnly:
            return false
        case .obsidianFolder(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                try folderRepository.saveRecipe(recipe, to: url)
                return true
            } catch {
                return false
            }
        case .localServer(let cfg):
            return (try? await localServerClient.saveRecipe(config: cfg, recipe: recipe)) ?? false
        case .github(let cfg):
            do {
                let updated = try await githubClient.saveRecipe(cfg: cfg, recipe: recipe)
                if let idx = recipes.firstIndex(where: { $0.id == updated.id }) {
                    recipes[idx] = updated
                    persistence.saveRecipes(recipes)
                }
                return true
            } catch {
                return false
            }
        }
    }

    private func deleteRecipeFromBackend(_ recipe: Recipe) async {
        switch activeBackend {
        case .localOnly:
            break
        case .obsidianFolder(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            try? folderRepository.deleteRecipe(recipe, from: url)
        case .localServer(let cfg):
            _ = try? await localServerClient.deleteRecipe(config: cfg, recipe: recipe)
        case .github(let cfg):
            _ = try? await githubClient.deleteRecipe(cfg: cfg, recipe: recipe)
        }
    }

    // MARK: - Todoist

    func loadTodoistProjects(token: String) async {
        isTodoistLoading = true
        todoistError = nil
        defer { isTodoistLoading = false }
        do {
            let projects = try await todoistClient.fetchProjects(token: token)
            todoistProjects = projects
            let prev = persistence.loadTodoistConfig()
            persistence.saveTodoistConfig(TodoistConfig(
                token: token,
                projectId: prev?.projectId ?? "",
                projectName: prev?.projectName ?? ""
            ))
            showToast("\(projects.count) Todoist-Projekte geladen")
        } catch {
            todoistError = error.localizedDescription
        }
    }

    func sendToTodoist(config: TodoistConfig, items: [String], recipeTitle: String) async -> Bool {
        isTodoistLoading = true
        todoistError = nil
        defer { isTodoistLoading = false }
        persistence.saveTodoistConfig(config)
        do {
            let result = try await todoistClient.sendIngredients(config: config, items: items, recipeTitle: recipeTitle)
            let suffix = config.projectName.isEmpty ? "" : " (\(config.projectName))"
            if result.failed > 0 {
                showToast("\(result.created) Zutaten an Todoist\(suffix) gesendet, \(result.failed) fehlgeschlagen")
            } else {
                showToast("\(result.created) Zutaten an Todoist\(suffix) gesendet")
            }
            return true
        } catch {
            todoistError = error.localizedDescription
            return false
        }
    }

    func disconnectTodoist() {
        persistence.clearTodoistConfig()
        todoistProjects = []
        todoistError = nil
        showToast("Todoist-Token entfernt")
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}

// MARK: - FileDocument for .md export

struct MarkdownExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String

    init(text: String = "") {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let str = String(data: data, encoding: .utf8) {
            self.text = str
        } else {
            self.text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
