import Foundation

/// Importiert Rezepte aus Schema.org JSON-LD HTML, Websites (URL) oder Obsidian Markdown.
/// 1:1 kompatibel mit `src/lib/importer.js`.
public enum RecipeImporter {
    public enum ImportError: LocalizedError, Sendable {
        case invalidURL
        case emptyInput
        case noStructuredRecipeData
        case networkFailure(String)

        public var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Bitte eine vollständige URL mit https:// eingeben."
            case .emptyInput:
                return "Bitte Rezepttext, HTML oder Markdown einfügen."
            case .noStructuredRecipeData:
                return "Auf dieser Seite wurden keine strukturierten Rezeptdaten (Schema.org/Recipe) gefunden."
            case .networkFailure(let message):
                return message
            }
        }
    }

    public static func formatISODuration(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let match = ObsidianMarkdown.firstMatch(
            in: iso,
            pattern: #"^P(?:\d+D)?T?(?:(\d+)H)?(?:(\d+)M)?"#,
            caseInsensitive: true
        ), match.count > 2 else {
            return iso
        }
        let h = Int(match[1]) ?? 0
        let m = Int(match[2]) ?? 0
        if h > 0 && m > 0 { return "\(h) Std. \(m) Min." }
        if h > 0 { return "\(h) Std." }
        if m > 0 { return "\(m) Min." }
        return ""
    }

    public static func decodeHTMLEntities(_ str: String?) -> String {
        guard let str, !str.isEmpty else { return "" }
        var s = str
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        s = ObsidianMarkdown.replaceRegex(s, pattern: #"<[^>]+>"#, template: "")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func findRecipeJSONLD(_ node: Any?) -> [String: Any]? {
        guard let node else { return nil }
        if let arr = node as? [Any] {
            for item in arr {
                if let found = findRecipeJSONLD(item) { return found }
            }
            return nil
        }
        if let dict = node as? [String: Any] {
            if let typeStr = dict["@type"] as? String, typeStr == "Recipe" {
                return dict
            }
            if let typeArr = dict["@type"] as? [String], typeArr.contains("Recipe") {
                return dict
            }
            if let graph = dict["@graph"] {
                return findRecipeJSONLD(graph)
            }
        }
        return nil
    }

    private static func extractInstructions(_ raw: Any?) -> [String] {
        guard let raw else { return [] }
        if let str = raw as? String {
            return str
                .components(separatedBy: CharacterSet.newlines)
                .map { decodeHTMLEntities($0) }
                .filter { !$0.isEmpty }
        }
        if let arr = raw as? [Any] {
            var out: [String] = []
            for item in arr {
                if let s = item as? String {
                    let clean = decodeHTMLEntities(s)
                    if !clean.isEmpty { out.append(clean) }
                } else if let dict = item as? [String: Any] {
                    if let sub = dict["itemListElement"] {
                        out.append(contentsOf: extractInstructions(sub))
                    } else if let text = dict["text"] as? String {
                        let clean = decodeHTMLEntities(text)
                        if !clean.isEmpty { out.append(clean) }
                    }
                }
            }
            return out
        }
        return []
    }

    private static func extractImage(_ img: Any?) -> String {
        guard let img else { return "" }
        if let s = img as? String { return s }
        if let arr = img as? [Any], let first = arr.first { return extractImage(first) }
        if let dict = img as? [String: Any], let url = dict["url"] as? String { return url }
        return ""
    }

    public static func parseRecipeFromHTML(_ html: String, sourceURL: String = "") throws -> Recipe {
        let pattern = #"<script[^>]*type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            throw ImportError.noStructuredRecipeData
        }

        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        var recipeLD: [String: Any]?

        for match in matches where match.numberOfRanges > 1 {
            let block = nsHTML.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = block.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) else {
                continue
            }
            if let found = findRecipeJSONLD(json) {
                recipeLD = found
                break
            }
        }

        guard let recipeLD else {
            throw ImportError.noStructuredRecipeData
        }

        let title = decodeHTMLEntities(recipeLD["name"] as? String ?? "Importiertes Rezept")

        let yieldStr: String
        if let arr = recipeLD["recipeYield"] as? [Any], let first = arr.first {
            yieldStr = String(describing: first)
        } else if let val = recipeLD["recipeYield"] {
            yieldStr = String(describing: val)
        } else {
            yieldStr = ""
        }
        let yieldNum: Double
        if let m = ObsidianMarkdown.firstMatch(in: yieldStr, pattern: #"\d+"#), !m.isEmpty, let n = Double(m[0]), n > 0 {
            yieldNum = n
        } else {
            yieldNum = 4
        }

        let rawCats = recipeLD["recipeCategory"] ?? recipeLD["recipeCuisine"] ?? ["Importiert"]
        var categories: [String] = []
        if let arr = rawCats as? [Any] {
            categories = arr.map { decodeHTMLEntities(String(describing: $0)) }.filter { !$0.isEmpty }
        } else if let str = rawCats as? String {
            categories = str.split(separator: ",").map { decodeHTMLEntities(String($0)) }.filter { !$0.isEmpty }
        }
        if categories.isEmpty { categories = ["Importiert"] }

        let ingredients = (recipeLD["recipeIngredient"] as? [Any] ?? [])
            .map { decodeHTMLEntities(String(describing: $0)) }
            .filter { !$0.isEmpty }

        let directions = extractInstructions(recipeLD["recipeInstructions"])
        let slug = ObsidianMarkdown.slugify(title)
        let suffix = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36).suffix(4)

        return Recipe(
            id: "\(slug)-\(suffix)",
            fileName: "\(slug).md",
            relPath: "\(slug).md",
            title: title,
            categories: categories,
            prepTime: formatISODuration(recipeLD["prepTime"] as? String),
            cookTime: formatISODuration((recipeLD["cookTime"] as? String) ?? (recipeLD["totalTime"] as? String)),
            servings: yieldNum,
            rating: 0,
            favorite: false,
            source: !sourceURL.isEmpty ? sourceURL : (recipeLD["url"] as? String ?? ""),
            image: extractImage(recipeLD["image"]),
            ingredients: ingredients,
            directions: directions,
            notes: decodeHTMLEntities(recipeLD["description"] as? String),
            updatedAt: ISO8601DateFormatter().string(from: Date())
        )
    }

    public static func importRecipeFromURL(
        _ urlString: String,
        transport: any HTTPTransport = URLSessionHTTPTransport()
    ) async throws -> Recipe {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) != nil,
              let url = URL(string: trimmed) else {
            throw ImportError.invalidURL
        }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("RezepteApp/1.0 (Apple Multiplatform)", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let response = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw ImportError.networkFailure("Website antwortete mit Status \(response.statusCode)")
        }
        guard let html = String(data: response.data, encoding: .utf8) ?? String(data: response.data, encoding: .isoLatin1) else {
            throw ImportError.networkFailure("Website-Inhalt konnte nicht gelesen werden.")
        }
        return try parseRecipeFromHTML(html, sourceURL: trimmed)
    }

    public static func importRecipeFromText(_ rawText: String) throws -> Recipe {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ImportError.emptyInput }

        if text.contains("application/ld+json") || text.hasPrefix("<") {
            return try parseRecipeFromHTML(text)
        }
        let suffix = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
        return ObsidianMarkdown.parseRecipe(text, meta: .init(id: "import-\(suffix)"))
    }
}
