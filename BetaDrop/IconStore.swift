import SwiftUI
import UIKit
import ImageIO

/// Loads the real app icons for each beta.
///
/// Primary source: the `og:image` on the beta's TestFlight join page
/// (Apple's mzstatic CDN only – Apple's generic TestFlight placeholder
/// image is not an app icon and is rejected). Since 1.3.0 the page
/// image is only accepted when the app name shown on the page itself
/// (`og:title`) matches the catalog name: join codes get reassigned,
/// and a code that once pointed to one app can now serve a completely
/// different one (the catalog's "Google Gemini" code serves a game –
/// without the name check the app showed the game's icon).
///
/// Seeding (1.3.0): the app ships a precomputed index of icon URLs
/// for the whole catalog (icon-index.json, built by
/// ci/resolve_icon_index.py with exactly these rules). It is loaded
/// at startup UNDER the persisted index – URLs the app found itself
/// always win – so normal lists show real icons immediately instead
/// of letter tiles while join pages are fetched during scrolling.
///
/// Fallback (since 1.2.0): if the join page serves no real icon (some
/// pages even 404), the App Store is asked via the iTunes Search API.
/// An artwork is accepted ONLY when the track name matches the catalog
/// name closely AND the seller/artist plausibly matches the catalog
/// developer (same normalised matching rules as the coverage script in
/// ci/icon_coverage.py). On any doubt the row keeps the honest letter
/// tile – a wrong icon is worse than no icon.
///
/// Performance design (1.2.0): there is deliberately NO shared
/// @Published image dictionary. Every row keeps its own @State image,
/// so one finished icon never re-renders the whole list. All disk and
/// network work happens in background tasks, decoded images are
/// downsampled to display size (216 px covers 46–68 pt at @3x) before
/// they are cached in memory and on disk, and the URL/failure index is
/// persisted in debounced batches instead of on every single icon.
///
/// Icons are cached on disk (Caches/BetaDropIcons, keyed by join code)
/// together with their source URL, so they survive app restarts.
/// Failed lookups are remembered for 24 h before they are retried.
final class IconStore {
    static let shared = IconStore()

    /// Display sizes are 46/54/68 pt; 216 px is crisp for all of them
    /// and keeps memory and disk footprints small.
    private static let maxPixelSize = 216

    private let memoryCache = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var iconURLs: [String: String] = [:]       // code -> icon URL string (found on device, persisted)
    private var bundledURLs: [String: String] = [:]    // code -> icon URL string (shipped seed, read-only)
    private var failedAt: [String: TimeInterval] = [:] // code -> last failed attempt
    private var waiters: [String: [CheckedContinuation<UIImage?, Never>]] = [:]
    private var inFlight: Set<String> = []
    private var waitQueue: [BetaEntry] = []
    private var runningCount = 0
    private let maxConcurrent = 4
    private let maxQueued = 80
    private let retryInterval: TimeInterval = 24 * 3600

    private let indexKey = "betadrop.icons.index.v1"
    private let ioQueue = DispatchQueue(label: "dev.betadrop.icons.io", qos: .utility)
    private var pendingSave: DispatchWorkItem? // only touched on ioQueue

    private init() {
        memoryCache.totalCostLimit = 24 * 1024 * 1024
        loadBundledIndex()
        loadIndex()
    }

    // MARK: - Public API

    /// Synchronous memory-cache lookup (safe on the main thread: no I/O).
    func cachedImage(for code: String) -> UIImage? {
        memoryCache.object(forKey: code as NSString)
    }

