# BetaDrop

Native iOS-26-App (SwiftUI, Liquid Glass), die öffentlich bekannte TestFlight-Betas
in einem durchsuchbaren Katalog bündelt – inklusive Live-Tracker, der den echten
Slot-Status direkt von der TestFlight-Seite liest.

- **Katalog:** 10.247 Betas (gebündelt als `BetaDrop/catalog.json`), davon 52 Top-Betas
  (u. a. WhatsApp, Telegram, Grok, TikTok, Signal, X, Threads, Notion, Microsoft- und
  Proton-Familien), 9.868 laut Daten offen, 345 voll, Rest unbekannt/geschlossen.
- **Kategorien:** AI (632), Games (334), Messaging, Social, Productivity, Utilities u. v. m.
- **Features:** Entdecken mit Top-Betas, Live-Tracker (Status wird von der echten
  TestFlight-Seite gelesen, nicht geraten), Kategorien, Volltextsuche, Detailansicht
  mit Join-Button, lokale Merkliste.
- **Bundle-ID:** `dev.betadrop.app` · **Version:** 1.0.0 · **Deployment Target:** iOS 26.0

## Builds

- `.github/workflows/qa.yml` – Simulator-QA (QA-Konfiguration, Dark Appearance,
  Screenshots aller Haupt-Screens; Ergebnisse werden zusätzlich auf den Branch
  `qa-shots` committet).
- `.github/workflows/build-ipa.yml` – unsignierte Release-IPA `BetaDrop-<Version>.ipa`
  als Workflow-Artefakt; Kopie auf Branch `builds`.
- Das App-Icon liegt aus Push-Gründen zusätzlich als Base64 in `ci/AppIcon-1024.png.b64`
  und wird in CI vor dem Build nach
  `BetaDrop/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` dekodiert
  (Quelle: `ci/make_icon.py`).
