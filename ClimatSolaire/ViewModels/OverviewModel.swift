//
//  OverviewModel.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation

/// Les 4 réponses pour un lieu, réunies (écran « Mon lieu » et fiche partageable).
struct PlaceFacts {
    let warming: WarmingSummary
    let solar: SolarEstimate
    let payback: PaybackResult
    /// nil si la clé FIRMS manque ou si FIRMS n'a pas répondu : la fiche reste partageable.
    let fireCount: Int?
}

/// View model de l'écran d'accueil « Mon lieu » (MVVM).
/// Il ne refait aucun calcul : il RÉUTILISE les 4 view models des fonctionnalités
/// (mêmes services, même cache NASA POWER, mêmes réglages par défaut).
@MainActor @Observable
final class OverviewModel {
    let warming: WarmingModel
    let solar: SolarModel
    let payback: PaybackModel
    let fire: FireModel

    /// View models injectables (faux services dans les aperçus).
    init(warming: WarmingModel? = nil, solar: SolarModel? = nil,
         payback: PaybackModel? = nil, fire: FireModel? = nil) {
        self.warming = warming ?? WarmingModel()
        self.solar = solar ?? SolarModel()
        self.payback = payback ?? PaybackModel()
        self.fire = fire ?? FireModel()
    }

    // MARK: - Une valeur par tuile (nil tant que ce n'est pas chargé)

    var warmingSummary: WarmingSummary? { warming.state.value }

    func solarEstimate(peakPowerKWc: Double) -> SolarEstimate? {
        solar.state.value.map { solar.estimate(irradiance: $0, peakPowerKWc: peakPowerKWc) }
    }

    func paybackResult(peakPowerKWc: Double) -> PaybackResult? {
        payback.state.value.map { payback.result(for: $0, peakPowerKWc: peakPowerKWc) }
    }

    func fireCount(around place: Place) -> Int? {
        fire.state.value.map { fire.detections(in: $0, around: place).count }
    }

    /// Les 4 réponses, dès que les 3 premières sont prêtes (les feux sont facultatifs).
    func facts(for place: Place, peakPowerKWc: Double) -> PlaceFacts? {
        guard let warming = warmingSummary,
              let solar = solarEstimate(peakPowerKWc: peakPowerKWc),
              let payback = paybackResult(peakPowerKWc: peakPowerKWc) else { return nil }
        return PlaceFacts(warming: warming, solar: solar, payback: payback,
                          fireCount: fireCount(around: place))
    }

    /// Légende de la tuile Feux : rappelle le rayon et la période utilisés.
    var fireCaption: String {
        "points chauds à moins de \(fire.radiusKm.fr(0)) km, \(fire.periodDays) derniers jours"
    }
}

extension LoadState {
    /// Vrai si le chargement a échoué (la tuile affiche alors « Indisponible »).
    var isFailed: Bool {
        if case .failed = self { true } else { false }
    }
}
