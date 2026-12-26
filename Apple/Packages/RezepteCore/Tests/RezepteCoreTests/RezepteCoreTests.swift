import XCTest
@testable import RezepteCore

final class RezepteCoreTests: XCTestCase {
    func testObsidianMarkdownParserAndSerializerRoundTrip() {
        let sample = StarterRecipes.markdownEntries[0]
        let parsed = ObsidianMarkdown.parseRecipe(sample.content, meta: .init(fileName: sample.fileName))

        XCTAssertEqual(parsed.title, "Klassische Spaghetti Bolognese")
        XCTAssertEqual(parsed.servings, 4)
        XCTAssertEqual(parsed.rating, 5)
        XCTAssertEqual(parsed.favorite, true)
        XCTAssertEqual(parsed.categories, ["Hauptgericht", "Pasta", "Italienisch"])
        XCTAssertGreaterThanOrEqual(parsed.ingredients.count, 10)
        XCTAssertEqual(parsed.directions.count, 6)

        let md = ObsidianMarkdown.serializeRecipe(parsed)
        let reparsed = ObsidianMarkdown.parseRecipe(md, meta: .init(fileName: parsed.fileName))
        XCTAssertEqual(reparsed.title, parsed.title)
        XCTAssertEqual(reparsed.servings, parsed.servings)
        XCTAssertEqual(reparsed.ingredients.count, parsed.ingredients.count)
        XCTAssertEqual(reparsed.directions.count, parsed.directions.count)
    }

    func testIngredientParserAndPortionScaling() {
        let spaghetti = IngredientScaler.parseIngredientLine("400 g Spaghetti")
        XCTAssertEqual(spaghetti.amount, 400)
        XCTAssertEqual(spaghetti.unit, "g")
        XCTAssertEqual(spaghetti.name, "Spaghetti")

        let scaledHalf = IngredientScaler.scaleIngredient(spaghetti, factor: 0.5)
        XCTAssertEqual(scaledHalf.displayAmount, "200")

        let oil = IngredientScaler.parseIngredientLine("1 EL Olivenöl")
        let oilHalf = IngredientScaler.scaleIngredient(oil, factor: 0.5)
        XCTAssertEqual(oilHalf.displayAmount, "½")

        let range = IngredientScaler.parseIngredientLine("2-3 EL Tomatenmark")
        let rangeDouble = IngredientScaler.scaleIngredient(range, factor: 2)
        XCTAssertEqual(rangeDouble.displayAmount, "4–6")
    }

    func testCalorieAndWeightCalculationScalesAccurately() {
        let recipe = ObsidianMarkdown.parseRecipe(StarterRecipes.markdownEntries[0].content)
        let nut4 = NutritionCalculator.calculate(recipe: recipe, targetServings: 4)
        let nut8 = NutritionCalculator.calculate(recipe: recipe, targetServings: 8)

        XCTAssertGreaterThan(nut4.total.grams, 1500)
        XCTAssertTrue(nut4.perServing.kcal > 400 && nut4.perServing.kcal < 1200)
        XCTAssertEqual(nut4.coverage, 100)

        XCTAssertLessThanOrEqual(abs(nut8.total.kcal - nut4.total.kcal * 2), 2)
        XCTAssertLessThanOrEqual(abs(nut8.perServing.kcal - nut4.perServing.kcal), 2)
        XCTAssertLessThanOrEqual(abs(nut8.per100g.kcal - nut4.per100g.kcal), 1)
    }

    func testTimerExtractionFromGermanInstructions() {
        let segs = StepTimerParser.tokenizeStepTimers("Zwiebeln 6 Minuten dünsten, dann 10-15 Min. köcheln und 1 Stunde ruhen lassen.")
        let timers = segs.compactMap { seg -> Int? in
            if case .timer(_, let sec) = seg { return sec }
            return nil
        }
        XCTAssertEqual(timers, [360, 900, 3600])
        XCTAssertEqual(StepTimerParser.formatTimerSeconds(3661), "1:01:01")
        XCTAssertEqual(StepTimerParser.formatTimerSeconds(125), "02:05")
    }

