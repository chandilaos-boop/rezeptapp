import Foundation

// MARK: - Recipe Model (1:1 parity with Web App JSON & Obsidian Markdown)

public struct Recipe: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var fileName: String
    public var relPath: String
    public var githubSha: String?
    public var title: String
    public var categories: [String]
    public var prepTime: String
    public var cookTime: String
    public var servings: Double
    public var rating: Int
    public var favorite: Bool
    public var source: String
    public var status: String
    /// Display image reference: https URL, data:image/... URL, bundled image key (e.g. ./images/...),
    /// /api/vault/asset?... path, or local file URL string.
    public var image: String
    /// Original Obsidian image reference (e.g. "Bilder/kuerbissuppe.webp") preserved on save.
    public var rawImage: String?
    public var ingredients: [String]
    public var directions: [String]
    public var notes: String
    public var updatedAt: String

    public init(
        id: String,
        fileName: String,
        relPath: String? = nil,
        githubSha: String? = nil,
        title: String,
        categories: [String] = ["Allgemein"],
        prepTime: String = "",
        cookTime: String = "",
        servings: Double = 4,
        rating: Int = 0,
        favorite: Bool = false,
        source: String = "",
        status: String = "aktiv",
        image: String = "",
        rawImage: String? = nil,
        ingredients: [String] = [],
        directions: [String] = [],
        notes: String = "",
        updatedAt: String = ISO8601DateFormatter().string(from: Date())
    ) {
        self.id = id
        self.fileName = fileName
        self.relPath = relPath ?? fileName
        self.githubSha = githubSha
        self.title = title
        self.categories = categories.isEmpty ? ["Allgemein"] : categories
        self.prepTime = prepTime
        self.cookTime = cookTime
        self.servings = servings > 0 ? servings : 4
        self.rating = min(5, max(0, rating))
        self.favorite = favorite
        self.source = source
        self.status = status.isEmpty ? "aktiv" : status
        self.image = image
        self.rawImage = rawImage
        self.ingredients = ingredients
        self.directions = directions
        self.notes = notes
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, fileName, relPath, githubSha, title, categories
        case prepTime, cookTime, servings, rating, favorite
        case source, status, image, rawImage, ingredients, directions, notes, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Unbenanntes Rezept"
        let fileName = try c.decodeIfPresent(String.self, forKey: .fileName) ?? "\(ObsidianMarkdown.slugify(title)).md"
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? ObsidianMarkdown.slugify(title)
        self.fileName = fileName
        self.relPath = try c.decodeIfPresent(String.self, forKey: .relPath) ?? fileName
        self.githubSha = try c.decodeIfPresent(String.self, forKey: .githubSha)
        self.title = title
        let cats = try c.decodeIfPresent([String].self, forKey: .categories) ?? []
        self.categories = cats.isEmpty ? ["Allgemein"] : cats
        self.prepTime = try c.decodeIfPresent(String.self, forKey: .prepTime) ?? ""
        self.cookTime = try c.decodeIfPresent(String.self, forKey: .cookTime) ?? ""
        let serv = try c.decodeIfPresent(Double.self, forKey: .servings) ?? 4
        self.servings = serv > 0 ? serv : 4
        let rat = try c.decodeIfPresent(Int.self, forKey: .rating) ?? 0
        self.rating = min(5, max(0, rat))
        self.favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        self.source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? "aktiv"
        self.image = try c.decodeIfPresent(String.self, forKey: .image) ?? ""
        self.rawImage = try c.decodeIfPresent(String.self, forKey: .rawImage)
        self.ingredients = try c.decodeIfPresent([String].self, forKey: .ingredients) ?? []
        self.directions = try c.decodeIfPresent([String].self, forKey: .directions) ?? []
        self.notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        self.updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt) ?? ISO8601DateFormatter().string(from: Date())
    }
}

// MARK: - Ingredient Scaling Models

public struct ParsedIngredient: Equatable, Sendable {
    public let isGroup: Bool
    public let raw: String
    public let groupTitle: String?
    public let amount: Double?
    public let amountMax: Double?
    public let unit: String
    public let name: String

    public init(
        isGroup: Bool,
        raw: String,
        groupTitle: String? = nil,
        amount: Double? = nil,
        amountMax: Double? = nil,
        unit: String = "",
        name: String = ""
    ) {
        self.isGroup = isGroup
        self.raw = raw
        self.groupTitle = groupTitle
        self.amount = amount
        self.amountMax = amountMax
        self.unit = unit
        self.name = name
    }
}

public struct ScaledIngredient: Equatable, Sendable {
    public let parsed: ParsedIngredient
    public let scaledAmount: Double?
    public let scaledAmountMax: Double?
    public let displayAmount: String

    public var isGroup: Bool { parsed.isGroup }
    public var groupTitle: String? { parsed.groupTitle }
    public var raw: String { parsed.raw }
    public var unit: String { parsed.unit }
    public var name: String { parsed.name }

    public var quantityText: String {
        [displayAmount, unit].filter { !$0.isEmpty }.joined(separator: " ")
    }

