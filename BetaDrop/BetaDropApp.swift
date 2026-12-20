import SwiftUI

@main
struct BetaDropApp: App {
    @StateObject private var catalog = CatalogStore()
    @StateObject private var favorites = FavoritesStore()
    @StateObject private var liveChecker = LiveChecker()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(catalog)
                .environmentObject(favorites)
                .environmentObject(liveChecker)
                .preferredColorScheme(.dark)
                .tint(DropPalette.accent)
        }
    }
}