    func testSchemaOrgJSONLDHTMLRecipeImport() throws {
        let html = """
        <html><head>
          <script type="application/ld+json">
          {
            "@context": "https://schema.org",
            "@type": "Recipe",
            "name": "Schnelle Tomatensuppe",
            "prepTime": "PT10M",
            "cookTime": "PT20M",
            "recipeYield": "4 Portionen",
            "recipeCategory": ["Suppe", "Vegetarisch"],
            "recipeIngredient": ["800 g gehackte Tomaten", "1 Zwiebel", "2 EL Olivenöl"],
            "recipeInstructions": [
              {"@type": "HowToStep", "text": "Zwiebel 5 Minuten anbraten."},
              {"@type": "HowToStep", "text": "Tomaten zugeben und 15 Minuten köcheln."}
            ]
          }
          </script>
        </head></html>
        """
        let imported = try RecipeImporter.parseRecipeFromHTML(html, sourceURL: "https://example.com/suppe")
        XCTAssertEqual(imported.title, "Schnelle Tomatensuppe")
        XCTAssertEqual(imported.servings, 4)
        XCTAssertEqual(imported.prepTime, "10 Min.")
        XCTAssertEqual(imported.cookTime, "20 Min.")
        XCTAssertEqual(imported.ingredients.count, 3)
        XCTAssertEqual(imported.directions.count, 2)
    }

    func testObsidianMOCSkippingWikilinksAndEmbeddedImage() {
        XCTAssertTrue(ObsidianMarkdown.isNonRecipeNote(fileName: "00 Kochen & Rezepte MOC.md", content: "# Kochen MOC\n- [[Pasta]]"))
        XCTAssertFalse(ObsidianMarkdown.isNonRecipeNote(fileName: "Pasta Carbonara.md", content: "## Zutaten\n- 400 g Spaghetti"))

        let realObsidianNote = """
---
kategorie: ["[[Pasta]]", Italienisch]
portionen: 2 Portionen
kochzeit: 20 Min.
---
# Pasta Carbonara
![[carbonara-foto.jpg|400]]

## Zutaten
- 250 g [[Spaghetti]]
- 2 Eier
- 80 g [[Parmesan|Parmigiano-Reggiano]]

## Zubereitung
1. Nudeln 9 Minuten kochen.
"""

        let parsed = ObsidianMarkdown.parseRecipe(realObsidianNote, meta: .init(fileName: "Pasta Carbonara.md"))
        XCTAssertEqual(parsed.title, "Pasta Carbonara")
        XCTAssertEqual(parsed.servings, 2)
        XCTAssertEqual(parsed.image, "carbonara-foto.jpg")
        XCTAssertEqual(parsed.categories, ["Pasta", "Italienisch"])
        XCTAssertEqual(parsed.ingredients[0], "250 g Spaghetti")
        XCTAssertEqual(parsed.ingredients[2], "80 g Parmigiano-Reggiano")
    }

