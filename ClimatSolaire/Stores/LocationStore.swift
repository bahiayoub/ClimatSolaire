import Foundation
import CoreLocation
/// Lieu choisi, partagé par les 4 fonctionnalités (injecté par .environment).
@MainActor @Observable
final class LocationStore {
    private(set) var selectedPlace: Place?

    func select(_ place: Place) {
        selectedPlace = place
    }

    /// Sujet 3.1 : « le lieu peut aussi être choisi PAR DÉFAUT à partir de la
    /// position de l'appareil (si l'utilisateur l'autorise) ».
    /// Appelé au lancement. Ne fait rien si un lieu est déjà choisi ou si l'accès est refusé.
    func useDeviceLocationIfNoPlace(locationManager: LocationManager,
                                    geocoder: any GeocodingService) async {
        guard selectedPlace == nil, !locationManager.isDenied else { return }
        guard let location = try? await locationManager.currentLocation() else { return }

        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        let place = (try? await geocoder.reverse(latitude: lat, longitude: lon))
            ?? Place(name: "Ma position", latitude: lat, longitude: lon)

        // L'utilisateur a pu choisir un lieu pendant l'attente : on ne l'écrase pas.
        if selectedPlace == nil {
            selectedPlace = place
        }
    }
}
