#!/usr/bin/env python3
"""Precompute the icon index for the ENTIRE BetaDrop catalog.

For every catalog entry this resolves the real app icon exactly the
way the app does at runtime (IconStore.swift), so the app can ship the
result as a bundled seed (icon-index.json) and show real icons from
the first launch instead of fetching join pages while scrolling:

  1. TestFlight join page `og:image` (mzstatic CDN only; Apple's
     generic TestFlight placeholder is not an icon and is rejected) –
     but ONLY when the app name shown on the page (`og:title`,
     "Join the X beta") matches the catalog name. A join code can be
     reassigned to a completely different app (e.g. the catalog's
     "Google Gemini" code MDJqTb9W now serves a game called
     "Growbuildo"); without the name check the app would proudly show
     the wrong app's icon.
  2. iTunes Search API fallback with the strict name+developer
     matching used by the app.
  3. Otherwise: no icon (the app shows the honest letter tile).

The matching functions below mirror IconStore.swift 1:1 – keep in sync
(including parse_page_app_name / the og:title name check).

Usage: python3 ci/resolve_icon_index.py
Writes: ci/icon-index.json  ({code: iconURL}, resolved entries only)
Resumable: progress is checkpointed to ci/icon-index-checkpoint.json
every 200 entries; rerunning skips finished codes.
"""
import html
import json
import os
import re
import sys
import threading
import time
import unicodedata
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) "
      "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 "
      "Mobile/15E148 Safari/604.1")

CATALOG = "BetaDrop/catalog.json"
OUT = "ci/icon-index.json"
CHECKPOINT = "ci/icon-index-checkpoint.json"
WORKERS = int(sys.argv[1]) if len(sys.argv) > 1 else 20

LEGAL_SUFFIXES = {
    "inc", "llc", "ltd", "gmbh", "co", "corp", "corporation", "company",
    "sa", "ag", "bv", "oy", "ab", "pte", "sdn", "bhd", "srl", "spa",
    "nv", "plc", "pty", "kk", "gk",
}


# --- matching (mirrors IconStore.swift) ------------------------------------

def normalized(s: str) -> str:
    decomposed = unicodedata.normalize("NFKD", s or "")
    stripped = "".join(c for c in decomposed if not unicodedata.combining(c))
    lowered = stripped.lower()
    return " ".join(re.sub(r"[^a-z0-9]+", " ", lowered).split())


def name_matches(catalog_name: str, track_name: str) -> bool:
    c, t = normalized(catalog_name), normalized(track_name)
    if not c or not t:
        return False
    return c == t or t.startswith(c + " ") or c.startswith(t + " ")


def developer_tokens(s: str) -> set:
    tokens = normalized(s).split()
    while tokens and tokens[-1] in LEGAL_SUFFIXES:
        tokens.pop()
    return set(tokens)


def developer_matches(catalog_dev: str, artist_name: str, seller_name: str) -> bool:
    catalog_tokens = developer_tokens(catalog_dev)
    if not catalog_tokens:
        return False
    catalog_norm = normalized(catalog_dev)
    for candidate in (seller_name or "", artist_name or ""):
        if not candidate:
            continue
        cand_tokens = developer_tokens(candidate)
        if any(len(tok) >= 3 and tok in cand_tokens for tok in catalog_tokens):
            return True
        cand_norm = normalized(candidate)
        if len(catalog_norm) >= 3 and catalog_norm in cand_norm:
            return True
        if len(cand_norm) >= 3 and cand_norm in catalog_norm:
            return True
    return False


def parse_page_app_name(html_text: str):
    """App name as shown on the join page: og:title is
    "Join the X beta" – strip the decoration, keep X.
    Mirrors IconStore.parsePageAppName."""
    marker = 'og:title" content="'
    idx = html_text.find(marker)
    if idx < 0:
        return None
    rest = html_text[idx + len(marker):]
    end = rest.find('"')
    if end < 0:
        return None
    title = html.unescape(rest[:end])
    if title.startswith("Join the "):
        title = title[len("Join the "):]
    if title.endswith(" beta"):
        title = title[:-len(" beta")]
    title = title.strip()
    return title or None


def strip_parentheticals(s: str) -> str:
    """Remove "(...)" groups – catalog names carry editorial suffixes
    like "(Alternativ-Link)" or "(Office)" that are not part of the
    app name. Mirrors IconStore.strippingParentheticals."""
    out = []
    depth = 0
    for ch in s or "":
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        elif depth == 0:
            out.append(ch)
    return "".join(out)


def page_name_matches(catalog_name: str, page_name: str) -> bool:
    """Does the app name shown on the join page belong to the catalog
    entry? Strict prefix rule first (same as the iTunes name match);
    then a token rule for the common real-world shapes: page names
    with taglines ("TikTok - Videos, Shop & LIVE"), inserted words
    ("Microsoft SwiftKey AI Keyboard") and shortened store names
    ("Microsoft Copilot"). A reassigned code serving a different app
    ("Google Gemini" -> "Growbuildo") shares no tokens and is
    rejected; in doubt, reject. Mirrors IconStore.pageNameMatches."""
    if name_matches(catalog_name, page_name):
        return True
    catalog_tokens = set(normalized(strip_parentheticals(catalog_name)).split())
    page_tokens = set(normalized(page_name).split())
    if not catalog_tokens or not page_tokens:
        return False
    overlap = catalog_tokens & page_tokens
    if overlap == catalog_tokens:
        return True
    return len(overlap) >= 2 and len(overlap) * 2 >= len(catalog_tokens)


# --- network -----------------------------------------------------------------

