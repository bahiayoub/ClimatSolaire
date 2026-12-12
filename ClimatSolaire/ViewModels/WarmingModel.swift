//
//  WarmingModel.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

/// View model de la fonctionnalité 1 (MVVM) :
/// charge les températures via le service, garde l'état, prépare la phrase-réponse.
@MainActor @Observable
final class WarmingModel {
    private(set) var state: LoadState<WarmingSummary> = .idle
    /// Incrémenté quand la réponse vient du cache → déclenche le toast « Données en cache ».
    private(set) var cacheHits = 0

    private let service: any ClimateService

    /// Service injectable (faux service dans les aperçus et les tests).
    init(service: (any ClimateService)? = nil) {
        self.service = service ?? PowerService()
    }

    func load(for place: Place) async {
        state = .loading
        do {
            let result = try await service.annualTemperatures(latitude: place.latitude,
                                                              longitude: place.longitude)
            guard let summary = WarmingSummary(years: result.value) else {
                state = .failed("Pas assez de données de température pour ce lieu.")
                return
            }
            state = .loaded(summary)
            if result.fromCache { cacheHits += 1 }
        } catch is CancellationError {
            // lieu changé pendant le chargement : la nouvelle tâche prend le relais
        } catch let error as NetworkError where error.isCancellation {
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Réponse en UNE phrase à « de combien ? » (sujet F1).
    func answer(for summary: WarmingSummary, placeName: String) -> String {
        let change = summary.totalChange
        let verb = change >= 0 ? "augmenté" : "baissé"
        return "À \(placeName), la température moyenne a \(verb) d'environ \(abs(change).fr()) °C "
             + "entre \(summary.firstYear) et \(summary.lastYear), "
             + "soit \(summary.trend.perDecade.fr(2, signed: true)) °C par décennie."
    }
}

/// Nombres au format français (virgule décimale), réutilisé par toutes les fonctionnalités.
extension Double {
    func fr(_ digits: Int = 1, signed: Bool = false) -> String {
        let style = FloatingPointFormatStyle<Double>.number
            .precision(.fractionLength(digits))
            .sign(strategy: signed ? .always() : .automatic)
            .locale(Locale(identifier: "fr_FR"))
        return formatted(style)
    }
}
