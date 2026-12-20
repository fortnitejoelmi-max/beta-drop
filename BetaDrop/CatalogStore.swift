import Foundation

/// Loads the bundled catalog.json (10k+ entries) off the main thread,
/// then serves precomputed, indexed views for the UI.
final class CatalogStore: ObservableObject {
    @Published private(set) var isLoading = true
    @Published private(set) var loadFailed = false
    @Published private(set) var entries: [BetaEntry] = []

    private(set) var topEntries: [BetaEntry] = []
    private(set) var openEntries: [BetaEntry] = []
    private(set) var byCategory: [String: [BetaEntry]] = [:]
    private(set) var byCode: [String: BetaEntry] = [:]
    private var haystacks: [String] = []

    var totalCount: Int { entries.count }
    var openCount: Int { openEntries.count }
    var topCount: Int { topEntries.count }

    /// Categories in a curated display order, unknown ones appended by size.
    var categoryNames: [String] {
        let preferred = ["AI", "Games", "Messaging", "Social", "Productivity",
                         "Utilities", "Photo & Video", "Browser", "Music",
                         "Developer Tools", "Finance", "Health & Fitness",
                         "Entertainment", "Shopping", "Education", "News",
                         "Travel", "Food & Drink", "Sonstige"]
        let existing = Set(byCategory.keys)
        var ordered = preferred.filter { existing.contains($0) }
        let rest = existing.subtracting(preferred)
            .sorted { (byCategory[$0]?.count ?? 0) > (byCategory[$1]?.count ?? 0) }
        ordered.append(contentsOf: rest)
        return ordered
    }

    func count(forCategory category: String) -> Int {
        byCategory[category]?.count ?? 0
    }

    func entries(forCategory category: String) -> [BetaEntry] {
        byCategory[category] ?? []
    }

    func entry(forCode code: String) -> BetaEntry? {
        byCode[code]
    }

    init() {
        load()
    }

    private func load() {
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let parsed = Self.parse(data) else {
                await MainActor.run {
                    self.isLoading = false
                    self.loadFailed = true
                }
                return
            }
            await MainActor.run {
                self.entries = parsed
                self.topEntries = parsed.filter { $0.isTop }
                self.openEntries = parsed.filter { $0.status == .open }
                var byCat: [String: [BetaEntry]] = [:]
                var byCodeMap: [String: BetaEntry] = [:]
                var stacks: [String] = []
                stacks.reserveCapacity(parsed.count)
                for entry in parsed {
                    byCat[entry.category, default: []].append(entry)
                    byCodeMap[entry.code] = entry
                    stacks.append((entry.name + " " + entry.developer + " " + entry.category + " " + entry.desc).lowercased())
                }
                self.byCategory = byCat
                self.byCode = byCodeMap
                self.haystacks = stacks
                self.isLoading = false
            }
        }
    }

    nonisolated private static func parse(_ data: Data) -> [BetaEntry]? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any],
              let items = dict["items"] as? [[Any]] else { return nil }
        var result: [BetaEntry] = []
        result.reserveCapacity(items.count)
        for row in items {
            guard row.count == 7,
                  let name = row[0] as? String,
                  let developer = row[1] as? String,
                  let code = row[2] as? String,
                  let category = row[3] as? String,
                  let statusRaw = (row[4] as? NSNumber)?.intValue,
                  let topRaw = (row[5] as? NSNumber)?.intValue,
                  let desc = row[6] as? String else { continue }
            result.append(BetaEntry(
                name: name,
                developer: developer,
                code: code,
                category: category,
                status: BetaStatus(rawValue: statusRaw) ?? .unknown,
                isTop: topRaw == 1,
                desc: desc
            ))
        }
        return result
    }

    /// Token-based AND search across name, developer, category and description.
    func search(_ query: String, category: String? = nil, limit: Int = 400) -> [BetaEntry] {
        let tokens = query.lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return [] }
        var results: [BetaEntry] = []
        results.reserveCapacity(min(limit, 512))
        for (index, entry) in entries.enumerated() {
            if let category, entry.category != category { continue }
            let stack = haystacks[index]
            var matches = true
            for token in tokens {
                if !stack.contains(token) { matches = false; break }
            }
            if matches {
                results.append(entry)
                if results.count >= limit { break }
            }
        }
        return results
    }
}