def fetch(url: str, timeout: int, retries: int = 2):
    """GET with polite retries on transport errors / 429 / 5xx.
    Returns (status, body)."""
    attempt = 0
    while True:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.status, resp.read()
        except urllib.error.HTTPError as e:
            try:
                body = e.read()
            except Exception:
                body = b""
            if e.code in (429, 500, 502, 503) and attempt < retries:
                attempt += 1
                time.sleep(1.5 * attempt)
                continue
            return e.code, body
        except Exception:
            if attempt < retries:
                attempt += 1
                time.sleep(1.5 * attempt)
                continue
            return None, b""


def url_downloads(url: str, timeout: int = 15) -> bool:
    """True when the URL answers HTTP 200 (reads only a small prefix –
    enough to prove the rendition exists)."""
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if resp.status != 200:
                return False
            resp.read(64)
            return True
    except urllib.error.HTTPError as e:
        if e.code in (429, 500, 502, 503):
            time.sleep(2)
            return url_downloads(url, timeout)
        return False
    except Exception:
        return False


def tf_icon_url(code: str, catalog_name: str):
    """Join-page icon, but only when the page's own app name matches
    the catalog name (see module docstring). Resized rendition must
    download with HTTP 200, else the original URL is tried."""
    status, body = fetch(f"https://testflight.apple.com/join/{code}", 20)
    if status is None:
        return None
    html = body.decode("utf-8", errors="ignore")
    page_name = parse_page_app_name(html)
    if page_name is None or not page_name_matches(catalog_name, page_name):
        return None
    marker = 'og:image" content="'
    idx = html.find(marker)
    if idx < 0:
        return None
    rest = html[idx + len(marker):]
    end = rest.find('"')
    if end < 0:
        return None
    raw = rest[:end]
    host = urllib.parse.urlparse(raw).hostname or ""
    if "mzstatic.com" not in host:
        return None
    parts = raw.rsplit("/", 1)
    resized = parts[0] + "/512x512bb.png"
    if url_downloads(resized, 20):
        return resized
    return raw if url_downloads(raw, 20) else None


def itunes_icon_url(name: str, developer: str):
    """Strict App Store fallback: track name AND seller/artist must
    match the catalog entry; artwork must download with HTTP 200."""
    query = urllib.parse.urlencode({
        "term": name, "entity": "software", "limit": 10, "country": "us",
    })
    status, body = fetch(f"https://itunes.apple.com/search?{query}", 15)
    if status != 200:
        return None
    try:
        results = json.loads(body.decode("utf-8", errors="ignore")).get("results", [])
    except Exception:
        return None
    for result in results:
        track = result.get("trackName") or ""
        if not name_matches(name, track):
            continue
        if not developer_matches(developer,
                                 result.get("artistName") or "",
                                 result.get("sellerName") or ""):
            continue
        artwork = result.get("artworkUrl512")
        if not artwork:
            a100 = result.get("artworkUrl100") or ""
            artwork = a100.replace("100x100bb.jpg", "512x512bb.jpg") or None
        if not artwork:
            continue
        if url_downloads(artwork, 15):
            return artwork
    return None


def resolve(entry):
    name, developer, code = entry[0], entry[1], entry[2]
    url = tf_icon_url(code, name)
    if url:
        return code, url, "testflight"
    url = itunes_icon_url(name, developer)
    if url:
        return code, url, "itunes"
    return code, None, None


# --- main ----------------------------------------------------------------------

def main():
    with open(CATALOG, encoding="utf-8") as f:
        items = json.load(f)["items"]
    tops = {e[2] for e in items if e[5] == 1}
    print(f"Catalog: {len(items)} entries, {len(tops)} Top Betas", flush=True)

    done = {}   # code -> url or None
    sources = {}  # code -> "testflight" | "itunes"
    if os.path.exists(CHECKPOINT):
        with open(CHECKPOINT, encoding="utf-8") as f:
            saved = json.load(f)
        done = saved.get("done", {})
        sources = saved.get("sources", {})
        print(f"Resuming: {len(done)} codes already resolved", flush=True)

    todo = [e for e in items if e[2] not in done]
    print(f"To resolve: {len(todo)}", flush=True)

    lock = threading.Lock()
    counter = {"n": 0}

    def flush_checkpoint():
        tmp = CHECKPOINT + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"done": done, "sources": sources}, f, ensure_ascii=False)
        os.replace(tmp, CHECKPOINT)

    def work(entry):
        code, url, source = resolve(entry)
        with lock:
            done[code] = url
            if source:
                sources[code] = source
            counter["n"] += 1
            n = counter["n"]
            if n % 200 == 0:
                flush_checkpoint()
            if n % 250 == 0 or n == len(todo):
                hits = sum(1 for v in done.values() if v)
                print(f"progress: {len(done)}/{len(items)} done, "
                      f"{hits} icons so far", flush=True)
        return code

    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = [pool.submit(work, e) for e in todo]
        for fut in as_completed(futures):
            fut.result()
    flush_checkpoint()

    index = {code: url for code, url in done.items() if url}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=1, sort_keys=True)

    total = len(items)
    resolved = len(index)
    top_resolved = sum(1 for c in tops if c in index)
    tf = sum(1 for s in sources.values() if s == "testflight")
    it = sum(1 for s in sources.values() if s == "itunes")
    print(f"DONE total: {resolved}/{total} ({100.0*resolved/total:.1f}%) "
          f"[testflight {tf}, itunes {it}]")
    print(f"DONE tops:  {top_resolved}/{len(tops)} "
          f"({100.0*top_resolved/len(tops):.1f}%)")
    gemini = index.get("MDJqTb9W")
    print(f"CHECK MDJqTb9W (catalog 'Google Gemini'): {gemini}")
    print(f"Wrote {OUT}")


if __name__ == "__main__":
    main()
