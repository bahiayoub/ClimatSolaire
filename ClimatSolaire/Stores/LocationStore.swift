import Observation

/// Le lieu partagé par les quatre fonctionnalités.
/// Créé une seule fois dans `ClimatSolaireApp`, injecté avec `.environment(...)`
/// et lu dans les vues avec `@Environment(LocationStore.self)`.
@MainActor
@Observable
final class LocationStore {
    /// `private(set)` : seule la méthode `select` peut modifier le lieu.
    private(set) var selectedPlace: Place?

    func select(_ place: Place) {
        selectedPlace = place
    }
}