    /// Loads this beta's icon: memory -> disk -> stored URL ->
    /// TestFlight page -> App Store fallback. Concurrent callers for
    /// the same code share a single load. Returns nil when no real
    /// icon can be found (the row then shows the letter tile).
    func image(for entry: BetaEntry) async -> UIImage? {
        if let cached = cachedImage(for: entry.code) { return cached }
        return await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            lock.lock()
            if let cached = memoryCache.object(forKey: entry.code as NSString) {
                lock.unlock()
                continuation.resume(returning: cached)
                return
            }
            waiters[entry.code, default: []].append(continuation)
            let active = inFlight.contains(entry.code) || waitQueue.contains { $0.code == entry.code }
            lock.unlock()
            if !active && !enqueue(entry) {
                // Queue saturated – never leave a caller hanging.
                finishWaiters(code: entry.code, image: nil)
            }
        }
    }

    /// Warm-up for a whole list (e.g. the Top-Betas on the home screen).
    func prefetch(_ entries: [BetaEntry]) {
        for entry in entries {
            if cachedImage(for: entry.code) != nil { continue }
            lock.lock()
            let active = inFlight.contains(entry.code) || waitQueue.contains { $0.code == entry.code }
            lock.unlock()
            if !active { enqueue(entry) }
        }
    }

    /// The live checker already fetched the join page and found an icon
    /// URL on it – adopt it instead of fetching the page a second time.
    func adopt(iconURL: URL, for code: String) {
        if cachedImage(for: code) != nil { return }
        lock.lock()
        if iconURLs[code] != iconURL.absoluteString {
            iconURLs[code] = iconURL.absoluteString
            scheduleSaveIndex()
        }
        failedAt[code] = nil
        let active = inFlight.contains(code) || waitQueue.contains { $0.code == code }
        lock.unlock()
        guard !active else { return }
        enqueue(BetaEntry(name: "", developer: "", code: code, category: "", status: .unknown, isTop: false, desc: ""))
    }

    // MARK: - Queue

    @discardableResult
    private func enqueue(_ entry: BetaEntry) -> Bool {
        lock.lock()
        if inFlight.contains(entry.code) {
            lock.unlock()
            return true
        }
        if runningCount < maxConcurrent {
            runningCount += 1
            inFlight.insert(entry.code)
            lock.unlock()
            launch(entry)
            return true
        }
        if waitQueue.count < maxQueued {
            waitQueue.append(entry)
            lock.unlock()
            return true
        }
        lock.unlock()
        return false
    }

    private func launch(_ entry: BetaEntry) {
        Task { [weak self] in
            guard let self else { return }
            let image = await self.performLoad(entry)
            self.completeLoad(code: entry.code, image: image)
        }
    }

    private func completeLoad(code: String, image: UIImage?) {
        lock.lock()
        if let image {
            let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 150_000
            memoryCache.setObject(image, forKey: code as NSString, cost: cost)
        }
        inFlight.remove(code)
        runningCount -= 1
        let continuations = waiters.removeValue(forKey: code) ?? []
        var next: BetaEntry?
        if !waitQueue.isEmpty {
            next = waitQueue.removeFirst()
            runningCount += 1
            inFlight.insert(next!.code)
        }
        lock.unlock()
        for continuation in continuations {
            continuation.resume(returning: image)
        }
        if let next { launch(next) }
    }

    private func finishWaiters(code: String, image: UIImage?) {
        lock.lock()
        let continuations = waiters.removeValue(forKey: code) ?? []
        lock.unlock()
        for continuation in continuations {
            continuation.resume(returning: image)
        }
    }

    // MARK: - Load pipeline (always runs in a background task)

    private func performLoad(_ entry: BetaEntry) async -> UIImage? {
        let code = entry.code

        // 1) Disk cache (files are stored already downsampled).
        if let data = readDiskData(code), let decoded = Self.decodeDownsampled(data) {
            return decoded.image
        }

        lock.lock()
        let storedURLString = iconURLs[code] ?? bundledURLs[code]
        let lastFailure = failedAt[code]
        lock.unlock()
        let recentlyFailed = lastFailure.map {
            Date().timeIntervalSince1970 - $0 < retryInterval
        } ?? false

        // 2) Known icon URL on file? Download the image directly.
        if let storedURLString, let url = URL(string: storedURLString) {
            if let image = await downloadAndCache(url, code: code) { return image }
            // Stored URL went stale – fall through to a fresh lookup.
        } else if recentlyFailed {
            return nil // looked recently, nothing found – don't hammer Apple
        }

        // 3) Read the TestFlight join page and parse its og:image
        // (name-checked against the catalog entry – see parseIconURL).
        if let html = await Self.fetchJoinPageHTML(for: entry) {
            if let iconURL = Self.parseIconURL(fromHTML: html, catalogName: entry.name) {
                storeURL(iconURL, for: code)
                if let image = await downloadAndCache(iconURL, code: code) { return image }
                // The resized rendition failed – try the original URL once.
                if let original = Self.parseIconURL(fromHTML: html, catalogName: entry.name, resized: false),
                   original != iconURL,
                   let image = await downloadAndCache(original, code: code) { return image }
            }
        }

        // 4) App Store fallback (strict match – see searchAppStoreIcon).
        if !entry.name.isEmpty,
           let appStoreURL = await Self.searchAppStoreIcon(for: entry) {
            storeURL(appStoreURL, for: code)
            if let image = await downloadAndCache(appStoreURL, code: code) { return image }
        }

        markFailed(code)
        return nil
    }

    private func downloadAndCache(_ url: URL, code: String) async -> UIImage? {
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 { return nil }
            guard let decoded = Self.decodeDownsampled(data) else { return nil }
            writeDiskData(decoded.pngData, code: code)
            return decoded.image
        } catch {
            return nil
        }
    }

    private func storeURL(_ url: URL, for code: String) {
        lock.lock()
        if iconURLs[code] != url.absoluteString {
            iconURLs[code] = url.absoluteString
            scheduleSaveIndex()
        }
        failedAt[code] = nil
        lock.unlock()
    }

    private func markFailed(_ code: String) {
        lock.lock()
        failedAt[code] = Date().timeIntervalSince1970
        lock.unlock()
        scheduleSaveIndex()
    }

    // MARK: - Image decoding (downsampled to display size)

    /// Decodes image data straight to a thumbnail of at most
    /// `maxPixelSize` px on the long edge – the full-resolution image
    /// is never materialised. Returns the image plus its PNG data
    /// (what gets written to the disk cache).
    static func decodeDownsampled(_ data: Data) -> (image: UIImage, pngData: Data)? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage, scale: 3, orientation: .up)
        guard let pngData = image.pngData() else { return nil }
        return (image, pngData)
    }

    // MARK: - Join page fetch + parsing (shared with the live checker)

    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"

    static func fetchJoinPageHTML(for entry: BetaEntry) async -> String? {
        var request = URLRequest(url: entry.joinURL)
        request.timeoutInterval = 20
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    /// The app name as shown on the join page itself: `og:title`
    /// reads "Join the X beta" – strip the decoration, keep X.
    /// Mirrored by ci/resolve_icon_index.py (parse_page_app_name).
    static func parsePageAppName(fromHTML html: String) -> String? {
        guard let marker = html.range(of: "og:title\" content=\"") else { return nil }
        let rest = html[marker.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        var title = String(rest[..<end])
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
        if title.hasPrefix("Join the ") { title = String(title.dropFirst("Join the ".count)) }
        if title.hasSuffix(" beta") { title = String(title.dropLast(" beta".count)) }
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Removes "(...)" groups – catalog names carry editorial
    /// suffixes like "(Alternativ-Link)" or "(Office)" that are not
    /// part of the app name. Mirrored by the resolver script.
    static func strippingParentheticals(_ string: String) -> String {
        var result = ""
        var depth = 0
        for character in string {
            if character == "(" { depth += 1 }
            else if character == ")" { depth = max(0, depth - 1) }
            else if depth == 0 { result.append(character) }
        }
        return result
    }

    /// Does the app name shown on the join page belong to the catalog
    /// entry? Strict prefix rule first (same as the iTunes name
    /// match); then a token rule for the common real-world shapes:
    /// page names with taglines ("TikTok - Videos, Shop & LIVE"),
    /// inserted words ("Microsoft SwiftKey AI Keyboard") and
    /// shortened store names ("Microsoft Copilot"). A reassigned
    /// code serving a different app ("Google Gemini" -> a game
    /// called "Growbuildo") shares no tokens and is rejected; in
    /// doubt, reject. Mirrored by the resolver script
    /// (page_name_matches).
    static func pageNameMatches(catalogName: String, pageName: String) -> Bool {
        if nameMatches(catalogName: catalogName, trackName: pageName) { return true }
        let catalogTokens = Set(normalized(strippingParentheticals(catalogName)).split(separator: " ").map(String.init))
        let pageTokens = Set(normalized(pageName).split(separator: " ").map(String.init))
        if catalogTokens.isEmpty || pageTokens.isEmpty { return false }
        let overlap = catalogTokens.intersection(pageTokens)
        if overlap == catalogTokens { return true }
        return overlap.count >= 2 && overlap.count * 2 >= catalogTokens.count
    }

    /// Extracts the app icon URL from the join page HTML.
    /// Only URLs on Apple's mzstatic CDN count as real app icons, and
    /// only when the app name shown on the page matches the catalog
    /// name (see pageNameMatches): a join code can be reassigned to
    /// another app, and a wrong icon is worse than the letter tile.
    /// On any doubt this returns nil and the caller falls back to
    /// the strict App Store search.
    /// With `resized` the wide share-banner rendition (…/1920x1080ia-80.png)
    /// is rewritten to a crisp square 512x512 rendition of the same icon.
    static func parseIconURL(fromHTML html: String, catalogName: String, resized: Bool = true) -> URL? {
        guard let pageName = parsePageAppName(fromHTML: html),
              pageNameMatches(catalogName: catalogName, pageName: pageName) else { return nil }
        guard let marker = html.range(of: "og:image\" content=\"") else { return nil }
        let rest = html[marker.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let raw = String(rest[..<end])
        guard let url = URL(string: raw), let host = url.host, host.contains("mzstatic.com") else {
            return nil
        }
        guard resized else { return url }
        return url.deletingLastPathComponent().appendingPathComponent("512x512bb.png")
    }

    // MARK: - App Store fallback (iTunes Search API, strict matching)
    //
    // The matching rules below are mirrored 1:1 by ci/icon_coverage.py;
    // keep both in sync.

    static func searchAppStoreIcon(for entry: BetaEntry) async -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: entry.name),
            URLQueryItem(name: "entity", value: "software"),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "country", value: "us"),
        ]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else {
            return nil
        }
        for result in results {
            guard let trackName = result["trackName"] as? String,
                  nameMatches(catalogName: entry.name, trackName: trackName) else { continue }
            let artistName = result["artistName"] as? String ?? ""
            let sellerName = result["sellerName"] as? String ?? ""
            guard developerMatches(catalogDeveloper: entry.developer,
                                   artistName: artistName,
                                   sellerName: sellerName) else { continue }
            if let artwork = result["artworkUrl512"] as? String,
               let artworkURL = URL(string: artwork) {
                return artworkURL
            }
            if let artwork100 = result["artworkUrl100"] as? String {
                let upgraded = artwork100.replacingOccurrences(of: "100x100bb.jpg", with: "512x512bb.jpg")
                if let artworkURL = URL(string: upgraded) { return artworkURL }
            }
        }
        return nil
    }

    /// Lowercases, folds diacritics and reduces a string to [a-z0-9 ]
    /// with single spaces – the shared normal form for all matching.
    static func normalized(_ string: String) -> String {
        let folded = string
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
        var result = ""
        result.reserveCapacity(folded.count)
        var lastWasSpace = true // also trims leading space
        for scalar in folded.unicodeScalars {
            if (scalar.value >= 97 && scalar.value <= 122) || (scalar.value >= 48 && scalar.value <= 57) {
                result.unicodeScalars.append(scalar)
                lastWasSpace = false
            } else if !lastWasSpace {
                result.append(" ")
                lastWasSpace = true
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Name match: equal after normalisation, or one is the other plus
    /// a word-boundary suffix ("WhatsApp" vs "WhatsApp Messenger").
    static func nameMatches(catalogName: String, trackName: String) -> Bool {
        let catalog = normalized(catalogName)
        let track = normalized(trackName)
        if catalog.isEmpty || track.isEmpty { return false }
        if catalog == track { return true }
        if track.hasPrefix(catalog + " ") { return true }
        if catalog.hasPrefix(track + " ") { return true }
        return false
    }

    private static let legalSuffixes: Set<String> = [
        "inc", "llc", "ltd", "gmbh", "co", "corp", "corporation", "company",
        "sa", "ag", "bv", "oy", "ab", "pte", "sdn", "bhd", "srl", "spa",
        "nv", "plc", "pty", "kk", "gk",
    ]

    static func developerTokens(_ string: String) -> Set<String> {
        var tokens = normalized(string).split(separator: " ").map(String.init)
        while let last = tokens.last, legalSuffixes.contains(last) {
            tokens.removeLast()
        }
        return Set(tokens)
    }

    /// Developer match: the normalised developer token sets share a
    /// token of at least 3 characters (after stripping legal suffixes
    /// like "Inc"/"LLC"), or one normalised name contains the other.
    static func developerMatches(catalogDeveloper: String, artistName: String, sellerName: String) -> Bool {
        let catalogTokens = developerTokens(catalogDeveloper)
        guard !catalogTokens.isEmpty else { return false }
        let catalogNorm = normalized(catalogDeveloper)
        for candidate in [sellerName, artistName] where !candidate.isEmpty {
            let candidateTokens = developerTokens(candidate)
            if catalogTokens.contains(where: { $0.count >= 3 && candidateTokens.contains($0) }) {
                return true
            }
            let candidateNorm = normalized(candidate)
            if catalogNorm.count >= 3 && candidateNorm.contains(catalogNorm) { return true }
            if candidateNorm.count >= 3 && catalogNorm.contains(candidateNorm) { return true }
        }
        return false
    }

    // MARK: - Disk cache (called only from background load tasks)

    private var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("BetaDropIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func diskURL(for code: String) -> URL {
        cacheDirectory.appendingPathComponent("\(code).png")
    }

    private func readDiskData(_ code: String) -> Data? {
        try? Data(contentsOf: diskURL(for: code))
    }

    private func writeDiskData(_ data: Data, code: String) {
        try? data.write(to: diskURL(for: code), options: .atomic)
    }

    // MARK: - Index persistence (icon URLs + failed lookups, debounced)

    private struct Index: Codable {
        var urls: [String: String] = [:]
        var failed: [String: TimeInterval] = [:]
    }

    /// The shipped seed: icon URLs for (almost) the whole catalog,
    /// precomputed by ci/resolve_icon_index.py with the same rules
    /// the app applies live. Kept separate from the persisted index;
    /// lookups consult the persisted index first, so anything the app
    /// verified itself on this device always wins over the seed.
    private func loadBundledIndex() {
        guard let url = Bundle.main.url(forResource: "icon-index", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let seed = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        bundledURLs = seed
    }

    private func loadIndex() {
        guard let data = UserDefaults.standard.data(forKey: indexKey),
              let index = try? JSONDecoder().decode(Index.self, from: data) else { return }
        iconURLs = index.urls
        failedAt = index.failed
    }

    /// Batches index writes: bursts of icon loads coalesce into one
    /// encode + UserDefaults write ~1.5 s after the last change.
    private func scheduleSaveIndex() {
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.pendingSave?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.lock.lock()
                let snapshot = Index(urls: self.iconURLs, failed: self.failedAt)
                self.lock.unlock()
                if let data = try? JSONEncoder().encode(snapshot) {
                    UserDefaults.standard.set(data, forKey: self.indexKey)
                }
            }
            self.pendingSave = item
            self.ioQueue.asyncAfter(deadline: .now() + 1.5, execute: item)
        }
    }
}

// MARK: - Icon view (real icon when available, letter tile as honest fallback)
//
// Each row owns its image in @State: a finished load updates exactly
// that row, never the whole list.

struct BetaIconView: View {
    let entry: BetaEntry
    var size: CGFloat = 46
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                            .strokeBorder(.white.opacity(0.16), lineWidth: 1)
                    )
            } else {
                BetaTile(entry: entry, size: size)
            }
        }
        .task(id: entry.code) {
            image = IconStore.shared.cachedImage(for: entry.code)
            if image == nil {
                image = await IconStore.shared.image(for: entry)
            }
        }
    }
}
