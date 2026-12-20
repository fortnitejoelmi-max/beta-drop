import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var catalog: CatalogStore
    @EnvironmentObject private var liveChecker: LiveChecker
    @State private var query = ""
    @State private var results: [BetaEntry] = []
    @State private var selectedCategory: String? = nil
    @FocusState private var searchFocused: Bool

    private let quickTerms = ["WhatsApp", "Telegram", "Gemini", "Grok", "TikTok", "Signal", "Minecraft", "Notion"]

    private var filterCategories: [String] {
        ["AI", "Games", "Messaging", "Social", "Productivity", "Utilities", "Sonstige"]
            .filter { catalog.count(forCategory: $0) > 0 }
    }

    var body: some View {
        ZStack {
            AppBackdrop()
            VStack(spacing: 12) {
                searchBar
                categoryChips
                resultsArea
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .navigationTitle("Suche")
        .onTapGesture { searchFocused = false }
        .onChange(of: query) { _, _ in scheduleSearch() }
        .onChange(of: selectedCategory) { _, _ in scheduleSearch() }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("App, Entwickler oder Stichwort …", text: $query)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: 18)
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(label: "Alle", isActive: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(filterCategories, id: \.self) { category in
                    chip(label: category, isActive: selectedCategory == category) {
                        selectedCategory = (selectedCategory == category) ? nil : category
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(label: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .glassEffect(
                    isActive ? .regular.tint(DropPalette.accent.opacity(0.45)) : .regular,
                    in: .capsule
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var resultsArea: some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty && selectedCategory == nil {
            VStack(alignment: .leading, spacing: 12) {
                Text("Schnellzugriff")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                FlowChips(terms: quickTerms) { term in
                    query = term
                    searchFocused = false
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if results.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "Nichts gefunden",
                message: "Für „\(query)“ gibt es keine Beta im Katalog. Tipp: Der Live-Check in der Detailansicht zeigt den echten Status."
            )
            .padding(.horizontal, -16)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    if results.count > 1 {
                        CheckAllBar(entries: results)
                    }
                    if results.count >= 400 {
                        Text("Über 400 Treffer – zeige die ersten 400. Verfeinere die Suche für genauere Ergebnisse.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(results) { entry in
                        NavigationLink {
                            DetailView(entry: entry)
                        } label: {
                            BetaRow(entry: entry, liveResult: liveChecker.result(for: entry.code))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func scheduleSearch() {
        let currentQuery = query
        let currentCategory = selectedCategory
        Task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard currentQuery == query, currentCategory == selectedCategory else { return }
            if currentQuery.trimmingCharacters(in: .whitespaces).isEmpty, currentCategory == nil {
                results = []
            } else if currentQuery.trimmingCharacters(in: .whitespaces).isEmpty, let currentCategory {
                results = Array(catalog.entries(forCategory: currentCategory).prefix(400))
            } else {
                results = catalog.search(currentQuery, category: currentCategory)
            }
        }
    }
}

/// Simple wrapping chip row for the quick terms.
struct FlowChips: View {
    let terms: [String]
    let onTap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(terms, id: \.self) { term in
                Button {
                    onTap(term)
                } label: {
                    Text(term)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .glassPill()
                }
                .buttonStyle(.plain)
            }
        }
    }
}
