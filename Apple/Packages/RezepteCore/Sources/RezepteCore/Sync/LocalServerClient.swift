import Foundation

/// Client für den bestehenden lokalen Node-Server (`server.mjs`).
/// Arbeitet direkt gegen die unveränderten Endpoints:
/// - `GET /api/vault/status`
/// - `GET /api/vault/recipes`
/// - `POST /api/vault/save`
/// - `POST /api/vault/delete`
/// - `GET /api/vault/asset?file=...`
public struct LocalServerClient: Sendable {
    public struct VaultStatus: Decodable, Equatable, Sendable {
        public let connected: Bool
        public let vaultName: String?
        public let dir: String?
    }

    public struct VaultRecipesResponse: Decodable, Sendable {
        public let connected: Bool
        public let vaultName: String?
        public let recipes: [Recipe]
    }

    public enum ServerError: LocalizedError, Sendable {
        case invalidBaseURL
        case notConnected
        case httpError(Int)

        public var errorDescription: String? {
            switch self {
            case .invalidBaseURL: return "Ungültige Server-Adresse (z. B. http://localhost:5173)."
            case .notConnected: return "Auf dem Server ist kein Obsidian-Ordner verbunden."
            case .httpError(let code): return "Server antwortete mit Status \(code)."
            }
        }
    }

    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport = URLSessionHTTPTransport()) {
        self.transport = transport
    }

    public func fetchStatus(config: LocalServerConfig) async throws -> VaultStatus {
        guard let base = config.baseURL else { throw ServerError.invalidBaseURL }
        let url = base.appendingPathComponent("api/vault/status")
        let res = try await transport.send(URLRequest(url: url, timeoutInterval: 8))
        guard (200..<300).contains(res.statusCode) else { throw ServerError.httpError(res.statusCode) }
        return try JSONDecoder().decode(VaultStatus.self, from: res.data)
    }

    public func fetchRecipes(config: LocalServerConfig) async throws -> (vaultName: String, recipes: [Recipe]) {
        guard let base = config.baseURL else { throw ServerError.invalidBaseURL }
        let url = base.appendingPathComponent("api/vault/recipes")
        let res = try await transport.send(URLRequest(url: url, timeoutInterval: 15))
        guard (200..<300).contains(res.statusCode) else { throw ServerError.httpError(res.statusCode) }

        let decoded = try JSONDecoder().decode(VaultRecipesResponse.self, from: res.data)
        guard decoded.connected else { throw ServerError.notConnected }

        // Resolve relative `/api/vault/asset?...` image URLs to absolute server URLs
        let baseStr = config.baseURLString
        let resolvedRecipes: [Recipe] = decoded.recipes.map { recipe in
            var copy = recipe
            if copy.image.hasPrefix("/") {
                copy.image = "\(baseStr)\(copy.image)"
            }
            return copy
        }

        let name = decoded.vaultName ?? "Obsidian"
        return ("\(name) (Server)", resolvedRecipes.sorted {
            $0.title.localizedCompare($1.title) == .orderedAscending
        })
    }

    public func saveRecipe(config: LocalServerConfig, recipe: Recipe) async throws -> Bool {
        guard let base = config.baseURL else { throw ServerError.invalidBaseURL }
        let url = base.appendingPathComponent("api/vault/save")
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(recipe)
        let res = try await transport.send(req)
        return (200..<300).contains(res.statusCode)
    }

    public func deleteRecipe(config: LocalServerConfig, recipe: Recipe) async throws -> Bool {
        guard let base = config.baseURL else { throw ServerError.invalidBaseURL }
        let url = base.appendingPathComponent("api/vault/delete")
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload = ["relPath": recipe.relPath, "fileName": recipe.fileName]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let res = try await transport.send(req)
        return (200..<300).contains(res.statusCode)
    }
}
