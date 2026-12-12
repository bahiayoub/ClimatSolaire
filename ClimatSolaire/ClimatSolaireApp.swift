import SwiftUI

@main
struct ClimatSolaireApp: App {
    @State private var locationStore = LocationStore()
    @State private var favoritesStore = FavoritesStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(locationStore)
                .environment(favoritesStore)
        }
    }
}
