import Foundation
import CoreLocation

/// Un lieu choisi par l'utilisateur : par recherche, appui long sur la carte,
/// géolocalisation ou depuis les favoris.
struct Place: Codable, Hashable, Identifiable {
    let name: String
    let latitude: Double
    let longitude: Double

    /// Identifiant stable : deux lieux aux mêmes coordonnées (à 4 décimales, ~10 m) sont le même lieu.
    var id: String { String(format: "%.4f,%.4f", latitude, longitude) }

    /// Coordonnées au format MapKit / Core Location.
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

#if DEBUG
extension Place {
    static let orleans = Place(name: "Orléans", latitude: 47.9030, longitude: 1.9093)
}
#endif
