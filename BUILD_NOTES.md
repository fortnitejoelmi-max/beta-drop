# BetaDrop — Build Notes

Version 1.1.0 · Bundle ID `dev.betadrop.app` · iOS 26.0 · Swift 5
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
| `BetaDrop/LiveChecker.swift` | Lädt die echte TestFlight-Join-Seite (Safari-UA, 20 s Timeout) und parst Marker: "This beta is full" → voll; "isn't accepting any new testers" u. a. → geschlossen; "View in TestFlight"/"Start Testing"/"Step 1" u. a. → offen; HTTP 404 → geschlossen; sonst Fehler/Unbekannt. Ergebnisse werden persistiert (Status + Zeitpunkt pro Code, UserDefaults `betadrop.liveResults.v1`) und beim nächsten Start wieder angezeigt. Check-all sequenziell mit Fortschritt + Abbrechen; ab 5 Fehlern in Folge gilt Apple als drosselnd (`throttleSuspected`, längere Pausen + Warnhinweis in der UI). Dieselbe Seiten-Abfrage liefert die Icon-URL an den IconStore |
| `BetaDrop/IconStore.swift` | Lädt die echten App-Icons von der TestFlight-Join-Seite (`og:image`, nur mzstatic-CDN zählt als echtes Icon; Apples generisches TestFlight-Platzhalterbild wird verworfen). 512×512-Rendition, Disk-Cache unter Caches/BetaDropIcons (Schlüssel = Join-Code), URL-Index + Fehlversuche in UserDefaults (Retry erst nach 24 h), max. 4 parallele Ladevorgänge. `BetaIconView` zeigt das echte Icon im iOS-Rundungsstil, sonst die bisherige Buchstaben-Kachel als ehrlichen Fallback |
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

## 1.1.0 (2026-12-20) — Echte App-Icons + Ein-Klick-Live-Prüfung

- **App-Icons:** Jede Beta zeigt ihr echtes Icon von ihrer TestFlight-Seite (Listen, Top-Beta-Karten, Detailansicht groß). Top-Betas werden beim Öffnen des Entdecken-Screens automatisch vorab geladen. Disk-Cache, damit Icons Neustarts überleben. Kein ladbares Icon → bisherige Glas-Kachel mit Initial (kein Fake-Icon; Apples generisches Platzhalterbild wird nicht als Icon akzeptiert).
- **Ein-Klick-Live-Prüfung:** Prominenter Button „Alle live prüfen" im Live-Tracker und auf dem Entdecken-Screen (dort für Top-Betas + komplette Merkliste + sichtbare Listen), zusätzlich in gefilterten Listen (BetaListView) und über Suchergebnissen. Fortschrittsanzeige „x / y geprüft" mit Abbrechen; Badges aktualisieren sich live pro Ergebnis. Ergebnisse persistiert (letzter Prüfzeitpunkt pro Eintrag sichtbar). Prüfung läuft sequenziell in kleinen Schritten; bei vielen Fehlern in Folge erscheint ein Drosselungs-Hinweis statt Fake-Status.
- **Verifiziert:** IPA `BetaDrop-1.1.0.ipa` (1.718.912 Byte) aus dem builds-Branch: Bundle `dev.betadrop.app`, Version 1.1.0, MinOS 26.0, catalog.json byte-identisch (SHA-256 c069cc45…). QA-Lauf 50689032811: Icons in den Screenshots sichtbar (Brave in Top-Karten; Brave/Microsoft Authenticator/Microsoft Defender im Live-Tracker; Telegram in der Merkliste). WhatsApp-Detail zeigt den Fallback, weil die WhatsApp-Join-Seite aktuell HTTP 404 liefert (per curl gegengeprüft) – es gibt dort schlicht kein Icon zu laden. Der als „unverifiziert" bekannte Gemini-Code zeigt das Icon der App, die Apple hinter dem Link tatsächlich serviert (ein Spiel) – die App zeigt ehrlich das Seiten-Icon, der Katalog-Eintrag bleibt der bekannte Daten-Vorbehalt.
- Ein Screenshot mitten in einer laufenden Sammelprüfung ist mit dem festen QA-Ablauf (keine Taps) nicht erzeugbar; Fortschritts-UI ist im Code vorhanden und der Button in zwei Screenshots sichtbar.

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

