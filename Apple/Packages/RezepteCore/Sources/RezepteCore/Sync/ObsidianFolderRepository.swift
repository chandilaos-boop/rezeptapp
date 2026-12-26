import Foundation

/// Direktes Lesen & Schreiben eines lokalen / iCloud Obsidian-Rezepte-Ordners.
/// Spiegelt die Vault-Logik aus `server.mjs` (inkl. MOC-Filter und ![[Foto]]-Auflösung).
public struct ObsidianFolderRepository: Sendable {
    public init() {}

    public func resolveVaultRoot(from recipeDir: URL) -> URL {
        var curr = recipeDir.standardizedFileURL
        for _ in 0..<4 {
            let obsidianDir = curr.appendingPathComponent(".obsidian")
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: obsidianDir.path, isDirectory: &isDir), isDir.boolValue {
                return curr
            }
            let parent = curr.deletingLastPathComponent()
            if parent.path == curr.path { break }
            curr = parent
        }
        return recipeDir.deletingLastPathComponent()
    }

    public func loadRecipes(from directoryURL: URL) throws -> [Recipe] {
        let fm = FileManager.default
        let baseDir = directoryURL.standardizedFileURL
        let vaultRoot = resolveVaultRoot(from: baseDir)
        var results: [Recipe] = []
        try walk(dir: baseDir, baseDir: baseDir, vaultRoot: vaultRoot, depth: 0, fm: fm, results: &results)
        return results.sorted {
            $0.title.localizedCompare($1.title) == .orderedAscending
        }
    }

    private func walk(
        dir: URL,
        baseDir: URL,
        vaultRoot: URL,
        depth: Int,
        fm: FileManager,
        results: inout [Recipe]
    ) throws {
        guard depth <= 4 else { return }
        let entries = (try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        for entry in entries {
            let name = entry.lastPathComponent
            if name.hasPrefix(".") || name.hasPrefix("_backup") { continue }
            let resourceValues = try? entry.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
            if resourceValues?.isDirectory == true {
                try walk(dir: entry, baseDir: baseDir, vaultRoot: vaultRoot, depth: depth + 1, fm: fm, results: &results)
            } else if name.lowercased().hasSuffix(".md") {
                guard let content = try? String(contentsOf: entry, encoding: .utf8) else { continue }
                if ObsidianMarkdown.isNonRecipeNote(fileName: name, content: content) { continue }

                let relPath = relativePath(of: entry.standardizedFileURL, to: baseDir)
                let idBase = relPath.replacingOccurrences(of: #"\.md$"#, with: "", options: [.regularExpression, .caseInsensitive])
                let updatedAt = ISO8601DateFormatter().string(from: resourceValues?.contentModificationDate ?? Date())

                var parsed = ObsidianMarkdown.parseRecipe(
                    content,
                    meta: .init(
                        fileName: name,
                        relPath: relPath,
                        id: ObsidianMarkdown.slugify(idBase),
                        updatedAt: updatedAt
                    )
                )

                if !parsed.image.isEmpty &&
                    parsed.image.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) == nil &&
                    !parsed.image.hasPrefix("data:") &&
                    !parsed.image.hasPrefix("./images/") {
                    parsed.rawImage = parsed.image
                    if let assetURL = findAsset(named: parsed.image, in: baseDir, vaultRoot: vaultRoot, fm: fm) {
                        parsed.image = assetURL.absoluteString
                    }
                }
                results.append(parsed)
            }
        }
    }

    private func relativePath(of file: URL, to base: URL) -> String {
        let basePath = base.path.hasSuffix("/") ? base.path : base.path + "/"
        if file.path.hasPrefix(basePath) {
            return String(file.path.dropFirst(basePath.count))
        }
        return file.lastPathComponent
    }

    private func findAsset(named fileParam: String, in recipeDir: URL, vaultRoot: URL, fm: FileManager) -> URL? {
        let clean = fileParam
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .replacingOccurrences(of: "..", with: "")
        let baseName = URL(fileURLWithPath: clean).lastPathComponent

        let candidates: [URL] = [
            recipeDir.appendingPathComponent(clean),
            vaultRoot.appendingPathComponent(clean),
            vaultRoot.appendingPathComponent("attachments").appendingPathComponent(baseName),
            vaultRoot.appendingPathComponent("Attachments").appendingPathComponent(baseName),
            vaultRoot.appendingPathComponent("Medien").appendingPathComponent(baseName),
            recipeDir.appendingPathComponent("Bilder").appendingPathComponent(baseName),
            recipeDir.appendingPathComponent("attachments").appendingPathComponent(baseName)
        ]

        let rootPath = vaultRoot.standardizedFileURL.path
        for candidate in candidates {
            let resolved = candidate.standardizedFileURL
            guard resolved.path.hasPrefix(rootPath) else { continue }
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: resolved.path, isDirectory: &isDir), !isDir.boolValue {
                return resolved
            }
        }
        return nil
    }

    public func saveRecipe(_ recipe: Recipe, to directoryURL: URL) throws {
        let fm = FileManager.default
        let baseDir = directoryURL.standardizedFileURL
        var toSave = recipe

        // If a newly captured data:image/... photo exists without rawImage, write it to Bilder/<slug>.<ext>
        if toSave.image.hasPrefix("data:image/"), (toSave.rawImage?.isEmpty ?? true) {
            if let match = ObsidianMarkdown.firstMatch(in: toSave.image, pattern: #"^data:image/([a-zA-Z0-9+.-]+);base64,(.+)$"#),
               match.count > 2,
               let imgData = Data(base64Encoded: match[2]) {
                let rawExt = match[1].lowercased()
                let ext = rawExt == "jpeg" ? "jpg" : rawExt
                let imgRel = "Bilder/\(ObsidianMarkdown.slugify(toSave.title)).\(ext)"
                let imgTarget = baseDir.appendingPathComponent(imgRel).standardizedFileURL
                if imgTarget.path.hasPrefix(baseDir.path) {
                    try fm.createDirectory(at: imgTarget.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try imgData.write(to: imgTarget, options: .atomic)
                    toSave.rawImage = imgRel
                }
            }
        }

        let rawRel = (!toSave.relPath.isEmpty ? toSave.relPath : (!toSave.fileName.isEmpty ? toSave.fileName : "\(ObsidianMarkdown.slugify(toSave.title)).md"))
            .replacingOccurrences(of: "..", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let fullRel = rawRel.lowercased().hasSuffix(".md") ? rawRel : "\(rawRel).md"
        let targetURL = baseDir.appendingPathComponent(fullRel).standardizedFileURL

        guard targetURL.path.hasPrefix(baseDir.path) else {
            throw NSError(domain: "ObsidianFolderRepository", code: 403, userInfo: [
                NSLocalizedDescriptionKey: "Ungültiger Dateipfad."
            ])
        }

        try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let markdown = ObsidianMarkdown.serializeRecipe(toSave)
        try markdown.write(to: targetURL, atomically: true, encoding: .utf8)
    }

    public func deleteRecipe(_ recipe: Recipe, from directoryURL: URL) throws {
        let baseDir = directoryURL.standardizedFileURL
        let rawRel = (!recipe.relPath.isEmpty ? recipe.relPath : recipe.fileName)
            .replacingOccurrences(of: "..", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !rawRel.isEmpty else { return }

        let targetURL = baseDir.appendingPathComponent(rawRel).standardizedFileURL
        guard targetURL.path.hasPrefix(baseDir.path) else { return }
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
    }
}
