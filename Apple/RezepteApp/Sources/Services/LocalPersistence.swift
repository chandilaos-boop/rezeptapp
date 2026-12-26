import Foundation
import RezepteCore

/// Lokale Persistenz in Application Support + sichere Token-Ablage im Keychain.
struct LocalPersistence {
    private let fm = FileManager.default
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private let decoder = JSONDecoder()

    private enum Keys {
        static let githubOwner = "rezepte.github.owner"
        static let githubRepo = "rezepte.github.repo"
        static let githubBranch = "rezepte.github.branch"
        static let githubBasePath = "rezepte.github.basePath"
        static let githubTokenAccount = "github-pat"

        static let todoistProjectId = "rezepte.todoist.projectId"
        static let todoistProjectName = "rezepte.todoist.projectName"
        static let todoistTokenAccount = "todoist-api-token"

        static let localServerURL = "rezepte.localServer.url"
        static let vaultBookmark = "rezepte.obsidian.folderBookmark"
        static let vaultFolderName = "rezepte.obsidian.folderName"
    }

    var appSupportDirectory: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("RezepteApp", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var gitHubImageCacheDirectory: URL {
        let dir = appSupportDirectory.appendingPathComponent("GitHubImageCache", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var recipesFileURL: URL {
        appSupportDirectory.appendingPathComponent("recipes_v1.json")
    }

    private var customNutritionFileURL: URL {
        appSupportDirectory.appendingPathComponent("custom_nutrition_v1.json")
    }

    // MARK: - Recipes

    func loadRecipes() -> [Recipe] {
        if let data = try? Data(contentsOf: recipesFileURL),
           let decoded = try? decoder.decode([Recipe].self, from: data),
           !decoded.isEmpty {
            return decoded
        }
        let starter = StarterRecipes.loadAll()
        saveRecipes(starter)
        return starter
    }

    func saveRecipes(_ recipes: [Recipe]) {
        guard let data = try? encoder.encode(recipes) else { return }
        try? data.write(to: recipesFileURL, options: .atomic)
    }

    // MARK: - Custom Nutrition DB

    func loadCustomNutrition() -> [NutritionEntry] {
        guard let data = try? Data(contentsOf: customNutritionFileURL),
              let decoded = try? decoder.decode([NutritionEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveCustomNutrition(_ entries: [NutritionEntry]) {
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: customNutritionFileURL, options: .atomic)
    }

    // MARK: - GitHub Config (Token in Keychain)

    func loadGitHubConfig() -> GitHubSyncConfig? {
        let defaults = UserDefaults.standard
        guard let owner = defaults.string(forKey: Keys.githubOwner), !owner.isEmpty,
              let repo = defaults.string(forKey: Keys.githubRepo), !repo.isEmpty,
              let token = KeychainStore.load(account: Keys.githubTokenAccount), !token.isEmpty else {
            return nil
        }
        return GitHubSyncConfig(
            owner: owner,
            repo: repo,
            branch: defaults.string(forKey: Keys.githubBranch) ?? "main",
            basePath: defaults.string(forKey: Keys.githubBasePath) ?? "",
            token: token
        )
    }

    func saveGitHubConfig(_ config: GitHubSyncConfig) {
        let defaults = UserDefaults.standard
        defaults.set(config.owner, forKey: Keys.githubOwner)
        defaults.set(config.repo, forKey: Keys.githubRepo)
        defaults.set(config.branch, forKey: Keys.githubBranch)
        defaults.set(config.basePath, forKey: Keys.githubBasePath)
        KeychainStore.save(secret: config.token, account: Keys.githubTokenAccount)
    }

    func clearGitHubConfig() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Keys.githubOwner)
        defaults.removeObject(forKey: Keys.githubRepo)
        defaults.removeObject(forKey: Keys.githubBranch)
        defaults.removeObject(forKey: Keys.githubBasePath)
        KeychainStore.delete(account: Keys.githubTokenAccount)
    }

    // MARK: - Todoist Config (Token in Keychain)

    func loadTodoistConfig() -> TodoistConfig? {
        guard let token = KeychainStore.load(account: Keys.todoistTokenAccount), !token.isEmpty else {
            return nil
        }
        let defaults = UserDefaults.standard
        return TodoistConfig(
            token: token,
            projectId: defaults.string(forKey: Keys.todoistProjectId) ?? "",
            projectName: defaults.string(forKey: Keys.todoistProjectName) ?? ""
        )
    }

    func saveTodoistConfig(_ config: TodoistConfig) {
        let defaults = UserDefaults.standard
        defaults.set(config.projectId, forKey: Keys.todoistProjectId)
        defaults.set(config.projectName, forKey: Keys.todoistProjectName)
        KeychainStore.save(secret: config.token, account: Keys.todoistTokenAccount)
    }

    func clearTodoistConfig() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Keys.todoistProjectId)
        defaults.removeObject(forKey: Keys.todoistProjectName)
        KeychainStore.delete(account: Keys.todoistTokenAccount)
    }

    // MARK: - Local Server Config

    func loadLocalServerConfig() -> LocalServerConfig? {
        guard let urlStr = UserDefaults.standard.string(forKey: Keys.localServerURL), !urlStr.isEmpty else {
            return nil
        }
        return LocalServerConfig(baseURLString: urlStr)
    }

    func saveLocalServerConfig(_ config: LocalServerConfig) {
        UserDefaults.standard.set(config.baseURLString, forKey: Keys.localServerURL)
    }

    func clearLocalServerConfig() {
        UserDefaults.standard.removeObject(forKey: Keys.localServerURL)
    }

    // MARK: - Obsidian Folder Bookmark

    func saveObsidianFolderURL(_ url: URL) {
        let defaults = UserDefaults.standard
        defaults.set(url.lastPathComponent, forKey: Keys.vaultFolderName)
        #if os(macOS)
        if let bookmark = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(bookmark, forKey: Keys.vaultBookmark)
        }
        #else
        if let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(bookmark, forKey: Keys.vaultBookmark)
        }
        #endif
    }

    func resolveObsidianFolderURL() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: Keys.vaultBookmark) else { return nil }
        var isStale = false
        #if os(macOS)
        let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &isStale)
        #else
        let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
        #endif
        if let url, isStale {
            saveObsidianFolderURL(url)
        }
        return url
    }

    func clearObsidianFolderBookmark() {
        UserDefaults.standard.removeObject(forKey: Keys.vaultBookmark)
        UserDefaults.standard.removeObject(forKey: Keys.vaultFolderName)
    }
}
