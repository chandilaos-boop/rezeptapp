# PaprikaNote

Eine **Paprika-inspirierte Rezept-App (PWA)**, die deine Rezepte als **Obsidian-kompatible Markdown-Dateien** speichert, Portionsgrößen dynamisch skaliert, Kalorien & Nährwerte automatisch nach Gewicht berechnet und beim Kochen den Ruhezustand des Geräts verhindert.

## Funktionen

- **Obsidian-Markdown-Format**: Jedes Rezept ist eine saubere `.md`-Datei mit YAML-Frontmatter (`title`, `categories`, `prep_time`, `cook_time`, `servings`, `rating`, `source`, `image`).
  - **Desktop (Chrome/Edge/Brave)**: Verbinde deinen Obsidian-Vault-Ordner direkt über die *File System Access API* – Änderungen werden direkt als `.md` auf die Festplatte geschrieben.
  - **iPad / iPhone / Safari / Firefox**: `.md`-Dateien importieren & exportieren, automatisch offline im Browser gespeichert.
- **Paprika-Oberfläche & Portions-Skalierung**:
  - Zweispaltige Ansicht (Zutaten links, Zubereitung rechts)
  - Portions-Stepper (`−` / `+`) und Schnellfaktoren (`½×`, `1×`, `1,5×`, `2×`, `3×`) mit sauberen Bruchdarstellungen (`½`, `¼`, `1 ½`)
  - Zutaten abhaken & aktiven Zubereitungsschritt hervorheben
- **Automatische Kalorien- & Nährwertberechnung**:
  - Kuratierte deutsche Basis-Datenbank (inkl. Stückgewichten für Eier, Zwiebeln, Knoblauchzehen, Dosen etc.)
  - Berechnet **kcal pro Portion**, **Gesamtgewicht (g)**, **kcal pro 100 g** sowie **Eiweiß, Kohlenhydrate & Fett** – aktualisiert sich live beim Skalieren
  - **Open Food Facts Live-Suche** & eigene lokale Zutaten-Datenbank
- **Kochmodus mit Screen Wake Lock & anklickbaren Timern**:
  - Verhindert den Ruhezustand über die native **Screen Wake Lock API** (inkl. automatischer Reaktivierung nach Tab-Wechsel)
  - Zeitangaben im Rezepttext (z. B. *„35 Minuten“*, *„10–15 Min.“*) werden automatisch als anklickbare Timer-Buttons dargestellt – mehrere parallele Timer mit Signalton
- **Rezept-Editor & URL-Importer**:
  - Rezepte erstellen, bearbeiten oder per URL (Schema.org `application/ld+json`) bzw. Markdown/HTML einfügen

## Lokal starten

Es werden **keine externen npm-Pakete** benötigt (reines ES-Module-Frontend + Node.js-Dev-Server):

```bash
npm run dev
```

Danach im Browser unter `http://localhost:5173` öffnen. Über das Browser-Menü („Zum Home-Bildschirm hinzufügen“ / „App installieren“) lässt sich PaprikaNote als **PWA** installieren.

## Tests ausführen

```bash
npm test
```

## Obsidian-Rezeptformat (Beispiel)

```markdown
---
title: Klassische Spaghetti Bolognese
categories:
  - Hauptgericht
  - Pasta
prep_time: 15 Min.
cook_time: 45 Min.
servings: 4
rating: 5
favorite: true
---

# Klassische Spaghetti Bolognese

## Zutaten
- 400 g Spaghetti
- 500 g Rinderhackfleisch
- 2 Zwiebeln, fein gewürfelt

## Zubereitung
1. Zwiebeln 6 Minuten glasig anschwitzen.
2. Hackfleisch 5 Minuten anbraten.
```
