import Foundation

/// Todoist API v1 Integration für die Einkaufsliste.
/// 1:1 kompatibel mit `src/lib/todoist.js`.
public struct TodoistClient: Sendable {
    public enum TodoistError: LocalizedError, Sendable {
        case missingToken
        case invalidToken
        case apiError(Int)

        public var errorDescription: String? {
            switch self {
            case .missingToken: return "Kein Todoist API-Token hinterlegt."
            case .invalidToken: return "Todoist API-Token ungültig."
            case .apiError(let code): return "Todoist Fehler (\(code))"
            }
        }
    }

    private static let apiBase = "https://api.todoist.com/api/v1"
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport = URLSessionHTTPTransport()) {
        self.transport = transport
    }

    public func fetchProjects(token: String) async throws -> [TodoistProject] {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { throw TodoistError.missingToken }

        var req = URLRequest(url: URL(string: "\(Self.apiBase)/projects")!, timeoutInterval: 20)
        req.httpMethod = "GET"
        req.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")

        let res = try await transport.send(req)
        if res.statusCode == 401 || res.statusCode == 403 {
            throw TodoistError.invalidToken
        }
        guard (200..<300).contains(res.statusCode) else {
            throw TodoistError.apiError(res.statusCode)
        }

        // Supports both `{ results: [...] }` and plain JSON array `[...]`
        struct Wrapped: Decodable { let results: [TodoistProject]? }
        if let direct = try? JSONDecoder().decode([TodoistProject].self, from: res.data) {
            return direct.filter { !$0.id.isEmpty && !$0.name.isEmpty }
        }
        let wrapped = try JSONDecoder().decode(Wrapped.self, from: res.data)
        return (wrapped.results ?? []).filter { !$0.id.isEmpty && !$0.name.isEmpty }
    }

    public func sendIngredients(
        config: TodoistConfig,
        items: [String],
        recipeTitle: String
    ) async throws -> TodoistSendResult {
        let cleanToken = config.token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { throw TodoistError.missingToken }

        let cleanItems = items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if cleanItems.isEmpty { return TodoistSendResult(created: 0, failed: 0) }

        var created = 0
        var failed = 0

        await withTaskGroup(of: Bool.self) { group in
            var index = 0
            let concurrency = min(4, cleanItems.count)

            func addNext() {
                guard index < cleanItems.count else { return }
                let item = cleanItems[index]
                index += 1
                group.addTask {
                    var body: [String: Any] = [
                        "content": item,
                        "description": recipeTitle.isEmpty ? "" : "Rezept: \(recipeTitle)"
                    ]
                    if !config.projectId.isEmpty {
                        body["project_id"] = config.projectId
                    }
                    var req = URLRequest(url: URL(string: "\(Self.apiBase)/tasks")!, timeoutInterval: 20)
                    req.httpMethod = "POST"
                    req.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    req.httpBody = try? JSONSerialization.data(withJSONObject: body)

                    do {
                        let res = try await self.transport.send(req)
                        return (200..<300).contains(res.statusCode)
                    } catch {
                        return false
                    }
                }
            }

            for _ in 0..<concurrency { addNext() }
            for await ok in group {
                if ok { created += 1 } else { failed += 1 }
                addNext()
            }
        }

        return TodoistSendResult(created: created, failed: failed)
    }
}
