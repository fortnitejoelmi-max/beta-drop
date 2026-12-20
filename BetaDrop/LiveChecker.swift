import Foundation

/// Reads the real TestFlight join page on device and derives the current
/// slot status from the page text Apple itself renders. Nothing is guessed:
/// if no known marker is found, the result stays "failed"/unknown.
final class LiveChecker: ObservableObject {
    @Published private(set) var results: [String: LiveResult] = [:]
    @Published private(set) var isCheckingAll = false
    @Published private(set) var progressDone = 0
    @Published private(set) var progressTotal = 0

    private var checkAllTask: Task<Void, Never>?

    func result(for code: String) -> LiveResult {
        results[code] ?? LiveResult(status: .unchecked, checkedAt: nil)
    }

    func check(_ entry: BetaEntry) {
        Task { await performCheck(entry) }
    }

    func checkAll(_ list: [BetaEntry]) {
        checkAllTask?.cancel()
        isCheckingAll = true
        progressDone = 0
        progressTotal = list.count
        checkAllTask = Task { [weak self] in
            guard let self else { return }
            for entry in list {
                if Task.isCancelled { break }
                await self.performCheck(entry)
                await MainActor.run { self.progressDone += 1 }
                try? await Task.sleep(nanoseconds: 150_000_000)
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
        let status = await Self.fetchStatus(for: entry)
        await MainActor.run {
            self.results[entry.code] = LiveResult(status: status, checkedAt: Date())
        }
    }

    private static func fetchStatus(for entry: BetaEntry) async -> LiveStatus {
        var request = URLRequest(url: entry.joinURL)
        request.timeoutInterval = 20
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1",
                         forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                return .closed
            }
            guard let html = String(data: data, encoding: .utf8) else { return .failed }
            return parse(html)
        } catch {
            return .failed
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
}
