import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var catalog: CatalogStore
    @State private var qaDetail: BetaEntry?

    var body: some View {
        ZStack {
            AppBackdrop()
            if catalog.isLoading {
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Katalog wird geladen …")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else if catalog.loadFailed {
                EmptyStateView(
                    icon: "exclamationmark.triangle",
                    title: "Katalog konnte nicht geladen werden",
                    message: "Die mitgelieferten Beta-Daten sind beschädigt. Bitte installiere die App neu."
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        statsCard
                        topSection
                        categoryPreview(category: "AI", title: "KI-Betas", subtitle: "Chatbots, Agenten, Bild- und Voice-KI")
                        categoryPreview(category: "Games", title: "Game-Betas", subtitle: "Spiele-Betas von Indie bis AAA")
                        openSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
        .navigationTitle("BetaDrop")
        .navigationDestination(item: $qaDetail) { entry in
            DetailView(entry: entry)
        }
        .onChange(of: catalog.isLoading) { _, loading in
            guard !loading, let code = LaunchArgs.openCode else { return }
            qaDetail = catalog.entry(forCode: code)
        }
    }

    private var statsCard: some View {
        HStack(spacing: 0) {
            statBlock(value: "\(catalog.totalCount)", label: "Betas")
            Divider().frame(height: 36)
            statBlock(value: "\(catalog.openCount)", label: "Offen")
            Divider().frame(height: 36)
            statBlock(value: "\(catalog.topCount)", label: "Top-Betas")
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 24)
    }

    private func statBlock(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var topSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Top-Betas", subtitle: "Die Betas, die alle haben wollen")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(catalog.topEntries) { entry in
                        NavigationLink {
                            DetailView(entry: entry)
                        } label: {
                            TopBetaCard(entry: entry)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 2)
            }
        }
    }

    private func categoryPreview(category: String, title: String, subtitle: String) -> some View {
        let all = catalog.entries(forCategory: category)
        let preview = Array(all.prefix(6))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                SectionTitle(title: title, subtitle: subtitle)
                Spacer()
                NavigationLink {
                    BetaListView(title: title, entries: all)
                } label: {
                    Text("Alle \(all.count)")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .glassPill()
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 10) {
                ForEach(preview) { entry in
                    NavigationLink {
                        DetailView(entry: entry)
                    } label: {
                        BetaRow(entry: entry)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var openSection: some View {
        let preview = Array(catalog.openEntries.prefix(8))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                SectionTitle(title: "Gerade offen", subtitle: "Laut Daten aktuell Tester gesucht")
                Spacer()
                NavigationLink {
                    BetaListView(title: "Gerade offen", entries: catalog.openEntries)
                } label: {
                    Text("Alle \(catalog.openEntries.count)")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .glassPill()
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 10) {
                ForEach(preview) { entry in
                    NavigationLink {
                        DetailView(entry: entry)
                    } label: {
                        BetaRow(entry: entry)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
