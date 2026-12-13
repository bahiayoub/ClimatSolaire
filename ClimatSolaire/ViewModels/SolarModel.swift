//
//  SolarModel.swift
//  ClimatSolaire
//
//  Created by tplocal on 13/12/2026.
//

import Foundation

/// View model de la fonctionnalité 2 (MVVM) : charge l'ensoleillement,
/// calcule l'estimation (via SolarMath) et prépare la phrase-réponse.
@MainActor @Observable
final class SolarModel {
    private(set) var state: LoadState<[MonthlyIrradiance]> = .idle
    /// Incrémenté quand la réponse vient du cache → toast « Données en cache ».
    private(set) var cacheHits = 0

    private let service: any SolarResourceService

    /// Service injectable (faux service dans les aperçus et les tests).
    init(service: (any SolarResourceService)? = nil) {
        self.service = service ?? PowerService()
    }

    func load(for place: Place) async {
        state = .loading
        do {
            let result = try await service.monthlyIrradiance(latitude: place.latitude,
                                                             longitude: place.longitude)
            state = .loaded(result.value)
            if result.fromCache { cacheHits += 1 }
        } catch is CancellationError {
            // lieu changé pendant le chargement : la nouvelle tâche prend le relais
        } catch let error as NetworkError where error.isCancellation {
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Production estimée pour une puissance donnée (calcul pur dans SolarMath).
    func estimate(irradiance: [MonthlyIrradiance], peakPowerKWc: Double) -> SolarEstimate {
        SolarMath.estimate(peakPowerKWc: peakPowerKWc,
                           irradiance: irradiance,
                           performanceRatio: Constants.Solar.performanceRatio)
    }

    /// Réponse en une phrase à la question de F2.
    func answer(for estimate: SolarEstimate, placeName: String) -> String {
        "À \(placeName), une installation de \(estimate.peakPowerKWc.fr(1)) kWc "
        + "produirait environ \(estimate.annualKWh.fr(0)) kWh par an."
    }
}
