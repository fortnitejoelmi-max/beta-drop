import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var catalog: CatalogStore
    @EnvironmentObject private var favorites: FavoritesStore
    @State private var selection: Int

    init() {
        _selection = State(initialValue: LaunchArgs.startTab)
    }

    var body: some View {
        ZStack {
            TabView(selection: $selection) {
                NavigationStack {
                    HomeView()
                }
                .tabItem { Label("Entdecken", systemImage: "sparkles") }
                .tag(0)

                NavigationStack {
                    LiveView()
                }
                .tabItem { Label("Live", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(1)

                NavigationStack {
                    CategoriesView()
                }
                .tabItem { Label("Kategorien", systemImage: "square.grid.2x2") }
                .tag(2)

                NavigationStack {
                    SearchView()
                }
                .tabItem { Label("Suche", systemImage: "magnifyingglass") }
                .tag(3)

                NavigationStack {
                    FavoritesView()
                }
                .tabItem { Label("Gemerkt", systemImage: "star") }
                .tag(4)
            }
#if QA
            VStack {
                HStack {
                    Spacer()
                    Text("QA · \(catalog.totalCount) Betas · \(favorites.codes.count) gemerkt")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.red, in: Capsule())
                        .foregroundStyle(.white)
                        .padding(.trailing, 10)
                }
                Spacer()
            }
            .allowsHitTesting(false)
#endif
        }
    }
}
