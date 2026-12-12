import SwiftUI

/// Liste des lieux favoris, sauvegardée sur l'appareil.
/// Persistance (cours, chap. 9) : `Place` est Codable → on l'encode en JSON
/// et on le range dans UserDefaults. Pour une petite liste, c'est plus simple
/// que SwiftData et ça survit à la fermeture de l'app.
@MainActor @Observable
final class FavoritesStore {
    private(set) var places: [Place] = []

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key = "favoritePlaces"

    /// `defaults` injectable : les tests pourront utiliser un UserDefaults séparé.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode([Place].self, from: data) {
            places = saved
        }
    }

    func contains(_ place: Place) -> Bool {
        places.contains { $0.id == place.id }
    }

    /// Ajoute le lieu s'il n'y est pas, le retire sinon (bouton étoile).
    func toggle(_ place: Place) {
        if contains(place) {
            places.removeAll { $0.id == place.id }
        } else {
            places.append(place)
        }
        save()
    }

    func remove(atOffsets offsets: IndexSet) {
        places.remove(atOffsets: offsets)
        save()
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        places.move(fromOffsets: source, toOffset: destination)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(places) {
            defaults.set(data, forKey: key)
        }
    }
}
