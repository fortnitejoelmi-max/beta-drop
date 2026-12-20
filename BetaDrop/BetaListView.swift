import SwiftUI

/// Generic lazy list of betas used by categories, "Gerade offen" and more.
struct BetaListView: View {
    let title: String
    let entries: [BetaEntry]
    @EnvironmentObject private var liveChecker: LiveChecker

    var body: some View {
        ZStack {
            AppBackdrop()
            if entries.isEmpty {
                EmptyStateView(
                    icon: "tray",
                    title: "Keine Betas",
                    message: "In dieser Auswahl sind aktuell keine Betas enthalten."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if entries.count > 1 {
                            CheckAllBar(entries: entries)
                        }
                        ForEach(entries) { entry in
                            NavigationLink {
                                DetailView(entry: entry)
                            } label: {
                                BetaRow(entry: entry, liveResult: liveChecker.result(for: entry.code))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
