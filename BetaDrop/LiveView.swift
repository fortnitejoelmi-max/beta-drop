import SwiftUI

/// Live tab: the watchlist (Top-Betas + favorites) whose slot status is read
/// from the real TestFlight page on device – never guessed.
struct LiveView: View {
    @EnvironmentObject private var catalog: CatalogStore
    @EnvironmentObject private var favorites: FavoritesStore
    @EnvironmentObject private var liveChecker: LiveChecker

    private var watchlist: [BetaEntry] {
        var seen = Set<String>()
        var list: [BetaEntry] = []
        for entry in catalog.topEntries where seen.insert(entry.code).inserted {
            list.append(entry)
        }
        for code in favorites.codes {
            guard seen.insert(code).inserted, let entry = catalog.entry(forCode: code) else { continue }
            list.append(entry)
        }
        return list
    }

    var body: some View {
        ZStack {
            AppBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    headerCard
                    if catalog.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    } else if watchlist.isEmpty {
                        EmptyStateView(
                            icon: "antenna.radiowaves.left.and.right.slash",
                            title: "Noch keine Live-Betas",
                            message: "Merke Betas mit dem Stern, dann erscheinen sie hier und werden live geprüft."
                        )
                        .padding(.horizontal, -16)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(watchlist) { entry in
                                NavigationLink {
                                    DetailView(entry: entry)
                                } label: {
                                    liveRow(entry)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Live-Tracker")
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.title3)
                    .foregroundStyle(DropPalette.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Echter Status, direkt von Apple")
                        .font(.headline)
                    Text("Der Status wird von der echten TestFlight-Seite gelesen – nicht geraten.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if liveChecker.isCheckingAll {
                VStack(spacing: 8) {
                    ProgressView(value: Double(liveChecker.progressDone), total: Double(max(liveChecker.progressTotal, 1)))
                    HStack {
                        Text("\(liveChecker.progressDone) von \(liveChecker.progressTotal) geprüft")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Abbrechen") { liveChecker.cancelCheckAll() }
                            .font(.caption.weight(.semibold))
                    }
                }
            } else {
                Button {
                    liveChecker.checkAll(watchlist)
                } label: {
                    Label("Alle live prüfen", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .disabled(watchlist.isEmpty)
            }
            if liveChecker.throttleSuspected {
                Label("Apple drosselt gerade möglicherweise die Anfragen – einige Prüfungen schlagen fehl. Einfach später noch einmal prüfen.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text("Ergebnisse werden gespeichert und beim nächsten App-Start wieder angezeigt.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 24)
    }

    private func liveRow(_ entry: BetaEntry) -> some View {
        let result = liveChecker.result(for: entry.code)
        return VStack(alignment: .leading, spacing: 8) {
            BetaRow(entry: entry)
            HStack(spacing: 8) {
                LiveBadge(result: result)
                if let date = result.checkedAt {
                    Text("Geprüft um \(date.formatted(date: .omitted, time: .shortened)) Uhr")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    liveChecker.check(entry)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .padding(7)
                        .glassPill()
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 4)
        }
    }
}
