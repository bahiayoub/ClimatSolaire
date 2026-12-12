//
//  LocationManager.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import CoreLocation

/// Erreurs de localisation, avec messages en français pour l'utilisateur.
enum LocationError: LocalizedError {
    case denied
    case unavailable

    var errorDescription: String? {
        switch self {
        case .denied:
            "Accès à la position refusé. Autorisez-le dans Réglages › ClimatSolaire › Position."
        case .unavailable:
            "Position introuvable pour le moment. Réessayez dans quelques instants."
        }
    }
}

/// Enveloppe CLLocationManager pour SwiftUI (cours, chap. 11.5).
/// - @Observable : la vue suit l'état d'autorisation.
/// - Les méthodes du délégué sont `nonisolated` (CoreLocation les déclare ainsi),
///   puis on revient sur le MainActor avec `MainActor.assumeIsolated`,
///   car CoreLocation appelle le délégué sur le thread principal.
/// - `currentLocation()` transforme le système de délégué (rappels) en `async`
///   grâce à une continuation.
@MainActor @Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    private(set) var authorization: CLAuthorizationStatus = .notDetermined

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var continuation: CheckedContinuation<CLLocation, Error>?

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer // une ville suffit
        authorization = manager.authorizationStatus
    }

    /// Demande la permission si besoin, puis renvoie UNE position.
    func currentLocation() async throws -> CLLocation {
        if isDenied { throw LocationError.denied }

        // Une demande précédente encore en attente est abandonnée proprement.
        continuation?.resume(throwing: CancellationError())

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            if authorization == .notDetermined {
                manager.requestWhenInUseAuthorization() // la suite arrive dans le délégué
            } else {
                manager.requestLocation()
            }
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            authorization = status
            guard continuation != nil else { return }  // personne n'attend
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                finish(.failure(LocationError.denied))
            default:
                break                                  // l'utilisateur n'a pas encore répondu
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        MainActor.assumeIsolated {
            finish(.success(location))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didFailWithError error: Error) {
        MainActor.assumeIsolated {
            finish(.failure(LocationError.unavailable))
        }
    }

    /// Réveille la fonction `currentLocation()` en attente, une seule fois.
    private func finish(_ result: Result<CLLocation, Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}
