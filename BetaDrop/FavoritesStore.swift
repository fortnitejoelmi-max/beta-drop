import Foundation

/// Locally persisted favorites ("Merkliste"). Favorites also form the
/// watchlist of the Live tab. In -UITestMode the store is seeded in memory
/// with real catalog entries and never writes to disk.
final class FavoritesStore: ObservableObject {
    @Published private(set) var codes: [String] = []

    private let defaultsKey = "betadrop.favorites.v1"
    private let testMode = LaunchArgs.isUITestMode

    init() {
        if testMode {
            // Real catalog codes (WhatsApp, Grok, Telegram) so QA screenshots
            // show the genuine first-run Live/favorites content.
            codes = ["YcmGWyxV", "ZNTJK731", "u6iogfd0"]
        } else if let saved = UserDefaults.standard.array(forKey: defaultsKey) as? [String] {
            codes = saved
        }
    }

    func isFavorite(_ code: String) -> Bool {
        codes.contains(code)
    }

    func toggle(_ code: String) {
        if let idx = codes.firstIndex(of: code) {
            codes.remove(at: idx)
        } else {
            codes.insert(code, at: 0)
        }
        persist()
    }

    func remove(_ code: String) {
        codes.removeAll { $0 == code }
        persist()
    }

    private func persist() {
        guard !testMode else { return }
        UserDefaults.standard.set(codes, forKey: defaultsKey)
    }
}
