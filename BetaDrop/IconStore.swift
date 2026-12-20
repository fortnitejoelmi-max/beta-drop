import SwiftUI
import UIKit

/// Loads the real app icons that Apple shows on each beta's TestFlight
/// join page. The page HTML carries the icon as its `og:image` on Apple's
/// mzstatic CDN. Only mzstatic URLs are accepted as icons: Apple's generic
/// TestFlight placeholder image is not an app icon and is rejected, so
/// betas without a real icon keep the honest letter-tile fallback.
///
/// Icons are cached on disk (Caches/BetaDropIcons, keyed by join code)
/// together with their source URL, so they survive app restarts and are
/// not re-downloaded on every launch. Failed lookups are remembered for
/// 24 h before they are retried.
final class IconStore: ObservableObject {
    static let shared = IconStore()

    @Published private(set) var images: [String: UIImage] = [:]

    private var iconURLs: [String: String] = [:]     // code -> icon URL string
    private var failedAt: [String: TimeInterval] = [:] // code -> last failed attempt
    private var inFlight: Set<String> = []
    private var waitQueue: [BetaEntry] = []
    private var runningCount = 0
    private let maxConcurrent = 4
    private let maxQueued = 60
    private let retryInterval: TimeInterval = 24 * 3600

    private let indexKey = "betadrop.icons.index.v1"

    private init() {
        loadIndex()
    }

    // MARK: - Public API

    /// Called when a view shows this beta. Loads memory -> disk -> network,
    /// in that order, and does nothing when the icon is already there.
    func ensureLoaded(_ entry: BetaEntry) {
        let code = entry.code
        if images[code] != nil { return }
        if inFlight.contains(code) || waitQueue.contains(where: { $0.code == code }) { return }
        if loadFromDisk(code) { return }
        if iconURLs[code] == nil, let failed = failedAt[code],
           Date().timeIntervalSince1970 - failed < retryInterval {
            return // looked recently, page had no real icon – don't hammer Apple
        }
        enqueue(entry)
    }

    /// Warm-up for a whole list (e.g. the Top-Betas on the home screen).
    func prefetch(_ entries: [BetaEntry]) {
        for entry in entries {
            ensureLoaded(entry)
        }
    }

    /// The live checker already fetched the join page and found an icon
    /// URL on it – adopt it instead of fetching the page a second time.
    func adopt(iconURL: URL, for code: String) {
        if images[code] != nil { return }
        if loadFromDisk(code) { return }
        if iconURLs[code] != iconURL.absoluteString {
            iconURLs[code] = iconURL.absoluteString
            saveIndex()
        }
        failedAt[code] = nil
        // Already queued or running? That fetch reads the stored URL first.
        guard !inFlight.contains(code), !waitQueue.contains(where: { $0.code == code }) else { return }
        enqueue(BetaEntry(name: "", developer: "", code: code, category: "", status: .unknown, isTop: false, desc: ""))
    }

    // MARK: - Queue

    private func enqueue(_ entry: BetaEntry) {
        if runningCount < maxConcurrent {
            start(entry)
        } else if waitQueue.count < maxQueued {
            waitQueue.append(entry)
        }
    }

    private func start(_ entry: BetaEntry) {
        let code = entry.code
        guard !inFlight.contains(code) else { return }
        inFlight.insert(code)
        runningCount += 1
        Task { [weak self] in
            guard let self else { return }
            await self.fetch(entry)
            await MainActor.run {
                self.inFlight.remove(code)
                self.runningCount -= 1
                if !self.waitQueue.isEmpty {
                    let next = self.waitQueue.removeFirst()
                    self.start(next)
                }
            }
        }
    }

    // MARK: - Fetching

    private func fetch(_ entry: BetaEntry) async {
        let code = entry.code
        // 1) Known icon URL? Download the image directly.
        let storedURLString = await MainActor.run { self.iconURLs[code] }
        if let urlString = storedURLString,
           let url = URL(string: urlString) {
            if await downloadImage(from: url, code: code) { return }
            // Stored URL went stale – fall through and re-read the page once.
        }
        // 2) Read the join page and parse the icon URL out of it.
        guard let html = await Self.fetchJoinPageHTML(for: entry) else {
            await markFailed(code)
            return
        }
        guard let iconURL = Self.parseIconURL(fromHTML: html) else {
            await markFailed(code)
            return
        }
        await MainActor.run {
            self.iconURLs[code] = iconURL.absoluteString
            self.failedAt[code] = nil
            self.saveIndex()
        }
        if await downloadImage(from: iconURL, code: code) { return }
        // The resized rendition failed – try the original og:image URL once.
        if let original = Self.parseIconURL(fromHTML: html, resized: false),
           original != iconURL,
           await downloadImage(from: original, code: code) { return }
        await markFailed(code)
    }

    private func downloadImage(from url: URL, code: String) async -> Bool {
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 { return false }
            guard let image = UIImage(data: data) else { return false }
            saveToDisk(data, code: code)
            await MainActor.run { self.images[code] = image }
            return true
        } catch {
            return false
        }
    }

    private func markFailed(_ code: String) async {
        await MainActor.run {
            self.failedAt[code] = Date().timeIntervalSince1970
            self.saveIndex()
        }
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

    /// Extracts the app icon URL from the join page HTML.
    /// Only URLs on Apple's mzstatic CDN count as real app icons.
    /// With `resized` the wide share-banner rendition (…/1920x1080ia-80.png)
    /// is rewritten to a crisp square 512x512 rendition of the same icon.
    static func parseIconURL(fromHTML html: String, resized: Bool = true) -> URL? {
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

    // MARK: - Disk cache

    private var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("BetaDropIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func diskURL(for code: String) -> URL {
        cacheDirectory.appendingPathComponent("\(code).png")
    }

    @discardableResult
    private func loadFromDisk(_ code: String) -> Bool {
        let url = diskURL(for: code)
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return false }
        DispatchQueue.main.async { self.images[code] = image }
        return true
    }

    private func saveToDisk(_ data: Data, code: String) {
        try? data.write(to: diskURL(for: code), options: .atomic)
    }

    // MARK: - Index persistence (icon URLs + failed lookups)

    private struct Index: Codable {
        var urls: [String: String] = [:]
        var failed: [String: TimeInterval] = [:]
    }

    private func loadIndex() {
        guard let data = UserDefaults.standard.data(forKey: indexKey),
              let index = try? JSONDecoder().decode(Index.self, from: data) else { return }
        iconURLs = index.urls
        failedAt = index.failed
    }

    private func saveIndex() {
        let index = Index(urls: iconURLs, failed: failedAt)
        if let data = try? JSONEncoder().encode(index) {
            UserDefaults.standard.set(data, forKey: indexKey)
        }
    }
}

// MARK: - Icon view (real icon when available, letter tile as honest fallback)

struct BetaIconView: View {
    let entry: BetaEntry
    var size: CGFloat = 46
    @ObservedObject private var store = IconStore.shared

    var body: some View {
        Group {
            if let image = store.images[entry.code] {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    )
            } else {
                BetaTile(entry: entry, size: size)
            }
        }
        .task(id: entry.code) {
            store.ensureLoaded(entry)
        }
    }
}
