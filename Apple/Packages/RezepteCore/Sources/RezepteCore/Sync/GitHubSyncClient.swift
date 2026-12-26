import Foundation

// MARK: - Testable HTTP Transport Abstraction

public struct HTTPResponseData: Sendable {
    public let statusCode: Int
    public let data: Data

    public init(statusCode: Int, data: Data) {
        self.statusCode = statusCode
        self.data = data
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponseData
}

public struct URLSessionHTTPTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponseData {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return HTTPResponseData(statusCode: status, data: data)
    }
}

// MARK: - GitHub Two-Way Sync Client (1:1 parity with `src/lib/githubSync.js`)

public enum GitHubSyncError: LocalizedError, Sendable {
    case unauthorized
    case notFound
    case apiError(Int, String)

    public var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "GitHub Token ungültig oder abgelaufen."
        case .notFound:
            return "GitHub Repo oder Branch nicht gefunden (Token-Zugriff prüfen)."
        case .apiError(let code, let detail):
            return detail.isEmpty ? "GitHub Fehler (\(code))" : "GitHub Fehler (\(code)): \(detail)"
        }
    }
}

public struct GitHubSyncClient: Sendable {
    private let transport: any HTTPTransport
    private let imageCacheDirectory: URL?

    private static let mimeByExt: [String: String] = [
        "webp": "image/webp",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "png": "image/png",
        "gif": "image/gif",
        "avif": "image/avif"
    ]

    public init(transport: any HTTPTransport = URLSessionHTTPTransport(), imageCacheDirectory: URL? = nil) {
        self.transport = transport
        self.imageCacheDirectory = imageCacheDirectory
    }

    public static func encodeUTF8Base64(_ str: String) -> String {
        Data(str.utf8).base64EncodedString()
    }

    public static func decodeUTF8Base64(_ b64: String) -> String {
        let clean = b64.components(separatedBy: .whitespacesAndNewlines).joined()
        guard let data = Data(base64Encoded: clean) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func makeRequest(url: URL, method: String = "GET", token: String, jsonBody: [String: Any]? = nil) throws -> URLRequest {
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = method
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        if let jsonBody {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: jsonBody)
        }
        return req
    }

    private func encodeRepoPath(_ relPath: String) -> String {
        relPath
            .split(separator: "/")
            .map { seg in
                String(seg).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(seg)
            }
            .joined(separator: "/")
    }

    private func joinRepoPath(basePath: String, relPath: String) -> String {
        let cleanRel = relPath.drop(while: { $0 == "/" })
        return basePath.isEmpty ? String(cleanRel) : "\(basePath)/\(cleanRel)"
    }

    private func fetchBlobBase64(cfg: GitHubSyncConfig, sha: String) async throws -> String {
        let owner = cfg.owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.owner
        let repo = cfg.repo.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.repo
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/git/blobs/\(sha)")!
        let req = try makeRequest(url: url, token: cfg.token)
        let res = try await transport.send(req)
        guard (200..<300).contains(res.statusCode) else {
            throw GitHubSyncError.apiError(res.statusCode, "GitHub Blob-Fehler")
        }
        struct BlobPayload: Decodable { let content: String? }
        let decoded = try JSONDecoder().decode(BlobPayload.self, from: res.data)
        return (decoded.content ?? "").components(separatedBy: .whitespacesAndNewlines).joined()
    }

    private func cachedImageDataURL(for sha: String) -> String? {
        guard let dir = imageCacheDirectory else { return nil }
        let file = dir.appendingPathComponent("\(sha).dataurl")
        return try? String(contentsOf: file, encoding: .utf8)
    }

    private func saveCachedImageDataURL(_ dataURL: String, for sha: String) {
        guard let dir = imageCacheDirectory else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(sha).dataurl")
        try? dataURL.write(to: file, atomically: true, encoding: .utf8)
    }

    private struct TreeItem: Decodable, Sendable {
        let path: String?
        let type: String?
        let sha: String?
    }

    private func resolveGitHubImage(
        cfg: GitHubSyncConfig,
        imageRef: String,
        imageByPath: [String: TreeItem],
        imageByName: [String: TreeItem]
    ) async -> String {
        if imageRef.isEmpty ||
            imageRef.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) != nil ||
            imageRef.hasPrefix("data:") {
            return imageRef
        }
        let clean = String(imageRef.drop(while: { $0 == "/" }))
        let baseName = clean.split(separator: "/").last.map { String($0).lowercased() } ?? ""

        let entry = imageByPath[clean.lowercased()]
            ?? imageByPath[joinRepoPath(basePath: cfg.basePath, relPath: clean).lowercased()]
            ?? imageByName[baseName]