    func testGitHubTwoWaySyncFetchSaveAndDelete() async throws {
        let sampleMd = """
---
title: Kürbissuppe 🎃
tags: [kochen, rezepte, suppe]
servings: 4
---

# Kürbissuppe 🎃

![[Bilder/kuerbissuppe.webp]]

## Zutaten
- 800 g Hokkaido-Kürbis
- 1 Zwiebel

## Zubereitung
1. Kürbis würfeln und 20 Minuten kochen.
"""
        XCTAssertEqual(GitHubSyncClient.decodeUTF8Base64(GitHubSyncClient.encodeUTF8Base64(sampleMd)), sampleMd)

        let transport = MockHTTPTransport { req in
            let url = req.url?.absoluteString ?? ""
            let method = req.httpMethod ?? "GET"
            if url.contains("/git/trees/") {
                let json: [String: Any] = [
                    "tree": [
                        ["path": "Kürbissuppe.md", "type": "blob", "sha": "sha-md-1"],
                        ["path": "Bilder/kuerbissuppe.webp", "type": "blob", "sha": "sha-img-1"],
                        ["path": "_backup_rezepte/alt.md", "type": "blob", "sha": "sha-skip"]
                    ]
                ]
                return HTTPResponseData(statusCode: 200, data: try JSONSerialization.data(withJSONObject: json))
            }
            if url.hasSuffix("/git/blobs/sha-md-1") {
                let json = ["content": GitHubSyncClient.encodeUTF8Base64(sampleMd)]
                return HTTPResponseData(statusCode: 200, data: try JSONSerialization.data(withJSONObject: json))
            }
            if url.hasSuffix("/git/blobs/sha-img-1") {
                let json = ["content": "UklGRg=="]
                return HTTPResponseData(statusCode: 200, data: try JSONSerialization.data(withJSONObject: json))
            }
            if method == "PUT" {
                let json: [String: Any] = ["content": ["sha": "sha-md-2"]]
                return HTTPResponseData(statusCode: 200, data: try JSONSerialization.data(withJSONObject: json))
            }
            if method == "DELETE" {
                return HTTPResponseData(statusCode: 200, data: Data("{}".utf8))
            }
            return HTTPResponseData(statusCode: 404, data: Data())
        }

        let client = GitHubSyncClient(transport: transport)
        let cfg = GitHubSyncConfig(owner: "example", repo: "rezepte-vault", branch: "main", basePath: "", token: "test_token")
        let recipes = try await client.fetchRecipes(cfg: cfg)

        XCTAssertEqual(recipes.count, 1)
        XCTAssertEqual(recipes[0].title, "Kürbissuppe 🎃")
        XCTAssertEqual(recipes[0].rawImage, "Bilder/kuerbissuppe.webp")
        XCTAssertEqual(recipes[0].image, "data:image/webp;base64,UklGRg==")

        var modified = recipes[0]
        modified.servings = 6
        let saved = try await client.saveRecipe(cfg: cfg, recipe: modified)
        XCTAssertEqual(saved.githubSha, "sha-md-2")

        let deleted = try await client.deleteRecipe(cfg: cfg, recipe: saved)
        XCTAssertTrue(deleted)
    }

    func testTodoistAPIV1ProjectsAndSendIngredients() async throws {
        let transport = MockHTTPTransport { req in
            let url = req.url?.absoluteString ?? ""
            if url.hasSuffix("/projects") {
                let json: [String: Any] = [
                    "results": [
                        ["id": "p1", "name": "Einkauf"],
                        ["id": "p2", "name": "Inbox"]
                    ]
                ]
                return HTTPResponseData(statusCode: 200, data: try JSONSerialization.data(withJSONObject: json))
            }
            if url.hasSuffix("/tasks"), req.httpMethod == "POST" {
                return HTTPResponseData(statusCode: 200, data: Data(#"{"id":"t-1"}"#.utf8))
            }
            return HTTPResponseData(statusCode: 404, data: Data())
        }

        let client = TodoistClient(transport: transport)
        let projects = try await client.fetchProjects(token: "test_tok")
        XCTAssertEqual(projects.count, 2)
        XCTAssertEqual(projects[0].name, "Einkauf")

        let result = try await client.sendIngredients(
            config: TodoistConfig(token: "test_tok", projectId: "p1", projectName: "Einkauf"),
            items: ["400 g Spaghetti", "2 EL Olivenöl"],
            recipeTitle: "Spaghetti Bolognese"
        )
        XCTAssertEqual(result.created, 2)
        XCTAssertEqual(result.failed, 0)
    }

    func testObsidianFolderRepositoryRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("rezepte-vault-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let repo = ObsidianFolderRepository()
        let recipe = StarterRecipes.loadAll()[0]
        try repo.saveRecipe(recipe, to: tmpDir)

        // Write a MOC note that must be skipped
        try "# 00 Kochen MOC\n- [[Pasta]]".write(
            to: tmpDir.appendingPathComponent("00 Kochen MOC.md"),
            atomically: true,
            encoding: .utf8
        )

        let loaded = try repo.loadRecipes(from: tmpDir)
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].title, recipe.title)

        try repo.deleteRecipe(loaded[0], from: tmpDir)
        let afterDelete = try repo.loadRecipes(from: tmpDir)
        XCTAssertTrue(afterDelete.isEmpty)
    }
}

private final class MockHTTPTransport: HTTPTransport, @unchecked Sendable {
    let handler: (URLRequest) throws -> HTTPResponseData

    init(handler: @escaping (URLRequest) throws -> HTTPResponseData) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> HTTPResponseData {
        try handler(request)
    }
}