    public var fullDisplayLine: String {
        [quantityText, name].filter { !$0.isEmpty }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    public init(
        parsed: ParsedIngredient,
        scaledAmount: Double?,
        scaledAmountMax: Double?,
        displayAmount: String
    ) {
        self.parsed = parsed
        self.scaledAmount = scaledAmount
        self.scaledAmountMax = scaledAmountMax
        self.displayAmount = displayAmount
    }
}

// MARK: - Nutrition Models

public struct NutritionEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var aliases: [String]
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var pieceGrams: Double?
    public var custom: Bool
    public var source: String?

    public init(
        id: String,
        name: String,
        aliases: [String] = [],
        kcal: Double,
        protein: Double,
        carbs: Double,
        fat: Double,
        pieceGrams: Double? = nil,
        custom: Bool = false,
        source: String? = nil
    ) {
        self.id = id
        self.name = name
        self.aliases = aliases
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.pieceGrams = pieceGrams
        self.custom = custom
        self.source = source
    }
}

public struct NutritionTotals: Equatable, Sendable {
    public let grams: Int
    public let kcal: Int
    public let protein: Double
    public let carbs: Double
    public let fat: Double

    public init(grams: Int, kcal: Int, protein: Double, carbs: Double, fat: Double) {
        self.grams = grams
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }
}

public struct NutritionPer100g: Equatable, Sendable {
    public let kcal: Int
    public let protein: Double
    public let carbs: Double
    public let fat: Double

    public init(kcal: Int, protein: Double, carbs: Double, fat: Double) {
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }
}

public struct NutritionItemBreakdown: Identifiable, Equatable, Sendable {
    public let id: String
    public let raw: String
    public let name: String
    public let displayAmount: String
    public let matched: NutritionEntry?
    public let grams: Int
    public let kcal: Int
    public let protein: Double
    public let carbs: Double
    public let fat: Double

    public init(
        id: String,
        raw: String,
        name: String,
        displayAmount: String,
        matched: NutritionEntry?,
        grams: Int,
        kcal: Int,
        protein: Double,
        carbs: Double,
        fat: Double
    ) {
        self.id = id
        self.raw = raw
        self.name = name
        self.displayAmount = displayAmount
        self.matched = matched
        self.grams = grams
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }
}

public struct RecipeNutritionSummary: Equatable, Sendable {
    public let servings: Double
    public let total: NutritionTotals
    public let perServing: NutritionTotals
    public let per100g: NutritionPer100g
    public let coverage: Int
    public let matchedCount: Int
    public let ingredientCount: Int
    public let items: [NutritionItemBreakdown]

    public init(
        servings: Double,
        total: NutritionTotals,
        perServing: NutritionTotals,
        per100g: NutritionPer100g,
        coverage: Int,
        matchedCount: Int,
        ingredientCount: Int,
        items: [NutritionItemBreakdown]
    ) {
        self.servings = servings
        self.total = total
        self.perServing = perServing
        self.per100g = per100g
        self.coverage = coverage
        self.matchedCount = matchedCount
        self.ingredientCount = ingredientCount
        self.items = items
    }
}

// MARK: - Timer Models

public enum TimerSegment: Equatable, Sendable {
    case text(String)
    case timer(label: String, seconds: Int)
}

public struct CookingTimer: Identifiable, Equatable, Sendable {
    public let id: String
    public var label: String
    public let totalSeconds: Int
    public var remainingSeconds: Int
    public var isRunning: Bool
    public var isFinished: Bool
    public var endDate: Date

    public init(
        id: String = UUID().uuidString,
        label: String,
        totalSeconds: Int,
        remainingSeconds: Int? = nil,
        isRunning: Bool = true,
        isFinished: Bool = false,
        endDate: Date? = nil
    ) {
        self.id = id
        self.label = label
        self.totalSeconds = totalSeconds
        let rem = remainingSeconds ?? totalSeconds
        self.remainingSeconds = rem
        self.isRunning = isRunning
        self.isFinished = isFinished
        self.endDate = endDate ?? Date().addingTimeInterval(TimeInterval(rem))
    }
}

// MARK: - Sync & Integration Config Models (Tokens stored in Keychain, never hardcoded)

public struct GitHubSyncConfig: Codable, Equatable, Sendable {
    public var owner: String
    public var repo: String
    public var branch: String
    public var basePath: String
    public var token: String

    public init(
        owner: String,
        repo: String,
        branch: String = "main",
        basePath: String = "",
        token: String
    ) {
        self.owner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        self.repo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = branch.trimmingCharacters(in: .whitespacesAndNewlines)
        self.branch = b.isEmpty ? "main" : b
        self.basePath = basePath.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isValid: Bool {
        !owner.isEmpty && !repo.isEmpty && !token.isEmpty
    }
}

public struct TodoistConfig: Codable, Equatable, Sendable {
    public var token: String
    public var projectId: String
    public var projectName: String

    public init(token: String, projectId: String = "", projectName: String = "") {
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.projectId = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.projectName = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isValid: Bool {
        !token.isEmpty
    }
}

public struct TodoistProject: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct TodoistSendResult: Equatable, Sendable {
    public let created: Int
    public let failed: Int

    public init(created: Int, failed: Int) {
        self.created = created
        self.failed = failed
    }
}

public struct LocalServerConfig: Codable, Equatable, Sendable {
    public var baseURLString: String

    public init(baseURLString: String) {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        self.baseURLString = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }

    public var baseURL: URL? {
        URL(string: baseURLString)
    }
}

// MARK: - Formatting Helpers

public enum ServingsFormatter {
    public static func format(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }
}
