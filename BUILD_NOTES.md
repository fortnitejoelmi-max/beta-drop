# BetaDrop — Build Notes

Version 1.0.0 · Bundle ID `dev.betadrop.app` · iOS 26.0 · Swift 5
Project: `BetaDrop.xcodeproj`, scheme `BetaDrop`, app folder `BetaDrop/`
Komplett neues Projekt (kein Code der früheren Beta-Radar-App übernommen).
Struktur: PBXFileSystemSynchronizedRootGroup (objectVersion 77) — neue .swift-Dateien
in `BetaDrop/` werden automatisch aufgenommen.

## File list

| File | Purpose |
| --- | --- |
| `BetaDrop/BetaDropApp.swift` | @main entry; CatalogStore, FavoritesStore, LiveChecker als EnvironmentObjects; Dark erzwungen |
| `BetaDrop/ContentView.swift` | 5-Tab TabView (Entdecken / Live / Kategorien / Suche / Gemerkt), -QAStartTab, QA-Badge (nur QA-Config) |
| `BetaDrop/Models.swift` | BetaStatus (unknown/open/full/closed), LiveStatus/LiveResult, BetaEntry, LaunchArgs (-UITestMode, -QAStartTab, -QAOpenCode), CategoryStyle-Icons |
| `BetaDrop/CatalogStore.swift` | Lädt catalog.json per JSONSerialization im Hintergrund, baut Indizes (Top, Offen, Kategorien, byCode, Search-Haystacks), tokenbasierte AND-Suche (Limit 400) |
| `BetaDrop/FavoritesStore.swift` | Merkliste in UserDefaults `betadrop.favorites.v1`; -UITestMode: In-Memory-Seeds (WhatsApp/Grok/Telegram-Codes), kein Persistieren |
| `BetaDrop/LiveChecker.swift` | Lädt die echte TestFlight-Join-Seite (Safari-UA, 20 s Timeout) und parst Marker: "This beta is full" → voll; "isn't accepting any new testers" u. a. → geschlossen; "View in TestFlight"/"Start Testing"/"Step 1" u. a. → offen; HTTP 404 → geschlossen; sonst Fehler/Unbekannt. Check-all sequenziell (150 ms Abstand), Fortschritt + Abbrechen |
| `BetaDrop/Glass.swift` | DropPalette (Indigo/Cyan/Violett), AppBackdrop (schwarz + Glow-Kreise), glassCard/glassPill (echtes `.glassEffect`), StatusBadge/LiveBadge (getöntes Glas), BetaTile (Buchstaben-Gradient), BetaRow, TopBetaCard, SectionTitle, EmptyStateView |
| `BetaDrop/HomeView.swift` | Statistik-Glaskarte, Top-Betas (horizontal), KI- + Game-Vorschau, "Gerade offen"; -QAOpenCode öffnet Detail per navigationDestination |
| `BetaDrop/LiveView.swift` | Watchlist = Top-Betas ∪ Favoriten; "Alle live prüfen" mit Fortschritt; Einzel-Refresh pro Zeile; Zeitstempel |
| `BetaDrop/CategoriesView.swift` | Kategorien mit Zählern → BetaListView |
| `BetaDrop/SearchView.swift` | Glass-Suchfeld (@FocusState), Kategorie-Chips, Schnellzugriff-Chips, Ergebnisliste (max. 400 + Hinweis), Keyboard: scrollDismissesKeyboard + Tap-außerhalb (onTapGesture setzt Focus zurück) — kein Fertig-Button |
| `BetaDrop/FavoritesView.swift` | Gemerkte Betas, Leerzustand, Entfernen per Kontextmenü |
| `BetaDrop/DetailView.swift` | Kopfkarte, Daten-Status (ehrlicher Text), Live-Karte mit Prüf-Button, Beschreibung, Join-Button (glassProminent), Merken-Button, Stern in der Toolbar |
| `BetaDrop/BetaListView.swift` | Generische Lazy-Liste (Kategorien, "Gerade offen") mit Live-Badges |
| `BetaDrop/catalog.json` | 10.247 Einträge, Spalten als Zeilen-Arrays [name, developer, code, category, statusCode, topFlag, desc]; erzeugt von `build_catalog.py` aus der Recherche-Datenbasis (43.661 Roh-Einträge; entfernt/geschlossen/namenlos verworfen, Kuratierte vollständig behalten) |
| `BetaDrop/LaunchScreen.storyboard` | Schwarzer Launch Screen |
| `BetaDrop/Assets.xcassets` | AppIcon (1024 PNG: leuchtender Tropfen Cyan→Violett auf dunklem Glas), AccentColor #4DA3FF |
| `ci/make_icon.py` + `ci/AppIcon-1024.png.b64` | Icon-Quelle + Base64-Kopie für den Push (Connector kann keine Binärdateien pushen); CI dekodiert vor dem Build |

