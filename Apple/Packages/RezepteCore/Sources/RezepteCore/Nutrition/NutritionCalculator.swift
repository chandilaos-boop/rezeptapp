import Foundation

/// Nährwertrechner + Open Food Facts Live-Suche.
/// 1:1 portiert aus `src/lib/nutrition.js`.
public enum NutritionCalculator {
    private static let unitToGrams: [String: Double] = [
        "g": 1, "gramm": 1,
        "kg": 1000, "kilogramm": 1000,
        "mg": 0.001,
        "ml": 1, "milliliter": 1,
        "l": 1000, "liter": 1000,
        "cl": 10, "dl": 100,
        "el": 15, "esslöffel": 15, "tbsp": 15,
        "tl": 5, "teelöffel": 5, "tsp": 5,
        "prise": 0.5, "prisen": 0.5,
        "msp": 0.5, "messerspitze": 0.5, "messerspitzen": 0.5,
        "tasse": 200, "tassen": 200,
        "cup": 240, "cups": 240,
        "becher": 200,
        "handvoll": 35,
        "bund": 30, "bünde": 30,
        "zweig": 5, "zweige": 5,
        "stiel": 5, "stiele": 5,
        "blatt": 1, "blätter": 1,
        "scheibe": 30, "scheiben": 30,
        "dose": 400, "dosen": 400,
        "glas": 300, "gläser": 300,
        "packung": 200, "packungen": 200,
        "pck": 200, "pck.": 200,
        "päckchen": 15, "pkg": 200,
        "zehe": 4, "zehen": 4,
        "spritzer": 3, "tropfen": 0.5, "schuss": 25,
        "cm": 10, "oz": 28.35, "lb": 453.6
    ]

    private static let containerUnits: Set<String> = [
        "dose", "dosen", "glas", "gläser", "packung", "packungen", "pck", "pck.", "becher"
    ]

    private static let pieceUnits: Set<String> = [
        "stück", "stk", "stk.", "st.", "st", "schote", "schoten", "stange", "stangen", "knolle", "knollen", "kopf", "köpfe"
    ]

