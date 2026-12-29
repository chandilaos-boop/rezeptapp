# Rezepte – Native Apple-App (macOS, iOS & iPadOS)

Native SwiftUI-Multiplatform-App für **Mac**, **iPhone** und **iPad** auf Basis einer gemeinsamen Swift-Architektur (`RezepteCore` + `RezepteApp`). Sie nutzt dasselbe Datenmodell, dieselbe Obsidian-Markdown-Syntax, dieselbe Nährwertdatenbank und dieselben Sync-/API-Endpunkte wie die bestehende Web-App.

## Architektur

- **`Apple/Packages/RezepteCore/`** – Plattformunabhängiges Swift-Package mit Unit-Tests:
  - `ObsidianMarkdown`: YAML-Frontmatter & Markdown Parser/Serializer (inkl. `[[Wikilinks]]`, `![[Foto]]`, MOC-Filter, Tabellen-Zutaten)
  - `IngredientScaler`: Deutscher/Englischer Zutaten-Parser, Portions-Skalierung und Bruch-Formatierung (`¼`, `½`, `¾`, `⅓`, `⅔`)
  - `NutritionDatabase` & `NutritionCalculator`: 74 eingebaute deutsche Lebensmittel + eigene Einträge + **Open Food Facts** Live-Suche
  - `StepTimerParser`: Automatische Erkennung von Zeitangaben im Zubereitungstext
  - `RecipeImporter`: Import aus Website-URLs (Schema.org JSON-LD) sowie HTML/Markdown-Text
  - `ObsidianFolderRepository`: Direktes Lesen/Schreiben eines lokalen oder iCloud-Obsidian-Ordners inkl. Bild-Auflösung
  - `LocalServerClient`: Kompatibel mit dem unveränderten lokalen Node-Server (`server.mjs`, `/api/vault/*`)
  - `GitHubSyncClient`: Zwei-Wege-Sync über die GitHub REST API (inkl. lokalem Bild-Cache nach Git-SHA)
  - `TodoistClient`: Todoist API v1 Export skalierter fehlender Zutaten
- **`Apple/RezepteApp/`** – Gemeinsame SwiftUI-Multiplatform-App (`iOS 17+` / `iPadOS 17+` / `macOS 14+`):
  - **macOS & iPadOS**: `NavigationSplitView` mit Rezept-Sidebar, Kategorie-Filtern, Suche, Vollbild-Kochmodus, Portions-Skalierer, Nährwert-Aufschlüsselung, anklickbaren Inline-Timern und schwebendem Timer-Dock.
  - **iPhone (kompakte Breite)**: Dedizierte Küchenständer-Ansicht mit Rezeptkarten-Liste, Bottom-Tab-Bar (**Zutaten · Kochen · Kalorien · Obsidian**) und großem Schritt-für-Schritt-Fokusmodus.
  - **Nativer Wake Lock**: Verhindert den Ruhezustand über `UIApplication.isIdleTimerDisabled` (iOS/iPadOS) bzw. `IOPMAssertionCreateWithName` (macOS).
  - **Sicherheit**: GitHub- und Todoist-Tokens werden ausschließlich lokal im **Apple Keychain** gespeichert; im Repository liegen keinerlei Secrets.

## Lokal bauen & testen (ohne Signing-Zertifikat)

### 1. Core-Unit-Tests ausführen

```bash
swift test --package-path Apple/Packages/RezepteCore
```

### 2. macOS-App bauen

```bash
xcodebuild \
  -project Apple/Rezepte.xcodeproj \
  -scheme Rezepte \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

### 3. iOS- & iPadOS-Simulator bauen

```bash
xcodebuild \
  -project Apple/Rezepte.xcodeproj \
  -scheme Rezepte \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Für ein konkretes Simulator-Gerät (z. B. iPhone oder iPad) kann alternativ `-destination 'platform=iOS Simulator,name=iPhone 16'` bzw. `-destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M4)'` angegeben werden.

### 4. Xcode-Projekt optional neu generieren

Das Xcode-Projekt (`Apple/Rezepte.xcodeproj`) ist bereits eingecheckt und direkt in Xcode öffenbar. Bei Änderungen an `Apple/project.yml`:

```bash
xcodegen generate --spec Apple/project.yml
```
