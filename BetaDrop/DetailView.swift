import SwiftUI

struct DetailView: View {
    let entry: BetaEntry
    @EnvironmentObject private var favorites: FavoritesStore
    @EnvironmentObject private var liveChecker: LiveChecker
    @Environment(\.openURL) private var openURL

    private var liveResult: LiveResult {
        liveChecker.result(for: entry.code)
    }

    var body: some View {
        ZStack {
            AppBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    statusCard
                    liveCard
                    if !entry.desc.isEmpty {
                        descriptionCard
                    }
                    joinButton
                    sourceNote
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(entry.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    favorites.toggle(entry.code)
                } label: {
                    Image(systemName: favorites.isFavorite(entry.code) ? "star.fill" : "star")
                        .foregroundStyle(favorites.isFavorite(entry.code) ? .yellow : .primary)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            BetaIconView(entry: entry, size: 68)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)
                    if entry.isTop {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                    }
                }
                if !entry.developer.isEmpty {
                    Text(entry.developer)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 5) {
                    Image(systemName: CategoryStyle.icon(for: entry.category))
                        .font(.system(size: 10, weight: .semibold))
                    Text(entry.category)
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(DropPalette.accent)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 24)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Status aus den Daten")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                StatusBadge(status: entry.status)
            }
            Text(entry.status.detailText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }

    private var liveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Live-Status")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                LiveBadge(result: liveResult)
            }
            if let date = liveResult.checkedAt {
                Text("Zuletzt geprüft: \(date.formatted(date: .abbreviated, time: .shortened)) Uhr")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Noch nicht live geprüft. Die Prüfung liest die echte TestFlight-Seite dieser Beta.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                liveChecker.check(entry)
            } label: {
                Label(liveResult.status == .checking ? "Wird geprüft …" : "Jetzt live prüfen",
                      systemImage: "antenna.radiowaves.left.and.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.glass)
            .disabled(liveResult.status == .checking)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }

    private var descriptionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Über diese Beta")
                .font(.subheadline.weight(.semibold))
            Text(entry.desc)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }

    private var joinButton: some View {
        VStack(spacing: 10) {
            Button {
                openURL(entry.joinURL)
            } label: {
                Label("Beta in TestFlight öffnen", systemImage: "arrow.up.forward.app.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.glassProminent)
            Button {
                favorites.toggle(entry.code)
            } label: {
                Label(favorites.isFavorite(entry.code) ? "Gemerkt – aus Liste entfernen" : "Merken & live beobachten",
                      systemImage: favorites.isFavorite(entry.code) ? "star.fill" : "star")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.glass)
        }
    }

    private var sourceNote: some View {
        Text("Der Katalog fasst öffentlich bekannte TestFlight-Links zusammen (Stand: Dezember 2026). Ob gerade Plätze frei sind, zeigt nur der Live-Status – die Daten allein können veraltet sein.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