    private static func cleanIngredientSearchText(_ name: String) -> String {
        var s = name.lowercased()
        s = ObsidianMarkdown.replaceRegex(s, pattern: #"\([^)]*\)"#, template: " ")
        s = ObsidianMarkdown.replaceRegex(s, pattern: #",.*$"#, template: " ")
        s = ObsidianMarkdown.replaceRegex(
            s,
            pattern: #"\b(frisch|frische|frischer|frisches|fein|grob|gehackt|gehackte|gewürfelt|gewürfelte|gerieben|geriebener|geriebenes|geschnitten|geschält|klein|groß|mittelgroß|mittelgroße|reif|reife|bio|optional|nach geschmack|etwas|ca\.?|zum braten|zum servieren|zum bestäuben)\b"#,
            template: " "
        )
        s = ObsidianMarkdown.replaceRegex(s, pattern: #"\s+"#, template: " ")
        return s.trimmingCharacters(in: .whitespaces)
    }

    public static func matchNutritionItem(_ ingredientName: String, customEntries: [NutritionEntry] = []) -> NutritionEntry? {
        let db = customEntries + NutritionDatabase.builtIn
        let rawLower = ingredientName.lowercased()
        let cleaned = cleanIngredientSearchText(ingredientName)
        guard !cleaned.isEmpty || !rawLower.isEmpty else { return nil }

        var bestMatch: NutritionEntry?
        var bestScore = 0

        for item in db {
            let candidates = [item.name.lowercased()] + item.aliases.map { $0.lowercased() }
            for alias in candidates where !alias.isEmpty {
                if cleaned == alias || rawLower == alias {
                    return item
                }
                if rawLower.contains(alias) || cleaned.contains(alias) {
                    let isMultiWord = alias.contains(" ")
                    let score = alias.count
                        + (isMultiWord ? 12 : 0)
                        + (cleaned.hasPrefix(alias) ? 5 : 0)
                        + (item.custom ? 10 : 0)
                    if score > bestScore {
                        bestScore = score
                        bestMatch = item
                    }
                }
            }
        }

        return bestMatch
    }

    public static func estimateGrams(for scaledIngredient: ScaledIngredient, matchedItem: NutritionEntry?) -> Double {
        guard let amount = scaledIngredient.scaledAmount, amount > 0 else {
            let lower = scaledIngredient.name.lowercased()
            if lower.contains("salz") || lower.contains("pfeffer") { return 2 }
            return 0
        }

        let effectiveAmount: Double
        if let maxAmount = scaledIngredient.scaledAmountMax {
            effectiveAmount = (amount + maxAmount) / 2.0
        } else {
            effectiveAmount = amount
        }

        let unit = scaledIngredient.unit.lowercased().trimmingCharacters(in: .whitespaces)

        if !unit.isEmpty, let unitWeight = unitToGrams[unit] {
            if containerUnits.contains(unit) {
                if let explicit = ObsidianMarkdown.firstMatch(
                    in: scaledIngredient.name,
                    pattern: #"\((?:à|a|je)?\s*(\d+(?:[.,]\d+)?)\s*(g|ml|kg|l)\)"#,
                    caseInsensitive: true
                ), explicit.count > 2,
                   let w = Double(explicit[1].replacingOccurrences(of: ",", with: ".")) {
                    let wUnit = explicit[2].lowercased()
                    let mult = (wUnit == "kg" || wUnit == "l") ? 1000.0 : 1.0
                    return effectiveAmount * w * mult
                }
                if let pieceGrams = matchedItem?.pieceGrams {
                    return effectiveAmount * pieceGrams
                }
            }
            if (unit == "scheibe" || unit == "scheiben"), let pieceGrams = matchedItem?.pieceGrams {
                return effectiveAmount * pieceGrams
            }
            if (unit == "zehe" || unit == "zehen"), let pieceGrams = matchedItem?.pieceGrams {
                return effectiveAmount * pieceGrams
            }
            if (unit == "el" || unit == "esslöffel"), matchedItem?.id == "olivenoel" {
                return effectiveAmount * 13.5
            }
            return effectiveAmount * unitWeight
        }

        if unit.isEmpty || pieceUnits.contains(unit) {
            let pieceWeight = matchedItem?.pieceGrams ?? 100.0
            return effectiveAmount * pieceWeight
        }

        return effectiveAmount * 50.0
    }

    public static func calculate(
        recipe: Recipe,
        targetServings: Double? = nil,
        customEntries: [NutritionEntry] = []
    ) -> RecipeNutritionSummary {
        let baseServings = recipe.servings > 0 ? recipe.servings : 4
        let currentServings = (targetServings ?? baseServings) > 0 ? (targetServings ?? baseServings) : baseServings
        let factor = currentServings / baseServings

        var items: [NutritionItemBreakdown] = []
        var totalGrams = 0.0
        var totalKcal = 0.0
        var totalProtein = 0.0
        var totalCarbs = 0.0
        var totalFat = 0.0
        var matchedCount = 0
        var ingredientCount = 0

        for (index, rawLine) in recipe.ingredients.enumerated() {
            let parsed = IngredientScaler.parseIngredientLine(rawLine)
            if parsed.isGroup || parsed.raw.isEmpty { continue }
            ingredientCount += 1

            let scaled = IngredientScaler.scaleIngredient(parsed, factor: factor)
            let matched = matchNutritionItem(parsed.name, customEntries: customEntries)
            let grams = estimateGrams(for: scaled, matchedItem: matched)

            if let matched {
                matchedCount += 1
                let mult = grams / 100.0
                let kcal = matched.kcal * mult
                let protein = matched.protein * mult
                let carbs = matched.carbs * mult
                let fat = matched.fat * mult

                totalGrams += grams
                totalKcal += kcal
                totalProtein += protein
                totalCarbs += carbs
                totalFat += fat

                items.append(NutritionItemBreakdown(
                    id: "\(index)-\(rawLine)",
                    raw: rawLine,
                    name: parsed.name,
                    displayAmount: scaled.quantityText,
                    matched: matched,
                    grams: Int(grams.rounded()),
                    kcal: Int(kcal.rounded()),
                    protein: round1(protein),
                    carbs: round1(carbs),
                    fat: round1(fat)
                ))
            } else {
                items.append(NutritionItemBreakdown(
                    id: "\(index)-\(rawLine)",
                    raw: rawLine,
                    name: parsed.name,
                    displayAmount: scaled.quantityText,
                    matched: nil,
                    grams: Int(grams.rounded()),
                    kcal: 0,
                    protein: 0,
                    carbs: 0,
                    fat: 0
                ))
            }
        }

        let perServing = NutritionTotals(
            grams: Int((totalGrams / currentServings).rounded()),
            kcal: Int((totalKcal / currentServings).rounded()),
            protein: round1(totalProtein / currentServings),
            carbs: round1(totalCarbs / currentServings),
            fat: round1(totalFat / currentServings)
        )

        let per100g: NutritionPer100g
        if totalGrams > 0 {
            per100g = NutritionPer100g(
                kcal: Int(((totalKcal / totalGrams) * 100.0).rounded()),
                protein: round1((totalProtein / totalGrams) * 100.0),
                carbs: round1((totalCarbs / totalGrams) * 100.0),
                fat: round1((totalFat / totalGrams) * 100.0)
            )
        } else {
            per100g = NutritionPer100g(kcal: 0, protein: 0, carbs: 0, fat: 0)
        }

        let coverage = ingredientCount > 0 ? Int((Double(matchedCount) / Double(ingredientCount) * 100.0).rounded()) : 100

        return RecipeNutritionSummary(
            servings: currentServings,
            total: NutritionTotals(
                grams: Int(totalGrams.rounded()),
                kcal: Int(totalKcal.rounded()),
                protein: round1(totalProtein),
                carbs: round1(totalCarbs),
                fat: round1(totalFat)
            ),
            perServing: perServing,
            per100g: per100g,
            coverage: coverage,
            matchedCount: matchedCount,
            ingredientCount: ingredientCount,
            items: items
        )
    }

    private static func round1(_ value: Double) -> Double {
        (value * 10.0).rounded() / 10.0
    }

    // MARK: - Open Food Facts Live Search

    public static func searchOpenFoodFacts(
        query: String,
        session: URLSession = .shared
    ) async throws -> [NutritionEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }

        var components = URLComponents(string: "https://de.openfoodfacts.org/cgi/search.pl")!
        components.queryItems = [
            URLQueryItem(name: "search_terms", value: q),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: "8"),
            URLQueryItem(name: "fields", value: "product_name,brands,nutriments,code")
        ]
        guard let url = components.url else { return [] }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw NSError(domain: "OpenFoodFacts", code: status, userInfo: [
                NSLocalizedDescriptionKey: "Open Food Facts antwortete mit Status \(status)"
            ])
        }

        struct OFFResponse: Decodable {
            struct Product: Decodable {
                struct Nutriments: Decodable {
                    let energyKcal100g: Double?
                    let energyKcal: Double?
                    let proteins100g: Double?
                    let carbohydrates100g: Double?
                    let fat100g: Double?

                    enum CodingKeys: String, CodingKey {
                        case energyKcal100g = "energy-kcal_100g"
                        case energyKcal = "energy-kcal"
                        case proteins100g = "proteins_100g"
                        case carbohydrates100g = "carbohydrates_100g"
                        case fat100g = "fat_100g"
                    }
                }
                let productName: String?
                let brands: String?
                let code: String?
                let nutriments: Nutriments?

                enum CodingKeys: String, CodingKey {
                    case productName = "product_name"
                    case brands, code, nutriments
                }
            }
            let products: [Product]?
        }

        let decoded = try JSONDecoder().decode(OFFResponse.self, from: data)
        return (decoded.products ?? []).compactMap { p -> NutritionEntry? in
            guard let productName = p.productName, !productName.isEmpty,
                  let nut = p.nutriments,
                  let kcal = nut.energyKcal100g ?? nut.energyKcal else {
                return nil
            }
            let brandPrefix = p.brands?.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) }
            let displayName = (brandPrefix?.isEmpty == false) ? "\(productName) (\(brandPrefix!))" : productName
            return NutritionEntry(
                id: "off-\(p.code ?? UUID().uuidString)",
                name: displayName,
                aliases: [displayName.lowercased()],
                kcal: kcal.rounded(),
                protein: round1(nut.proteins100g ?? 0),
                carbs: round1(nut.carbohydrates100g ?? 0),
                fat: round1(nut.fat100g ?? 0),
                custom: true,
                source: "Open Food Facts"
            )
        }
    }
}