## 1.2.0 (2026-12-21) — Performance ("läuft wie Butter") + Icon-Abdeckung

Von Joel beauftragte Fix-Runde mit genau zwei Punkten. Code ist vollständig
fertig und auf `main` gepusht (Commits 96c3f01 Versions-Bump, 179dbe3
IconStore-Umbau). **IPA + QA-Screenshots stehen noch aus: GitHubs
macOS-arm64-Runner waren am 21.12. abends für diesen Account nicht
verfügbar** — fünf Build-IPA-Läufe (#15–#19) und die QA-Läufe starben
allesamt in der Warteschlange mit "The job was not acquired by Runner of
type hosted even after multiple attempts" + "Internal server error"
(GitHub-Plattform/Kapazität, kein Code-Fehler; drei Trigger-Versuche
zwischen 19:39 und 20:53 Uhr). Sobald ein Runner frei wird, reicht ein
erneuter Push von `qa-trigger.txt` (startet IPA-Build + QA); danach IPA
von Branch `builds` und Screenshots von Branch `qa-shots` holen und wie
bei 1.1.0 verifizieren (Bundle, Version, Katalog-Hash, Größe).

### Performance — Icon-Pipeline neu (IconStore.swift)

- **Kein globales @Published-Bildwörterbuch mehr.** `IconStore` ist kein
  ObservableObject mehr; jede Zeile hält ihr Icon in eigenem `@State`
  (`BetaIconView`). Ein fertig geladenes Icon rendert nur noch seine
  Zeile neu, nicht die ganze Liste.
- **Alle Disk-/Netzwerk-Arbeit läuft in Hintergrund-Tasks.** Auf dem
  aufrufenden Thread passiert nur noch der speicherinterne Cache-Lookup.
  Gleichzeitige Anfragen für denselben Code teilen sich einen Ladevorgang
  (Continuation-Coalescing), weiterhin max. 4 parallele Ladevorgänge.
- **Downsampling beim Dekodieren:** ImageIO-Thumbnail mit max. 216 px
  (deckt 46/54/68 pt bei @3x) — das 512×512-Original wird nie vollständig
  dekodiert; auch der Disk-Cache speichert nur noch die verkleinerte
  PNG-Rendition. Speicher-Cache ist ein NSCache mit 24-MB-Kostenlimit.
- **Index-Persistenz gebündelt:** URL-/Fehlversuch-Index wird debounced
  (~1,5 s nach der letzten Änderung, im Hintergrund) statt bei jedem
  einzelnen Icon neu kodiert und geschrieben.
- Verhalten unverändert: echte Icons, Disk-Cache über Neustarts hinweg,
  24-h-Retry für fehlgeschlagene Lookups, LiveChecker-Übergabe per
  `adopt`, Prefetch der Top-Betas.

### Icon-Abdeckung — App-Store-Fallback (iTunes Search API)

- Neue Fallback-Kette pro Eintrag: (1) TestFlight-`og:image` wie bisher;
  (2) iTunes Search API (`entity=software`, `country=us`) — akzeptiert
  wird `artworkUrl512` **nur**, wenn der Track-Name dem Katalog-Namen
  eng entspricht (normalisiert gleich oder Wortgrenzen-Präfix, z. B.
  "WhatsApp" ↔ "WhatsApp Messenger") **und** der Seller-/Artist-Name
  plausibel zum Katalog-Entwickler passt (Token-Überschneidung ≥ 3
  Zeichen nach Abzug von Rechtsform-Suffixen wie Inc/LLC/GmbH, oder
  normalisierte Enthalten-Relation). Im Zweifel kein Icon statt eines
  falschen. (3) Buchstaben-Kachel nur, wenn beides fehlschlägt.
- Treffer und Fehlversuche werden im bestehenden Disk-/Index-System
  gecacht (persistiert über Neustarts, 24-h-Retry wie bisher).
- **Gemessene Abdeckung** (Skript `ci/icon_coverage.py`, Regeln 1:1 wie
  in der App; Stichprobe: alle 52 Top-Betas + 300 Zufalls-Einträge,
  Seed 42; ein Icon zählt nur, wenn die Bild-URL real mit HTTP 200
  lädt; Rohdaten in `ci/icon-coverage-results.json`):
  - Top-Betas: **73,1 % → 88,5 %** (38 → 46 von 52). Durch den Fallback
    neu versorgt: CapCut, PayPal, WhatsApp Messenger, WhatsApp Business,
    X, Firefox Focus, Microsoft To Do, Proton Calendar.
  - Zufalls-Stichprobe (300): **97,0 % → 97,0 %** (291 → 291) — die
    breite Katalogmasse hatte fast immer schon ein TF-Seiten-Icon; der
    Fallback ändert dort nichts, verschlechtert aber auch nichts.
  - Gesamt (352): **93,5 % → 95,7 %** (329 → 337).
- **Ehrliche Grenzen:** 6 Top-Betas behalten die Kachel: Grok, Threads,
  Instagram, Firefox Beta (Alternativ-Link), Notion Mail, Proton Mail.
  Gründe: Beta-only-Apps ohne App-Store-Eintrag bzw. ohne TF-Icon —
  oder die strikte Entwickler-Regel lehnt ab (z. B. Instagram: Store-
  Artist "Instagram, Inc." vs. Katalog-Entwickler "Meta Platforms" —
  kein gemeinsames Token; lieber Kachel als ein geratenes Icon).
  Von den 300 Zufalls-Einträgen bleiben 9 ganz ohne Icon (überwiegend
  obskure Beta-only-Apps). Der bekannte Gemini-Vorbehalt aus 1.1.0
  bleibt unverändert (TF-Seite liefert dort ein fremdes Spiel-Icon;
  der Fallback greift nur, wenn die TF-Seite gar kein Icon liefert).
- Bekannte Restunsicherheit der Perf-Runde: ohne erfolgreichen
  CI-Lauf ist der neue Code noch nicht kompiliert/verifiziert — die
  Verifikation (QA-Screenshots mit sichtbaren Icons inkl. WhatsApp-
  Detail, IPA-Check) ist der erste Schritt, sobald die Runner wieder
  verfügbar sind.

## 1.3.0 (2026-12-22) — Scroll-Lag behoben, Icon-Index für den ganzen Katalog, Design „feiner"

Von Joel an 1.2.0 benannt: (1) Scrollen laggt weiter, (2) in den normalen
Listen erscheinen keine echten Icons (nur Buchstabenkacheln), (3) das
Design wirkt noch zu sehr nach KI — Richtung: „Wie jetzt, nur feiner".

### (1) Scroll-Performance

- **Ursache A:** Jede Zeile (`BetaRow`), jedes Badge und fast jede Karte
  nutzte echtes `.glassEffect(.regular)` — hunderte Live-Compositing-
  Flächen beim Scrollen. **Fix:** Neuer `softCard`/`softPill`-Stil
  (transluzente Füllung + Hairline-Stroke, optisch dunkles Glas, fast
  null Compositing-Kosten) für BetaRow, TopBetaCard, StatusBadge,
  LiveBadge, Kategorie-Zeilen, Suchfeld/-Chips, Live-Header u. a.
  Echtes Liquid Glass bleibt nur an drei nicht wiederholten Stellen:
  CheckAllBar, Detail-Kopfkarte, Home-Statistik-Karte.
- **Ursache B:** `BetaListView`, `SearchView` und `FavoritesView`
  beobachteten den `LiveChecker` (`@EnvironmentObject`) — jedes einzelne
  Live-Ergebnis renderte die komplette Liste neu. **Fix:** Beobachtung
  aus den Listen-Bodies entfernt; neu rendert nur noch ein winziger
  `LiveSlot` pro Zeile sein eigenes Badge. `HomeView` beobachtete den
  Checker nur noch ungenutzt (die CheckAllBar beobachtet selbst) —
  ebenfalls entfernt. `LiveView` beobachtet weiter (dort ist es der
  eigentliche Inhalt) und nutzt dieselbe BetaRow.

### (2) Vorgefertigter Icon-Index (ganzer Katalog)

- **Ursache:** Der IconStore startete mit leerem URL-Index; jedes Icon
  brauchte beim ersten Mal einen Live-Fetch der Join-Page — beim
  Scrollen ständig abgebrochen, also Kacheln statt Icons.
- **Fix:** Neues Skript `ci/resolve_icon_index.py` löst ALLE 10.247
  Einträge vorab auf (exakt die App-Regeln: Join-Page-og:image, dann
  striktes iTunes-Fallback). Ergebnis `ci/icon-index.json`
  ({code: iconURL}), im Repo als `ci/icon-index-parts/` (33 Teile à
  ≤ 45 KB) abgelegt und in CI (codemagic.yaml + build-ipa.yml) vor dem
  Build zu `BetaDrop/icon-index.json` zusammengesetzt — wie catalog.json,
  daher keine expliziten pbxproj-Einträge nötig (Synchronized Group).
  Die App lädt den Index beim Start als Seed UNTER den persistierten
  Index (geräte-eigene Treffer gewinnen immer).
- **Gemessene Abdeckung** (alle 10.247 Einträge real aufgelöst, ein Icon
  zählt nur mit HTTP-200-Download der Bild-URL):
  - Gesamt: **8.431 / 10.247 = 82,3 %** (8.413× TestFlight-Seite,
    18× iTunes — die iTunes-Search-API drosselte die Massenabfrage von
    dieser IP massiv; auf dem Gerät kann der Fallback zusätzlich
    greifen, die Geräte-Abdeckung kann also über dem Seed liegen).
  - Top-Betas: **45 / 52 = 86,5 %**. Ohne Icon bleiben die 6 bekannten
    ehrlichen Lücken aus 1.2.0 (Grok, Threads, Instagram, Firefox Beta
    Alternativ-Link, Notion Mail, Proton Mail) plus neu „Notion AI":
    Die Join-Page zeigt inzwischen „Notion Agents" (Umbenennung) — die
    neue Namensprüfung lehnt im Zweifel ab, Kachel statt geratenem Icon.
  - Ehrliche Einordnung: 1.2.0 maß 95,7 % an einer 352er-Stichprobe OHNE
    Namensprüfung. Die Prüfung kostet im langen Katalogschwanz bewusst
    Abdeckung (Seiten mit abweichendem Anzeigenamen), verhindert dafür
    nachweislich falsche Icons (siehe Gemini-Fix).

### Gemini-Fix (falsches Icon bei „Google Gemini", Code MDJqTb9W)

- **Ursache:** Der Join-Code führt heute zu einem Spiel („Growbuildo");
  die og:image der Seite wurde ohne Namensprüfung übernommen — die App
  zeigte das Spiele-Icon als Gemini-Logo.
- **Fix an beiden Stellen** (`IconStore.swift` + `ci/resolve_icon_index.py`,
  Logik synchron): og:image wird nur übernommen, wenn der auf der Seite
  ausgewiesene App-Name (`og:title`, „Join the X beta") zum Katalog-Namen
  passt — strikte Prefix-Regel wie beim iTunes-Matching, ergänzt um eine
  Token-Regel für Taglines („TikTok - Videos, Shop & LIVE"), eingefügte
  Wörter („Microsoft SwiftKey AI Keyboard") und Store-Kurznamen
  („Microsoft Copilot"); Katalog-Klammerzusätze („(Alternativ-Link)")
  werden vorher entfernt. Passt der Name nicht: striktes iTunes-Fallback,
  sonst Kachel. **Verifiziert:** MDJqTb9W steht im Index mit dem echten
  Gemini-Icon aus dem App Store (iTunes, Google LLC); das Spiele-Icon
  kommt im gesamten Index nicht vor.

### (3) Design „feiner"

- Kachel-Gradienten entsättigt und vertieft (weniger Bonbon, gleiche
  Blau/Violett-Familie), Backdrop-Glows abgeschwächt (0,20/0,16/0,08 →
  0,13/0,10/0,05), Strokes feiner (Weiß 0,25/0,22 → 0,16; Karten 0,09),
  Badges kleiner und ruhiger (Tint-Füllung 0,30 → 0,13, Punkt 7 → 6 pt),
  Section-Titel mit leicht engerem Tracking. Identität (dunkel, Glas,
  Blau/Violett) unverändert.
