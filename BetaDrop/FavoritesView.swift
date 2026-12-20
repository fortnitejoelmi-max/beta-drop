import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject private var catalog: CatalogStore
    @EnvironmentObject private var favorites: FavoritesStore
    @EnvironmentObject private var liveChecker: LiveChecker

    private var favoriteEntries: [BetaEntry] {
        favorites.codes.compactMap { catalog.entry(forCode: $0) }
    }

    var body: some View {
        ZStack {
            AppBackdrop()
            if catalog.isLoading {
                ProgressView()
            } else if favoriteEntries.isEmpty {
                VStack {
                    Spacer()
                    EmptyStateView(
                        icon: "star",
                        title: "Noch nichts gemerkt",
                        message: "Tippe bei einer Beta auf den Stern. Gemerkte Betas landen hier und im Live-Tracker."
                    )
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(favoriteEntries) { entry in
                            NavigationLink {
                                DetailView(entry: entry)
                            } label: {
                                BetaRow(entry: entry, liveResult: liveChecker.result(for: entry.code))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    favorites.remove(entry.code)
                                } label: {
                                    Label("Entfernen", systemImage: "star.slash")
                                }
                            }
                        }
                        Text("Gemerke Betas erscheinen automatisch im Live-Tracker.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle("Gemerkt")
    }
}