        guard let sha = entry?.sha else { return "" }
        if let cached = cachedImageDataURL(for: sha) {
            return cached
        }

        do {
            let b64 = try await fetchBlobBase64(cfg: cfg, sha: sha)
            let ext = baseName.split(separator: ".").last.map { String($0).lowercased() } ?? "webp"
            let mime = Self.mimeByExt[ext] ?? "image/webp"
            let dataURL = "data:\(mime);base64,\(b64)"
            saveCachedImageDataURL(dataURL, for: sha)
            return dataURL
        } catch {
            return ""
        }
    }

    public func fetchRecipes(cfg: GitHubSyncConfig) async throws -> [Recipe] {
        let owner = cfg.owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.owner
        let repo = cfg.repo.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.repo
        let branch = cfg.branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.branch
        let treeURL = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/git/trees/\(branch)?recursive=1")!

        let req = try makeRequest(url: treeURL, token: cfg.token)
        let res = try await transport.send(req)
        if res.statusCode == 401 { throw GitHubSyncError.unauthorized }
        if res.statusCode == 404 { throw GitHubSyncError.notFound }
        guard (200..<300).contains(res.statusCode) else {
            throw GitHubSyncError.apiError(res.statusCode, "")
        }

        struct TreeResponse: Decodable { let tree: [TreeItem]? }
        let entries = try JSONDecoder().decode(TreeResponse.self, from: res.data).tree ?? []

        let prefix = cfg.basePath.isEmpty ? "" : "\(cfg.basePath)/"
        var mdEntries: [(item: TreeItem, relPath: String)] = []
        var imageByPath: [String: TreeItem] = [:]
        var imageByName: [String: TreeItem] = [:]

        for item in entries {
            guard item.type == "blob", let path = item.path else { continue }
            if !prefix.isEmpty && !path.hasPrefix(prefix) { continue }
            let relPath = prefix.isEmpty ? path : String(path.dropFirst(prefix.count))
            let parts = relPath.split(separator: "/")
            if parts.contains(where: { $0.hasPrefix(".") || $0.hasPrefix("_backup") }) { continue }

            if relPath.range(of: #"\.md$"#, options: [.regularExpression, .caseInsensitive]) != nil {
                mdEntries.append((item, relPath))
            } else if relPath.range(of: #"\.(?:webp|jpg|jpeg|png|gif|avif)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
                imageByPath[relPath.lowercased()] = item
                imageByPath[path.lowercased()] = item
                if let base = parts.last.map({ String($0).lowercased() }), imageByName[base] == nil {
                    imageByName[base] = item
                }
            }
        }

        let capturedByPath = imageByPath
        let capturedByName = imageByName
        var recipes: [Recipe] = []

        try await withThrowingTaskGroup(of: Recipe?.self) { group in
            var index = 0
            let concurrency = min(6, mdEntries.count)

            func addNext() {
                guard index < mdEntries.count else { return }
                let entry = mdEntries[index]
                index += 1
                group.addTask {
                    guard let sha = entry.item.sha else { return nil }
                    do {
                        let b64 = try await self.fetchBlobBase64(cfg: cfg, sha: sha)
                        let content = Self.decodeUTF8Base64(b64)
                        let fileName = entry.relPath.split(separator: "/").last.map(String.init) ?? entry.relPath
                        if ObsidianMarkdown.isNonRecipeNote(fileName: fileName, content: content) {
                            return nil
                        }
                        let idBase = entry.relPath.replacingOccurrences(of: #"\.md$"#, with: "", options: [.regularExpression, .caseInsensitive])
                        var parsed = ObsidianMarkdown.parseRecipe(
                            content,
                            meta: .init(fileName: fileName, relPath: entry.relPath, id: ObsidianMarkdown.slugify(idBase))
                        )
                        parsed.githubSha = sha

                        if !parsed.image.isEmpty &&
                            parsed.image.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) == nil &&
                            !parsed.image.hasPrefix("data:") {
                            parsed.rawImage = parsed.image
                            parsed.image = await self.resolveGitHubImage(
                                cfg: cfg,
                                imageRef: parsed.image,
                                imageByPath: capturedByPath,
                                imageByName: capturedByName
                            )
                        }
                        return parsed
                    } catch {
                        return nil
                    }
                }
            }

            for _ in 0..<concurrency { addNext() }
            while let result = try await group.next() {
                if let recipe = result {
                    recipes.append(recipe)
                }
                addNext()
            }
        }

        return recipes.sorted {
            $0.title.localizedCompare($1.title) == .orderedAscending
        }
    }

    private func getFileSHA(cfg: GitHubSyncConfig, repoPath: String) async -> String? {
        let owner = cfg.owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.owner
        let repo = cfg.repo.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.repo
        let branch = cfg.branch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cfg.branch
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(repoPath))?ref=\(branch)")!
        guard let req = try? makeRequest(url: url, token: cfg.token),
              let res = try? await transport.send(req),
              (200..<300).contains(res.statusCode) else {
            return nil
        }
        struct ShaPayload: Decodable { let sha: String? }
        return try? JSONDecoder().decode(ShaPayload.self, from: res.data).sha
    }

    private func putFileBase64(
        cfg: GitHubSyncConfig,
        repoPath: String,
        base64Content: String,
        message: String,
        existingSHA: String?
    ) async throws -> String? {
        let sha: String?
        if let existingSHA {
            sha = existingSHA
        } else {
            sha = await getFileSHA(cfg: cfg, repoPath: repoPath)
        }
        let owner = cfg.owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.owner
        let repo = cfg.repo.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.repo
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(repoPath))")!

        var body: [String: Any] = [
            "message": message,
            "content": base64Content,
            "branch": cfg.branch
        ]
        if let sha { body["sha"] = sha }

        let req = try makeRequest(url: url, method: "PUT", token: cfg.token, jsonBody: body)
        let res = try await transport.send(req)
        guard (200..<300).contains(res.statusCode) else {
            let errText = String(data: res.data, encoding: .utf8) ?? ""
            throw GitHubSyncError.apiError(res.statusCode, String(errText.prefix(120)))
        }
        struct PutResponse: Decodable {
            struct Content: Decodable { let sha: String? }
            let content: Content?
        }
        return (try? JSONDecoder().decode(PutResponse.self, from: res.data))?.content?.sha
    }

    public func saveRecipe(cfg: GitHubSyncConfig, recipe: Recipe) async throws -> Recipe {
        var updated = recipe

        if updated.image.hasPrefix("data:image/"), (updated.rawImage?.isEmpty ?? true) {
            if let match = ObsidianMarkdown.firstMatch(in: updated.image, pattern: #"^data:image/([a-zA-Z0-9+.-]+);base64,(.+)$"#),
               match.count > 2 {
                let rawExt = match[1].lowercased()
                let ext = rawExt == "jpeg" ? "jpg" : rawExt
                let imgRel = "Bilder/\(ObsidianMarkdown.slugify(updated.title)).\(ext)"
                let imgRepoPath = joinRepoPath(basePath: cfg.basePath, relPath: imgRel)
                _ = try await putFileBase64(
                    cfg: cfg,
                    repoPath: imgRepoPath,
                    base64Content: match[2],
                    message: "Foto hinzugefügt: \(updated.title)",
                    existingSHA: nil
                )
                updated.rawImage = imgRel
            }
        }

        let baseRel = (!updated.relPath.isEmpty ? updated.relPath : (!updated.fileName.isEmpty ? updated.fileName : "\(ObsidianMarkdown.slugify(updated.title)).md"))
            .drop(while: { $0 == "/" })
        let fullRel = baseRel.lowercased().hasSuffix(".md") ? String(baseRel) : "\(baseRel).md"
        let repoPath = joinRepoPath(basePath: cfg.basePath, relPath: fullRel)
        let md = ObsidianMarkdown.serializeRecipe(updated)

        if let newSHA = try await putFileBase64(
            cfg: cfg,
            repoPath: repoPath,
            base64Content: Self.encodeUTF8Base64(md),
            message: "Rezept gespeichert: \(updated.title)",
            existingSHA: updated.githubSha
        ) {
            updated.githubSha = newSHA
        }
        updated.relPath = fullRel
        return updated
    }

    public func deleteRecipe(cfg: GitHubSyncConfig, recipe: Recipe) async throws -> Bool {
        let relPath = (!recipe.relPath.isEmpty ? recipe.relPath : recipe.fileName).drop(while: { $0 == "/" })
        guard !relPath.isEmpty else { return false }
        let repoPath = joinRepoPath(basePath: cfg.basePath, relPath: String(relPath))
        let sha: String?
        if let existing = recipe.githubSha {
            sha = existing
        } else {
            sha = await getFileSHA(cfg: cfg, repoPath: repoPath)
        }
        guard let sha else { return false }

        let owner = cfg.owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.owner
        let repo = cfg.repo.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cfg.repo
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(repoPath))")!
        let req = try makeRequest(
            url: url,
            method: "DELETE",
            token: cfg.token,
            jsonBody: [
                "message": "Rezept gelöscht: \(recipe.title.isEmpty ? String(relPath) : recipe.title)",
                "sha": sha,
                "branch": cfg.branch
            ]
        )
        let res = try await transport.send(req)
        return (200..<300).contains(res.statusCode)
    }
}
