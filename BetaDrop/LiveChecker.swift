import Foundation

/// Reads the real TestFlight join page on device and derives the current
/// slot status from the page text Apple itself renders. Nothing is guessed:
/// if no known marker is found, the result stays "failed"/unknown.
///
/// Results are persisted (status + check time per join code), so the last
/// known status is still shown on the next app launch. The same page fetch
/// also yields the beta's real app icon URL, which is handed to IconStore.
///
/// Check-all runs sequentially in small steps (batching): one page at a
/// time with a pause in between. If many checks in a row fail, Apple is
/// most likely throttling – the run slows down and `throttleSuspected`
/// is set so the UI can say so honestly instead of faking results.
final class LiveChecker: ObservableObject {
    @Published private(set) var results: [String: LiveResult] = [:]
    @Published private(set) var isCheckingAll = false
    @Published private(set) var progressDone = 0
    @Published private(set) var progressTotal = 0
    @Published private(set) var throttleSuspected = false

    private var checkAllTask: Task<Void, Never>?
    private var consecutiveFailures = 0

    private let persistKey = "betadrop.liveResults.v1"

    init() {
        loadPersisted()
    }

    func result(for code: String) -> LiveResult {
        results[code] ?? LiveResult(status: .unchecked, checkedAt: nil)
    }

    func check(_ entry: BetaEntry) {
        Task { await performCheck(entry) }
    }

    func checkAll(_ list: [BetaEntry]) {
        checkAllTask?.cancel()
        isCheckingAll = true
        throttleSuspected = false
        consecutiveFailures = 0
        progressDone = 0
        progressTotal = list.count
        checkAllTask = Task { [weak self] in
            guard let self else { return }
            for entry in list {
                if Task.isCancelled { break }
                await self.performCheck(entry)
                await MainActor.run {
                    self.progressDone += 1
                    // Slow down noticeably once Apple seems to throttle.
                    if self.consecutiveFailures >= 5 {
                        self.throttleSuspected = true
                    }
                }
                let pause: UInt64 = await MainActor.run {
                    self.throttleSuspected ? 900_000_000 : 250_000_000
                }
                try? await Task.sleep(nanoseconds: pause)
            }
            await MainActor.run { self.isCheckingAll = false }
        }
    }

    func cancelCheckAll() {
        checkAllTask?.cancel()
        isCheckingAll = false
    }

    private func performCheck(_ entry: BetaEntry) async {
        await MainActor.run {
            self.results[entry.code] = LiveResult(status: .checking, checkedAt: self.results[entry.code]?.checkedAt)
        }
        let (status, iconURL) = await Self.fetchStatus(for: entry)
        if let iconURL {
            await MainActor.run {
                IconStore.shared.adopt(iconURL: iconURL, for: entry.code)
            }
        }
        await MainActor.run {
            self.results[entry.code] = LiveResult(status: status, checkedAt: Date())
            if status == .failed {
                self.consecutiveFailures += 1
            } else {
                self.consecutiveFailures = 0
            }
            self.persist()
        }
    }

    private static func fetchStatus(for entry: BetaEntry) async -> (LiveStatus, URL?) {
        var request = URLRequest(url: entry.joinURL)
        request.timeoutInterval = 20
        request.setValue(IconStore.userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                return (.closed, nil)
            }
            guard let html = String(data: data, encoding: .utf8) else { return (.failed, nil) }
            return (parse(html), IconStore.parseIconURL(fromHTML: html, catalogName: entry.name))
        } catch {
            return (.failed, nil)
        }
    }

    private static func parse(_ html: String) -> LiveStatus {
        if html.contains("This beta is full") {
            return .full
        }
        let closedMarkers = [
            "isn’t accepting any new testers",
            "isn't accepting any new testers",
            "not accepting any new testers",
            "isn’t currently accepting testers",
            "isn't currently accepting testers",
            "no longer accepting testers",
        ]
        for marker in closedMarkers where html.contains(marker) {
            return .closed
        }
        let openMarkers = [
            "View in TestFlight",
            "Start Testing",
            "Step 1",
            "Get TestFlight",
            "To join the beta",
            "Join the beta",
        ]
        for marker in openMarkers where html.contains(marker) {
            return .open
        }
        return .failed
    }

    // MARK: - Persistence (last known status survives app restarts)

    private struct StoredResult: Codable {
        var statusRaw: Int
        var checkedAt: Date
    }

    private static func rawValue(for status: LiveStatus) -> Int? {
        switch status {
        case .open: return 1
        case .full: return 2
        case .closed: return 3
        case .failed: return 4
        case .unchecked, .checking: return nil
        }
    }

    private static func status(forRaw raw: Int) -> LiveStatus? {
        switch raw {
        case 1: return .open
        case 2: return .full
        case 3: return .closed
        case 4: return .failed
        default: return nil
        }
    }

    private func persist() {
        var stored: [String: StoredResult] = [:]
        for (code, result) in results {
            guard let raw = Self.rawValue(for: result.status), let date = result.checkedAt else { continue }
            stored[code] = StoredResult(statusRaw: raw, checkedAt: date)
        }
        if let data = try? JSONEncoder().encode(stored) {
            UserDefaults.standard.set(data, forKey: persistKey)
        }
    }

    private func loadPersisted() {
        guard let data = UserDefaults.standard.data(forKey: persistKey),
              let stored = try? JSONDecoder().decode([String: StoredResult].self, from: data) else { return }
        var loaded: [String: LiveResult] = [:]
        for (code, item) in stored {
            guard let status = Self.status(forRaw: item.statusRaw) else { continue }
            loaded[code] = LiveResult(status: status, checkedAt: item.checkedAt)
        }
        results = loaded
    }
}
