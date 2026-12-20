#!/usr/bin/env python3
"""BetaDrop catalog builder."""
import json, re, os
from collections import Counter

BASE = os.path.expanduser("~/workspace")
FULL_PATH = os.path.join(BASE, "beta-tracker/research/testflight-betas-full.json")
RAW_PATH = os.path.join(BASE, "beta-tracker/research/testflight-betas-raw.json")
OUT_PATH = os.path.join(BASE, "beta-drop/BetaDrop/catalog.json")
STATS_PATH = os.path.join(BASE, "beta-drop/catalog-stats.md")

OVERRIDES = {
    "YcmGWyxV":"open","oscYikr0":"open","hat7fW6J":"open","ZNTJK731":"open",
    "8cHsaMrX":"open","TVFW3X2N":"open","8FHtd1Jq":"open","K28iQVlZ":"open",
    "pLmKZJKw":"full","MnsYnB0s":"full","gdE4pRzI":"full","1SyedSId":"full",
    "7lt2tesn":"full","C1a3MRG4":"full","njVWbUm0":"full",
    "72eyUWVE":"closed","u6iogfd0":"closed","hB7TZ8bx":"closed",
    "YSo8aVCS":"open","m2kxP5cw":"open","MDJqTb9W":"unknown",
}

TOP_CODES = {
    "YcmGWyxV","oscYikr0","ZNTJK731","8cHsaMrX","TVFW3X2N","8FHtd1Jq","K28iQVlZ",
    "pLmKZJKw","MnsYnB0s","gdE4pRzI","1SyedSId","7lt2tesn","72eyUWVE","C1a3MRG4",
    "njVWbUm0","YSo8aVCS","m2kxP5cw","hB7TZ8bx","u6iogfd0","MDJqTb9W",
}

TOP_EXACT = {"Reddit","Twitch","Xbox","VLC","CapCut","PayPal","Delta – Game Emulator"}
TOP_CONTAINS = ["Google Chrome","Firefox","Brave","Opera GX"]

STATUS_CODE = {"open":1,"full":2,"closed":3,"unknown":0}
STATUS_ORDER = {"open":0,"full":1,"unknown":2,"closed":3}

def code_from_url(url):
    return (url or "").rstrip("/").rsplit("/",1)[-1] if url else ""

def derive_status(notes):
    n = notes or ""
    low = n.lower()
    # 1 removed
    if "entfernt" in low:
        return "removed"
    # 2 closed
    if "nimmt derzeit keine neuen tester an" in low or "nimmt keine neuen tester" in low:
        return "closed"
    # 3 full: explicit phrase, or "Status ...: voll", or starts with voll
    if "voll – testerlimit" in low or re.search(r":\s*voll\b", low) or low.strip().startswith("voll"):
        return "full"
    # 4 open: "offen" plus English examples OPEN TESTFLIGHT / still open
    if "offen" in low or "open" in low:
        return "open"
    return "unknown"

def extract_desc(notes, is_curated):
    n = notes or ""
    marker = "Beschreibung (TestFlight): "
    if marker in n:
        return n.split(marker,1)[1].strip()[:280]
    if is_curated and not n.startswith("Status"):
        return n.strip()[:280]
    return ""

def is_top(code, name, is_curated):
    if code in TOP_CODES:
        return True
    if is_curated:
        nm = name or ""
        if nm.startswith("Microsoft ") or nm.startswith("Proton"):
            return True
        if nm in TOP_EXACT:
            return True
        if any(s in nm for s in TOP_CONTAINS):
            return True
    return False

def main():
    with open(FULL_PATH, encoding="utf-8") as f:
        full = json.load(f)
    with open(RAW_PATH, encoding="utf-8") as f:
        raw = json.load(f)
    raw_urls = {e.get("url") for e in raw}

    items = []
    discarded = Counter()
    for e in full:
        url = e.get("url") or ""
        code = code_from_url(url)
        is_curated = url in raw_urls
        name = e.get("name") or ""
        notes = e.get("notes") or ""
        status = derive_status(notes)
        if is_curated and code in OVERRIDES:
            status = OVERRIDES[code]

        # Keep rules, counting discards in order removed -> closed -> nameless
        if status == "removed":
            discarded["removed"] += 1
            continue
        if not is_curated:
            if status not in ("open","full","unknown"):
                # only remaining possibility is closed
                discarded["closed"] += 1
                continue
            if not name.strip():
                discarded["nameless"] += 1
                continue
        # curated: all kept (except removed above), regardless of status / name
        desc = extract_desc(notes, is_curated)
        top = 1 if is_top(code, name, is_curated) else 0
        items.append([name, e.get("developer") or "", code, e.get("category") or "",
                      STATUS_CODE[status], top, desc, status])

    # Sort: top first, then status order open/full/unknown/closed, then name case-insensitive
    items.sort(key=lambda x: (-x[5], STATUS_ORDER[x[7]], (x[0] or "").lower()))

    out_items = [x[:7] for x in items]
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump({"v":1,"items":out_items}, f, ensure_ascii=False, separators=(",",":"))

    size_bytes = os.path.getsize(OUT_PATH)
    size_mb = size_bytes / (1024*1024)
    status_dist = Counter(x[7] for x in items)
    cat_dist = Counter(x[3] for x in items)
    top_count = sum(x[5] for x in items)

    lines = []
    lines.append("# BetaDrop Katalog – Statistik\n")
    lines.append(f"- Gesamtzahl im Katalog: {len(items)}")
    lines.append(f"- Eingelesene Einträge gesamt: {len(full)}")
    lines.append(f"- Kuratierte Einträge (raw): {len(raw)}")
    lines.append(f"- Top-Betas: {top_count}")
    lines.append(f"- Dateigröße: {size_mb:.2f} MB ({size_bytes} Bytes)")
    lines.append(f"- Datei: BetaDrop/catalog.json\n")
    lines.append("## Verteilung nach Status\n")
    for s in ["open","full","unknown","closed","removed"]:
        if s in status_dist:
            lines.append(f"- {s}: {status_dist[s]}")
    lines.append("\n## Verteilung nach Kategorie\n")
    for cat, cnt in cat_dist.most_common():
        lines.append(f"- {cat}: {cnt}")
    lines.append("\n## Verworfene Einträge\n")
    lines.append(f"- removed: {discarded['removed']}")
    lines.append(f"- closed: {discarded['closed']}")
    lines.append(f"- nameless: {discarded['nameless']}")
    lines.append(f"- verworfen gesamt: {sum(discarded.values())}")
    with open(STATS_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(lines)+"\n")

    print(f"total={len(items)}")
    print(f"status={dict(status_dist)}")
    print(f"top={top_count}")
    print(f"size_bytes={size_bytes} size_mb={size_mb:.3f}")
    print(f"discarded={dict(discarded)} total_discarded={sum(discarded.values())}")
    print(f"categories={len(cat_dist)}")

if __name__ == "__main__":
    main()
