import SwiftUI

struct CategoriesView: View {
    @EnvironmentObject private var catalog: CatalogStore

    var body: some View {
        ZStack {
            AppBackdrop()
            if catalog.isLoading {
                ProgressView()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(catalog.categoryNames, id: \.self) { category in
                            NavigationLink {
                                BetaListView(title: category, entries: catalog.entries(forCategory: category))
                            } label: {
                                categoryRow(category)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle("Kategorien")
    }

    private func categoryRow(_ category: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(DropPalette.tileGradient(for: category))
                    .frame(width: 42, height: 42)
                Image(systemName: CategoryStyle.icon(for: category))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(category)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text("\(catalog.count(forCategory: category))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: 18)
        .contentShape(Rectangle())
    }
}
