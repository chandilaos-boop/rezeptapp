import Foundation

/// Obsidian-kompatibler YAML-Frontmatter & Markdown Parser / Serializer.
/// 1:1 kompatibel mit `src/lib/markdown.js` der Web-App.
public enum ObsidianMarkdown {
    public struct ParseMeta: Sendable {
        public var fileName: String?
        public var relPath: String?
        public var id: String?
        public var updatedAt: String?

        public init(fileName: String? = nil, relPath: String? = nil, id: String? = nil, updatedAt: String? = nil) {
            self.fileName = fileName
            self.relPath = relPath
            self.id = id
            self.updatedAt = updatedAt
        }
    }

    public enum YAMLValue: Equatable, Sendable {
        case bool(Bool)
        case number(Double)
        case string(String)
        case array([String])

        var stringValue: String? {
            switch self {
            case .string(let s): return s
            case .number(let n):
                return n.rounded() == n ? String(Int(n)) : String(n)
            case .bool(let b): return b ? "true" : "false"
            case .array: return nil
            }
        }

        var boolValue: Bool {
            switch self {
            case .bool(let b): return b
            case .string(let s): return !s.isEmpty && s.lowercased() != "false"
            case .number(let n): return n != 0
            case .array(let a): return !a.isEmpty
            }
        }

        var numberValue: Double? {
            switch self {
            case .number(let n): return n
            case .string(let s): return Double(s.replacingOccurrences(of: ",", with: "."))
            default: return nil
            }
        }

        var arrayValue: [String] {
            switch self {
            case .array(let a): return a
            case .string(let s): return s.isEmpty ? [] : [s]
            case .number(let n): return [n.rounded() == n ? String(Int(n)) : String(n)]
            case .bool(let b): return [b ? "true" : "false"]
            }
        }
    }

    public static func slugify(_ text: String?) -> String {
        let base = (text?.isEmpty == false ? text! : "rezept")
            .lowercased()
            .replacingOccurrences(of: "ä", with: "ae")
            .replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue")
            .replacingOccurrences(of: "ß", with: "ss")
        let replaced = base.replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        let trimmed = replaced.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "rezept" : trimmed
    }

