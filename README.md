# Rezept-App

Eine eigenständige **Rezept-App (PWA)** für **iPhone, iPad und Mac**, die deine Rezepte als **Obsidian-kompatible Markdown-Dateien** speichert, Portionsgrößen dynamisch skaliert, Kalorien & Nährwerte automatisch nach Gewicht berechnet und beim Kochen den Ruhezustand des Geräts verhindert.

## Funktionen

- **Obsidian-iCloud-Sync**:
  - Verbindet sich auf dem Mac automatisch mit deinem Obsidian-Ordner (`60 🍳 Kochen`), überspringt MOC-/Index-Dateien und liefert eingebettete Fotos (`![[foto.jpg]]`) direkt aus.
  - Läuft über dein lokales WLAN nahtlos auch auf **iPhone & iPad** (inkl. Bonjour-Adresse `http://<Mac-Name>.local:5173`).
- **Geräte-Ansichten (Auto · iPhone · iPad · Desktop)**:
  - **iPhone (Küchenständer-Ansicht)**: Native Navigation, große Schritt-für-Schritt-Fokus-Ansicht, Bottom-Tabs und automatischer **Wake Lock**.
  - **iPad (Split-Screen)**: Rezeptliste links, Zutaten & Zubereitung rechts nebeneinander.
  - Automatische Erkennung oder manueller Umschalter in der Kopfzeile.
- **Portions-Skalierung & Kalorienrechner**:
  - Portions-Stepper (`−` / `+`) und Schnellfaktoren (`½×` bis `3×`).
  - Eingebaute deutsche Nährwertdatenbank + **Open Food Facts** Live-Suche: berechnet live **kcal / Portion**, **Gesamtgewicht (g)**, **kcal / 100 g** und Makronährstoffe.
- **Kochmodus mit Screen Wake Lock & anklickbaren Timern**:
  - Verhindert den Ruhezustand über die native **Screen Wake Lock API**.
  - Zeitangaben in der Zubereitung werden automatisch zu anklickbaren Countdown-Timern.

## Lokal auf dem Mac starten

Keine externen Pakete (`npm install` nicht nötig):

```bash
npm run dev
```

Im Terminal werden sowohl die lokale Adresse (`http://localhost:5173`) als auch die **WLAN- und Bonjour-Adressen (`.local`) für iPhone & iPad** angezeigt.

### Bestehende Obsidian-Rezepte formatieren

```bash
# Erst unverbindlich prüfen (ändert nichts):
npm run format-vault

# Mit automatischem Backup anwenden:
npm run format-vault -- --apply
```

## Tests ausführen

```bash
npm test
```