## Build configurations & signing

- Debug / QA: `CODE_SIGN_STYLE = Automatic` (Simulator)
- QA: Compilation Condition `QA` (nur rotes QA-Badge-Overlay)
- Release: `CODE_SIGNING_ALLOWED = NO`, manuell — unsignierte IPA wie bei früheren Projekten
- Portrait only, Dark Appearance erzwungen (INFOPLIST_KEY_UIUserInterfaceStyle = Dark), Display Name "BetaDrop"

## QA hooks

- `-UITestMode` — Favoriten-Seeds in Memory (echte Katalog-Codes), kein Persistieren
- `-QAStartTab <0..4>` — Tab vorauswählen (0 Entdecken, 1 Live, 2 Kategorien, 3 Suche, 4 Gemerkt)
- `-QAOpenCode <code>` — Detailansicht dieser Beta nach Katalog-Load öffnen (für Detail-Screenshot)
- QA-Workflow: Screenshots home-fresh (ohne Args), entdecken, live, kategorien, suche, gemerkt (leer im Release / mit Seeds in UITestMode), detail (WhatsApp)

## Daten-Ehrlichkeit

- Status-Badges zeigen den Daten-Stand (Quellen: fmz200-DB, pluwen, WABetaInfo u. a., Stand 2026-12-20) und sind als solcher beschriftet; der echte aktuelle Stand kommt nur aus dem Live-Check.
- Google-Gemini-Link (`MDJqTb9W`) ist als Top-Beta mit Status "Unbekannt" enthalten (Zuordnung aus Kanal-Post, nicht gegenverifiziert) — Badge lügt nichts vor.
- ChatGPT/Claude haben keine öffentlichen TestFlight-Links und sind nicht im Katalog (statt geraten).

## Stand / Blocker (2026-12-20)

- Gesamter Quellstand liegt lokal fertig vor.
- GitHub-Route blockiert: Die Muse-GitHub-App kann keine Repositories erstellen
  (403 "Resource not accessible by integration") und aktuell auch keine Dateiinhalte
  schreiben (push_files → git/trees 403; create_or_update_file → contents 403;
  getestet auf joe-design9/playtest-vault und joe-design9/pppp). Branch-Erstellung
  funktioniert. Dadurch konnte weder das Repo `beta-drop` angelegt noch ein
  Actions-Lauf gestartet werden → Actions-Minuten-Frage (Stand 2026-12-13: erschöpft)
  ist weiterhin ungeprüft, QA-Screenshots und IPA stehen aus.
- Zum Entsperren nötig (durch den Nutzer): Repo `beta-drop` unter joe-design9 anlegen und
  der Muse-GitHub-App in den Installations-Einstellungen "Contents: Read and write"
  für das Repo geben. Danach: Snapshot-Push (alle Dateien außer der Icon-PNG, die als
  Base64 mitkommt), QA-Workflow + IPA-Workflow laufen auf Push zu main.
- Probe-Branches `ci-probe` in playtest-vault und pppp wurden angelegt (leer, ohne
  Workflow-Datei, da der Push blockiert war) und können gelöscht werden.

## Transport-Workaround (2026-12-20, Push auf fortnitejoelmi-max/beta-drop)

- `push_files` (Git-Trees-API) liefert auf der neuen Installation weiterhin
  403 "Resource not accessible by integration"; die Contents-API
  (`create_or_update_file`) funktioniert dagegen verifiziert.
- Deshalb: Dateien einzeln per Contents-API gepusht. `catalog.json` (1,9 MB)
  überschreitet das 1-MB-Limit der Contents-API und die CLI-Argumentgrenze
  (~128 KB pro Argument); sie liegt im Repo als 32 Teile à 60.000 Byte unter
  `ci/catalog-parts/catalog-00.json` … `catalog-33.json` (34 Teile à ≤58.000 Byte,
  an UTF-8-Zeichengrenzen geschnitten), die Icon-Base64
  (236 KB) als 4 Teile unter `ci/icon-parts/icon-00.b64` … `icon-03.b64`.
  Beide Workflows setzen die Dateien vor dem Build per `cat` byte-identisch
  wieder zusammen (SHA-256-Abgleich lokal verifiziert:
  catalog.json c069cc45c1c0accf31a5ccad63880b07e5ef159c487c00adcc08883bcd0df852,
  AppIcon-1024.png.b64 b07be2e2721b76d1d4406f5e95da3cd61023a413d96536f27672660358f7b819).
- Die Icon-PNG wird wie geplant in CI aus `ci/AppIcon-1024.png.b64` restauriert.