    /// Erkennt Obsidian-Übersichtsseiten (MOCs, Vorlagen, Index-Dateien), die keine Rezepte sind.
    public static func isNonRecipeNote(fileName: String, content: String = "") -> Bool {
        let name = fileName.lowercased()
        if name.range(of: #"^00\s|\bmoc\b|vorlage|template|index\.md$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static func stripWikilinks(_ text: String) -> String {
        var result = text
        // [[Ziel|Anzeigename]] -> Anzeigename
        result = replaceRegex(result, pattern: #"\[\[[^\]|]+\|([^\]]+)\]\]"#, template: "$1")
        // [[Ziel]] -> Ziel
        result = replaceRegex(result, pattern: #"\[\[([^\]]+)\]\]"#, template: "$1")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractEmbeddedImage(from body: String) -> String {
        if let m = firstMatch(
            in: body,
            pattern: #"!\[\[([^\]|]+?\.(?:jpg|jpeg|png|webp|jxl|avif|heic|gif))(?:\|[^\]]*)?\]\]"#,
            caseInsensitive: true
        ), m.count > 1 {
            return m[1].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let m = firstMatch(
            in: body,
            pattern: #"!\[[^\]]*\]\(([^)]+\.(?:jpg|jpeg|png|webp|jxl|avif|gif)[^)]*)\)"#,
            caseInsensitive: true
        ), m.count > 1 {
            return m[1].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    private static func extractStandaloneURL(from text: String) -> String {
        if let m = firstMatch(in: text, pattern: #"\[(https?://[^\]]+)\]\((https?://[^)]+)\)"#), m.count > 2 {
            return m[2].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let m = firstMatch(in: text, pattern: #"https?://[^\s)>]+"#), !m.isEmpty {
            return m[0].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    private static func parseTableIngredientRow(_ line: String) -> String? {
        guard line.hasPrefix("|"), line.hasSuffix("|"), line.count >= 2 else { return nil }
        let inner = String(line.dropFirst().dropLast())
        let cells = inner.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        if cells.allSatisfy({ $0.isEmpty || $0.range(of: #"^:?-+:?$"#, options: .regularExpression) != nil }) {
            return ""
        }
        if let first = cells.first,
           first.range(of: #"^(menge|zutat|zutaten|anzahl|einheit)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return ""
        }
        let nonEmpty = cells.filter { !$0.isEmpty }
        if nonEmpty.isEmpty { return "" }
        if nonEmpty.count >= 3 {
            return "\(nonEmpty[0]) \(nonEmpty[1]) (\(nonEmpty.dropFirst(2).joined(separator: ", ")))"
        }
        return nonEmpty.joined(separator: " ")
    }

    private static func looksLikeIngredientLine(_ line: String) -> Bool {
        let clean = replaceRegex(line, pattern: #"^[-*•]\s+(?:\[[ xX]\]\s+)?"#, template: "")
            .trimmingCharacters(in: .whitespaces)
        if clean.isEmpty { return false }
        if clean.range(of: #"^\[?https?://"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return false
        }
        if clean.range(
            of: #"^(?:ca\.?\s*)?\d+(?:[.,/–-]\d+)?\s*(?:g|kg|ml|l|el|tl|prise|prisen|bund|stück|stk|dose|dosen|becher|pck|päckchen|scheiben?|zehe|zehen|tasse|tassen|handvoll|messerspitze|msp|cm|%)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil {
            return true
        }
        if clean.range(of: #"^(?:ca\.?\s*)?\d+(?:[.,/–-]\d+)?\s+[A-ZÄÖÜa-zäöü]"#, options: .regularExpression) != nil && clean.count < 75 {
            return true
        }
        return false
    }

    private static func extractInlineTags(from body: String) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        let regex = try? NSRegularExpression(pattern: #"(?:^|\s)#([a-zA-ZäöüÄÖÜß][a-zA-Z0-9äöüÄÖÜß/_-]*)"#)
        let nsBody = body as NSString
        let matches = regex?.matches(in: body, range: NSRange(location: 0, length: nsBody.length)) ?? []
        for match in matches where match.numberOfRanges > 1 {
            let fullTag = nsBody.substring(with: match.range(at: 1))
            let leaf = fullTag.split(separator: "/").last.map(String.init) ?? fullTag
            guard !leaf.isEmpty else { continue }
            if leaf.range(of: #"^(rezept|rezepte|kochen|moc)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
                continue
            }
            let capitalized = leaf.prefix(1).uppercased() + leaf.dropFirst()
            if seen.insert(capitalized).inserted {
                ordered.append(capitalized)
            }
        }
        return ordered
    }

    private static func parseYAMLValue(_ raw: String) -> YAMLValue {
        let val = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if val == "true" { return .bool(true) }
        if val == "false" { return .bool(false) }
        if val == "null" || val.isEmpty { return .string("") }
        if val.range(of: #"^-?\d+(\.\d+)?$"#, options: .regularExpression) != nil, let num = Double(val) {
            return .number(num)
        }
        if val.hasPrefix("[") && val.hasSuffix("]") {
            let inner = String(val.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
            if inner.isEmpty { return .array([]) }
            let items = inner.split(separator: ",").compactMap { segment -> String? in
                var s = segment.trimmingCharacters(in: .whitespaces)
                if (s.hasPrefix("\"") && s.hasSuffix("\"")) || (s.hasPrefix("'") && s.hasSuffix("'")) {
                    if s.count >= 2 { s = String(s.dropFirst().dropLast()) }
                }
                let cleaned = stripWikilinks(s)
                return cleaned.isEmpty ? nil : cleaned
            }
            return .array(items)
        }
        if ((val.hasPrefix("\"") && val.hasSuffix("\"")) || (val.hasPrefix("'") && val.hasSuffix("'"))) && val.count >= 2 {
            return .string(String(val.dropFirst().dropLast()))
        }
        return .string(val)
    }

    public static func parseFrontmatter(_ markdown: String) -> (data: [String: YAMLValue], body: String) {
        let text = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        guard let regex = try? NSRegularExpression(pattern: #"^---\n([\s\S]*?)\n---\n?([\s\S]*)$"#),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              match.numberOfRanges >= 3 else {
            return ([:], text)
        }

        let nsText = text as NSString
        let yamlBlock = nsText.substring(with: match.range(at: 1))
        let body = nsText.substring(with: match.range(at: 2))
        var data: [String: YAMLValue] = [:]
        var currentKey: String?

        for line in yamlBlock.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            if let listMatch = firstMatch(in: line, pattern: #"^\s*-\s+(.*)$"#), listMatch.count > 1, let key = currentKey {
                let parsedItem = parseYAMLValue(listMatch[1])
                let itemStr = stripWikilinks(parsedItem.stringValue ?? "")
                var arr: [String]
                if case .array(let existing) = data[key] {
                    arr = existing
                } else {
                    arr = []
                }
                if !itemStr.isEmpty { arr.append(itemStr) }
                data[key] = .array(arr)
                continue
            }

            if let kvMatch = firstMatch(in: line, pattern: #"^([a-zA-Z0-9äöüÄÖÜß_-]+):\s*(.*)$"#), kvMatch.count > 2 {
                let key = kvMatch[1].trimmingCharacters(in: .whitespaces)
                let rawVal = kvMatch[2]
                currentKey = key
                if rawVal.trimmingCharacters(in: .whitespaces).isEmpty {
                    data[key] = .array([])
                } else {
                    data[key] = parseYAMLValue(rawVal)
                }
            }
        }

        return (data, body)
    }

    public static func parseRecipe(_ markdown: String, meta: ParseMeta = ParseMeta()) -> Recipe {
        let (data, body) = parseFrontmatter(markdown)

        var title = (data["title"]?.stringValue ?? data["titel"]?.stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if title.isEmpty {
            if let headingMatch = firstMatch(in: body, pattern: #"(?m)^(#{1,2})\s+(.+)$"#), headingMatch.count > 2, headingMatch[1] == "#" {
                title = stripWikilinks(headingMatch[2])
            }
        }
        if title.isEmpty, let fileName = meta.fileName {
            let stripped = fileName.replacingOccurrences(of: #"\.md$"#, with: "", options: [.regularExpression, .caseInsensitive])
            title = stripped.replacingOccurrences(of: #"[-_]+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if title.isEmpty { title = "Unbenanntes Rezept" }

        var introLines: [String] = []
        var ingredientLines: [String] = []
        var directionLines: [String] = []
        var noteLines: [String] = []

        enum Section { case intro, ingredients, directions, notes }
        var activeSection: Section = .intro
        var extractedSource = ""

        for rawLine in body.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            // Skip embedded image lines
            if line.range(of: #"^!\[\[[^\]]+\]\]$"#, options: .regularExpression) != nil ||
                line.range(of: #"^!\[[^\]]*\]\([^)]+\)$"#, options: .regularExpression) != nil {
                continue
            }

            // Detect standalone URL lines
            if line.range(of: #"^(?:\[https?://[^\]]+\]\(https?://[^)]+\)|https?://\S+)$"#, options: .regularExpression) != nil {
                if extractedSource.isEmpty {
                    extractedSource = extractStandaloneURL(from: line)
                }
                continue
            }

            let mdHeading = firstMatch(in: line, pattern: #"^#{1,3}\s+(.+)$"#)
            let boldHeading = firstMatch(in: line, pattern: #"^[^\p{L}\p{N}]*\*\*([^*]+)\*\*:?$"#)
            let plainHeading: [String]? = line.range(
                of: #"^(Zutaten|Ingredients|Zubereitung|Anleitung|Schritte|Directions|Notizen|Tipps)\s*(?:\([^)]*\))?:?$"#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil ? [line, line] : nil

            if let headingMatch = mdHeading ?? boldHeading ?? plainHeading, headingMatch.count > 1 {
                let heading = replaceRegex(headingMatch[1], pattern: #"[^\p{L}\p{N}\s()–-]"#, template: "")
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()

                if heading.range(of: #"^(zutat|ingredient|einkaufsliste)"#, options: .regularExpression) != nil {
                    activeSection = .ingredients
                    continue
                } else if heading.range(of: #"^(zubereitung|anleitung|schritt|direction|instruction|method|cómo hacer|preparación)"#, options: .regularExpression) != nil {
                    activeSection = .directions
                    continue
                } else if heading.range(of: #"^(notiz|hinweis|tipp|note|servier|variation)"#, options: .regularExpression) != nil {
                    activeSection = .notes
                    continue
                }

                if activeSection == .ingredients && line.hasPrefix("### ") {
                    ingredientLines.append(rawLine)
                    continue
                }
                if line.range(of: #"^#\s+"#, options: .regularExpression) != nil && activeSection == .intro {
                    continue
                }
            }

            if line.range(of: #"^#\s+"#, options: .regularExpression) != nil && activeSection == .intro {
                continue
            }

            switch activeSection {
            case .intro: introLines.append(rawLine)
            case .ingredients: ingredientLines.append(rawLine)
            case .directions: directionLines.append(rawLine)
            case .notes: noteLines.append(rawLine)
            }
        }

        // Fallback for heading-less recipes
        if ingredientLines.isEmpty && directionLines.isEmpty && !introLines.isEmpty {
            var seenNonIngredientProse = false
            for rawLine in introLines {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                if line.isEmpty {
                    if seenNonIngredientProse { directionLines.append("") }
                    continue
                }
                if line.range(of: #"^\*\*(?:für\s+\d|portionen|quelle|\d+\s*(?:–|-)?\s*\d*\s*portionen)"#, options: [.regularExpression, .caseInsensitive]) != nil ||
                    line.hasPrefix(">") {
                    noteLines.append(replaceRegex(line, pattern: #"^>\s*"#, template: ""))
                    continue
                }
                if line.range(of: #"^\d+\s+portionen$"#, options: [.regularExpression, .caseInsensitive]) != nil ||
                    line.range(of: #"^für eine\s+"#, options: [.regularExpression, .caseInsensitive]) != nil {
                    noteLines.append(line)
                    continue
                }
                if line.hasPrefix("|") && line.hasSuffix("|") {
                    ingredientLines.append(rawLine)
                    continue
                }
                let isBullet = line.range(of: #"^[-*•]\s+"#, options: .regularExpression) != nil
                if !seenNonIngredientProse && (isBullet || looksLikeIngredientLine(line)) {
                    ingredientLines.append(rawLine)
                } else if !seenNonIngredientProse && line.hasPrefix("### ") {
                    directionLines.append(rawLine)
                    seenNonIngredientProse = true
                } else {
                    seenNonIngredientProse = true
                    directionLines.append(rawLine)
                }
            }
        } else if ingredientLines.isEmpty && !introLines.isEmpty {
            for rawLine in introLines {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                if line.isEmpty { continue }
                if (line.hasPrefix("|") && line.hasSuffix("|")) ||
                    line.range(of: #"^[-*•]\s+"#, options: .regularExpression) != nil ||
                    looksLikeIngredientLine(line) {
                    ingredientLines.append(rawLine)
                }
            }
        }

        let ingredients: [String] = ingredientLines.compactMap { rawLine in
            let l = rawLine.trimmingCharacters(in: .whitespaces)
            guard !l.isEmpty else { return nil }
            if l.hasPrefix("|") && l.hasSuffix("|") {
                if let parsedRow = parseTableIngredientRow(l), !parsedRow.isEmpty {
                    return stripWikilinks(parsedRow)
                }
                return nil
            }
            if l.hasPrefix("### ") { return l }
            if l.range(of: #"^\*\*[^*]+\*\*:?$"#, options: .regularExpression) != nil {
                let inner = replaceRegex(l, pattern: #"^\*\*|\*\*:?$"#, template: "").trimmingCharacters(in: .whitespaces)
                return "### \(inner)"
            }
            let stripped = replaceRegex(l, pattern: #"^[-*•]\s+(?:\[[ xX]\]\s+)?"#, template: "")
                .trimmingCharacters(in: .whitespaces)
            let cleaned = stripWikilinks(stripped)
            return cleaned.isEmpty ? nil : cleaned
        }

        var directions: [String] = []
        var currentStep = ""
        for rawLine in directionLines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if !currentStep.isEmpty {
                    directions.append(stripWikilinks(currentStep))
                    currentStep = ""
                }
                continue
            }
            if let numbered = firstMatch(in: line, pattern: #"^\d+[.)]\s+(.*)$"#), numbered.count > 1 {
                if !currentStep.isEmpty { directions.append(stripWikilinks(currentStep)) }
                currentStep = numbered[1]
            } else if let bulleted = firstMatch(in: line, pattern: #"^[-*•]\s+(?:\[[ xX]\]\s+)?(.*)$"#), bulleted.count > 1 {
                if !currentStep.isEmpty { directions.append(stripWikilinks(currentStep)) }
                currentStep = bulleted[1]
            } else if !currentStep.isEmpty {
                currentStep += " " + line
            } else {
                currentStep = line
            }
        }
        if !currentStep.isEmpty {
            directions.append(stripWikilinks(currentStep))
        }

        let notesFromBody = stripWikilinks(noteLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
        let notes = !notesFromBody.isEmpty ? notesFromBody : (data["notes"]?.stringValue ?? data["notizen"]?.stringValue ?? "")

        let categoriesSource = data["categories"] ?? data["kategorie"] ?? data["kategorien"] ?? data["category"] ?? data["tags"]
        var categories: [String] = (categoriesSource?.arrayValue ?? [])
            .map { raw in
                let stripped = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
                return stripWikilinks(stripped.trimmingCharacters(in: .whitespaces))
            }
            .filter { c in
                !c.isEmpty && c.range(of: #"^(rezept|rezepte|kochen|moc)$"#, options: [.regularExpression, .caseInsensitive]) == nil
            }

        if categories.isEmpty {
            categories = extractInlineTags(from: body)
        }
        if categories.isEmpty {
            categories = ["Allgemein"]
        }

        let rawServingsStr = (data["servings"] ?? data["portionen"] ?? data["yield"])?.stringValue ?? "4"
        let servingsNum: Double
        if let m = firstMatch(in: rawServingsStr, pattern: #"\d+(?:[.,]\d+)?"#), !m.isEmpty,
           let parsed = Double(m[0].replacingOccurrences(of: ",", with: ".")), parsed > 0 {
            servingsNum = parsed
        } else {
            servingsNum = 4
        }

        let ratingRaw = Int((data["rating"] ?? data["bewertung"])?.numberValue ?? 0)
        let rating = min(5, max(0, ratingRaw))
        let favorite = (data["favorite"] ?? data["favorit"])?.boolValue ?? false

        var image = (data["image"] ?? data["bild"] ?? data["cover"])?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !image.isEmpty {
            image = replaceRegex(image, pattern: #"^!\[\[|\]\]$"#, template: "")
            image = image.split(separator: "|").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? image
        } else {
            image = extractEmbeddedImage(from: body)
        }

        let id = meta.id ?? data["id"]?.stringValue ?? slugify(title)
        let fileName = meta.fileName ?? "\(slugify(title)).md"
        let sourceRaw = (data["source"] ?? data["quelle"] ?? data["url"])?.stringValue ?? extractedSource

        return Recipe(
            id: id.isEmpty ? slugify(title) : id,
            fileName: fileName,
            relPath: meta.relPath ?? fileName,
            title: title,
            categories: categories,
            prepTime: (data["prep_time"] ?? data["prepTime"] ?? data["vorbereitungszeit"])?.stringValue?.trimmingCharacters(in: .whitespaces) ?? "",
            cookTime: (data["cook_time"] ?? data["cookTime"] ?? data["kochzeit"] ?? data["zeit"])?.stringValue?.trimmingCharacters(in: .whitespaces) ?? "",
            servings: servingsNum,
            rating: rating,
            favorite: favorite,
            source: stripWikilinks(sourceRaw.trimmingCharacters(in: .whitespaces)),
            status: data["status"]?.stringValue?.trimmingCharacters(in: .whitespaces).isEmpty == false
                ? (data["status"]!.stringValue!.trimmingCharacters(in: .whitespaces))
                : "aktiv",
            image: image,
            ingredients: ingredients,
            directions: directions,
            notes: notes,
            updatedAt: meta.updatedAt ?? data["updated_at"]?.stringValue ?? ISO8601DateFormatter().string(from: Date())
        )
    }

    private static func yamlEscape(_ str: String) -> String {
        let s = str.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "\"\"" }
        if s.range(of: #"[:#\[\]{}&*!|>'"%@`\n]"#, options: .regularExpression) != nil {
            let escaped = s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escaped)\""
        }
        return s
    }

    public static func serializeRecipe(_ recipe: Recipe) -> String {
        var lines: [String] = ["---"]
        lines.append("title: \(yamlEscape(recipe.title))")

        let cats = recipe.categories.isEmpty ? ["Allgemein"] : recipe.categories
        var tagOrdered = ["kochen", "rezepte"]
        var tagSet = Set(tagOrdered)
        for cat in cats {
            let slug = slugify(cat)
            if !slug.isEmpty && slug != "allgemein" && slug != "rezept" && tagSet.insert(slug).inserted {
                tagOrdered.append(slug)
            }
        }
        lines.append("tags: [\(tagOrdered.joined(separator: ", "))]")
        lines.append("status: \(yamlEscape(recipe.status.isEmpty ? "aktiv" : recipe.status))")
        lines.append("categories:")
        for cat in cats {
            lines.append("  - \(yamlEscape(cat))")
        }
        if !recipe.prepTime.isEmpty { lines.append("prep_time: \(yamlEscape(recipe.prepTime))") }
        if !recipe.cookTime.isEmpty { lines.append("cook_time: \(yamlEscape(recipe.cookTime))") }

        let servingsValue = recipe.servings > 0 ? recipe.servings : 4
        let servingsStr = servingsValue.rounded() == servingsValue ? String(Int(servingsValue)) : String(servingsValue)
        lines.append("servings: \(servingsStr)")

        if recipe.rating > 0 { lines.append("rating: \(recipe.rating)") }
        if recipe.favorite { lines.append("favorite: true") }
        if !recipe.source.isEmpty { lines.append("source: \(yamlEscape(recipe.source))") }
        lines.append("---")
        lines.append("")

        lines.append("# \(recipe.title)")
        lines.append("")

        let imgRef: String
        if let raw = recipe.rawImage, !raw.isEmpty {
            imgRef = raw
        } else if !recipe.image.isEmpty && !recipe.image.hasPrefix("/api/vault/asset") && !recipe.image.hasPrefix("data:") {
            imgRef = recipe.image
        } else {
            imgRef = ""
        }

        if !imgRef.isEmpty {
            if imgRef.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) != nil {
                lines.append("![\(recipe.title)](\(imgRef))")
                lines.append("")
            } else {
                lines.append("![[\(imgRef)]]")
                lines.append("")
            }
        }

        lines.append("## Zutaten")
        for ing in recipe.ingredients {
            let trimmed = ing.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed.hasPrefix("### ") {
                lines.append("")
                lines.append(trimmed)
            } else {
                lines.append("- \(trimmed)")
            }
        }
        lines.append("")

        lines.append("## Zubereitung")
        for (idx, step) in recipe.directions.enumerated() {
            let trimmed = step.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                lines.append("\(idx + 1). \(trimmed)")
            }
        }

        let trimmedNotes = recipe.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNotes.isEmpty {
            lines.append("")
            lines.append("## Notizen")
            lines.append(trimmedNotes)
        }

        lines.append("")
        return lines.joined(separator: "\n")
    }

    // MARK: - Regex Helpers

    static func firstMatch(in text: String, pattern: String, caseInsensitive: Bool = false) -> [String]? {
        var options: NSRegularExpression.Options = []
        if caseInsensitive { options.insert(.caseInsensitive) }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)) else {
            return nil
        }
        return (0..<match.numberOfRanges).map { idx in
            let range = match.range(at: idx)
            return range.location == NSNotFound ? "" : nsText.substring(with: range)
        }
    }

    static func replaceRegex(_ text: String, pattern: String, template: String, caseInsensitive: Bool = false) -> String {
        var options: NSRegularExpression.Options = []
        if caseInsensitive { options.insert(.caseInsensitive) }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        let nsText = text as NSString
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: nsText.length), withTemplate: template)
    }
}
