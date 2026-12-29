import Foundation

/// Vier kuratierte Starter-Rezepte im authentischen Obsidian-Markdown-Format.
/// 1:1 identisch zu `src/data/sampleRecipes.js`.
public enum StarterRecipes {
    public struct SampleMarkdown: Sendable {
        public let fileName: String
        public let content: String
    }

    public static let markdownEntries: [SampleMarkdown] = [
        SampleMarkdown(
            fileName: "spaghetti-bolognese.md",
            content: """
---
title: Klassische Spaghetti Bolognese
categories:
  - Hauptgericht
  - Pasta
  - Italienisch
prep_time: 15 Min.
cook_time: 45 Min.
servings: 4
rating: 5
favorite: true
image: ./images/spaghetti-bolognese.jpg
source: Familienrezept
---

# Klassische Spaghetti Bolognese

## Zutaten
- 400 g Spaghetti
- 500 g Rinderhackfleisch
- 2 Zwiebeln, fein gewürfelt
- 2 Zehen Knoblauch, fein gehackt
- 2 Karotten, sehr fein gewürfelt
- 2 Stangen Staudensellerie, fein gewürfelt
- 2 EL Olivenöl
- 2 EL Tomatenmark
- 100 ml Rotwein
- 2 Dosen gehackte Tomaten (à 400 g)
- 150 ml Gemüsebrühe
- 60 g Parmesan, frisch gerieben
- 1 Bund Basilikum
- Salz und Pfeffer

## Zubereitung
1. Olivenöl in einem großen Topf bei mittlerer Hitze erwärmen. Zwiebeln, Karotten und Staudensellerie darin 6 Minuten glasig anschwitzen.
2. Knoblauch und Rinderhackfleisch dazugeben und bei hoher Hitze 5 Minuten krümelig anbraten, bis das Fleisch leicht bräunt.
3. Tomatenmark einrühren und 2 Minuten mitrösten. Mit Rotwein ablöschen und kurz einkochen lassen.
4. Gehackte Tomaten und Gemüsebrühe hinzufügen, mit Salz und Pfeffer würzen und zugedeckt bei schwacher Hitze 35 Minuten sanft köcheln lassen.
5. In der Zwischenzeit reichlich Salzwasser aufkochen und die Spaghetti nach Packungsanleitung 9 Minuten al dente garen.
6. Spaghetti abgießen, mit der Bolognese anrichten und mit frisch geriebenem Parmesan und Basilikumblättern servieren.

## Notizen
Je länger das Ragù köchelt, desto intensiver wird der Geschmack. Schmeckt am nächsten Tag fast noch besser!
"""
        ),
        SampleMarkdown(
            fileName: "thai-red-curry.md",
            content: """
---
title: Cremiges Thai Red Curry
categories:
  - Hauptgericht
  - Asiatisch
  - Schnell
prep_time: 15 Min.
cook_time: 20 Min.
servings: 4
rating: 5
favorite: true
image: ./images/thai-red-curry.jpg
source: Bangkok Street Kitchen
---

# Cremiges Thai Red Curry

## Zutaten
- 400 g Hähnchenbrustfilet, in Streifen
- 250 g Jasminreis
- 400 ml Kokosmilch
- 2 EL rote Currypaste
- 1 rote Paprika, in Streifen
- 1 gelbe Paprika, in Streifen
- 180 g Bambussprossen
- 150 g Zuckerschoten
- 1 EL Pflanzenöl
- 2 EL Fischsauce
- 1 TL brauner Zucker
- 1 Limette, Saft davon
- 1 Bund Thai-Basilikum

## Zubereitung
1. Jasminreis gründlich waschen und mit der 1,5-fachen Menge leicht gesalzenem Wasser aufkochen, dann zugedeckt 12 Minuten bei niedriger Hitze quellen lassen.
2. Öl in einem Wok oder einer großen Pfanne erhitzen. Rote Currypaste darin 2 Minuten duftend anrösten.
3. Mit der Hälfte der Kokosmilch ablöschen und glattrühren. Hähnchenbrustfilet zugeben und 5 Minuten sanft garen.
4. Restliche Kokosmilch, Paprikastreifen, Bambussprossen und Zuckerschoten einrühren und weitere 7 Minuten köcheln lassen, bis das Gemüse bissfest ist.
5. Mit Fischsauce, braunem Zucker und frischem Limettensaft abschmecken. Thai-Basilikum unterheben und heiß mit dem Jasminreis servieren.

## Notizen
Vegetarische Variante: Hähnchen einfach durch 400 g knusprig angebratenen Tofu und Fischsauce durch Sojasauce ersetzen.
"""
        ),
        SampleMarkdown(
            fileName: "kaiserschmarrn.md",
            content: """
---
title: Fluffiger Kaiserschmarrn mit Zwetschgenröster
categories:
  - Süßspeise
  - Österreichisch
  - Frühstück
prep_time: 10 Min.
cook_time: 15 Min.
servings: 2
rating: 5
favorite: false
image: ./images/kaiserschmarrn.jpg
source: Almhütten-Klassiker
---

# Fluffiger Kaiserschmarrn mit Zwetschgenröster

## Zutaten
- 4 Eier
- 150 g Weizenmehl
- 250 ml Vollmilch
- 30 g Zucker
- 40 g Butter
- 30 g Rosinen
- 20 g Puderzucker zum Bestäuben
- 150 g Zwetschgenröster
- 1 Prise Salz

## Zubereitung
1. Eier trennen. Eigelb mit Milch, Zucker, einer Prise Salz und dem gesiebten Mehl zu einem glatten Teig verrühren.
2. Eiweiß sehr steif schlagen und vorsichtig mit einem Teigschaber unter die Eigelbmasse heben, damit der Teig schön luftig bleibt.
3. Butter in einer großen ofenfesten Pfanne schmelzen lassen. Teig hineingießen, Rosinen darüberstreuen und bei mittlerer Hitze 4 Minuten goldbraun backen.
4. Den Fladen vierteln, vorsichtig wenden und weitere 3 Minuten von der zweiten Seite backen.
5. Mit zwei Gabeln in mundgerechte Stücke zerreißen, mit etwas Puderzucker bestreuen und 2 Minuten leicht karamellisieren lassen.
6. Auf vorgewärmten Tellern mit reichlich Puderzucker und warmem Zwetschgenröster servieren.

## Notizen
Die Rosinen können vorab 10 Minuten in etwas Apfelsaft oder Rum eingeweicht werden.
"""
        ),
        SampleMarkdown(
            fileName: "shakshuka.md",
            content: """
---
title: Würzige Pfannen-Shakshuka mit Feta
categories:
  - Frühstück
  - Vegetarisch
  - Schnell
prep_time: 10 Min.
cook_time: 20 Min.
servings: 2
rating: 4
favorite: true
image: ./images/shakshuka.jpg
source: Levante Küche
---

# Würzige Pfannen-Shakshuka mit Feta

## Zutaten
- 1 EL Olivenöl
- 1 Zwiebel, in feinen Ringen
- 1 rote Paprika, in Streifen
- 2 Zehen Knoblauch, gehackt
- 1 TL Kreuzkümmel
- 1 TL Paprikapulver
- 1 Dose gehackte Tomaten (400 g)
- 3 Eier
- 80 g Feta, zerbröckelt
- 1 Bund Petersilie
- 2 Scheiben Sauerteigbrot zum Dippen
- Salz und Pfeffer

## Zubereitung
1. Olivenöl in einer gusseisernen Pfanne erhitzen. Zwiebel und Paprika darin 6 Minuten weich dünsten.
2. Knoblauch, Kreuzkümmel und Paprikapulver hinzufügen und 1 Minute anrösten, bis die Gewürze duften.
3. Gehackte Tomaten angießen, mit Salz und Pfeffer würzen und die Sauce 8 Minuten leicht einkochen lassen.
4. Mit einem Löffel drei kleine Mulden in die Sauce drücken und je ein Ei hineingleiten lassen. Feta darum herum verteilen.
5. Pfanne mit einem Deckel schließen und die Eier 5 Minuten pochieren, bis das Eiweiß gestockt und das Eigelb noch herrlich cremig ist.
6. Mit frischer Petersilie bestreuen und direkt aus der Pfanne mit geröstetem Sauerteigbrot servieren.

## Notizen
Wer es schärfer mag, gibt noch eine halbe gehackte Chilischote oder etwas Harissa zur Tomatensauce.
"""
        )
    ]

    public static func loadAll() -> [Recipe] {
        markdownEntries.map { entry in
            ObsidianMarkdown.parseRecipe(entry.content, meta: .init(fileName: entry.fileName))
        }
    }
}
