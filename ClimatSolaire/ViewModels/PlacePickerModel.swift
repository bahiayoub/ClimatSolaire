//
//  PlacePickerModel.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation
import CoreLocation

/// View model de la feuille « Choisir un lieu » (MVVM).
/// C'est LUI qui parle au GPS et à Nominatim ; les vues ne font qu'afficher
/// son état et lui transmettre les actions de l'utilisateur.
@MainActor @Observable
final class PlacePickerModel {
    // État observé par les vues
    private(set) var pin: CLLocationCoordinate2D?
    private(set) var pinnedPlace: Place?
    private(set) var isLocating = false
    private(set) var locationError: String?

    /// Partagé avec la recherche (même service, même limite de 1 requête/s).
    let geocoder: any GeocodingService
    @ObservationIgnored private let locationManager: LocationManager
    @ObservationIgnored private var namingTask: Task<Void, Never>?

    var isLocationDenied: Bool { locationManager.isDenied }

    /// Valeurs par défaut créées DANS l'init (qui est sur le MainActor) :
    /// en Swift 6, une valeur par défaut de paramètre est évaluée hors du MainActor,
    /// or LocationManager est @MainActor.
    init(geocoder: (any GeocodingService)? = nil,
         locationManager: LocationManager? = nil) {
        self.geocoder = geocoder ?? NominatimService()
        self.locationManager = locationManager ?? LocationManager()
    }

    /// Appui long sur la carte : pose l'épingle puis demande son nom.
    /// Un nouvel appui annule la demande de nom précédente.
    func dropPin(at coordinate: CLLocationCoordinate2D) {
        pin = coordinate
        pinnedPlace = nil
        namingTask?.cancel()
        namingTask = Task {
            let place = await name(latitude: coordinate.latitude,
                                   longitude: coordinate.longitude)
            if !Task.isCancelled { pinnedPlace = place }
        }
    }

    /// GPS → lieu nommé. Renvoie nil en cas d'échec (locationError est alors rempli).
    func locateMe() async -> Place? {
        isLocating = true
        locationError = nil
        defer { isLocating = false }

        do {
            let location = try await locationManager.currentLocation()
            return await name(latitude: location.coordinate.latitude,
                              longitude: location.coordinate.longitude,
                              fallback: "Ma position")
        } catch is CancellationError {
            return nil
        } catch {
            locationError = error.localizedDescription
            return nil
        }
    }

    /// Nom via Nominatim ; si impossible (réseau, mer…), on garde les coordonnées.
    private func name(latitude: Double, longitude: Double,
                      fallback: String? = nil) async -> Place {
        if let place = try? await geocoder.reverse(latitude: latitude, longitude: longitude) {
            return place
        }
        let label = fallback ?? String(format: "%.3f, %.3f", latitude, longitude)
        return Place(name: label, latitude: latitude, longitude: longitude)
    }
}
