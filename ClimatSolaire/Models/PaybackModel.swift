//
//  PaybackModel.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation

/// Données téléchargées pour F3 : ensoleillement du lieu (NASA POWER) + tarif CRE.
struct PaybackData {
    let irradiance: [MonthlyIrradiance]
    let tariff: ElectricityTariff
}

/// View model de la fonctionnalité 3 (MVVM) : charge les données, garde les hypothèses
/// modifiables par l'utilisateur et lance la simulation (calculs purs dans PaybackMath).
@MainActor @Observable
final class PaybackModel {
    private(set) var state: LoadState<PaybackData> = .idle
    /// Incrémenté quand l'ensoleillement vient du cache → toast « Données en cache ».
    private(set) var cacheHits = 0

    // MARK: Hypothèses modifiables (exigées par le sujet)
    /// L'utilisateur a-t-il saisi le montant de son propre devis ?
    var usesCustomQuote = false
    var customQuote: Double = 7_500
    /// Part de la production consommée sur place (0…1).
    var selfConsumptionRate = Constants.Payback.defaultSelfConsumption
    /// Évolution annuelle du prix de l'électricité.
    var priceGrowth = Constants.Payback.defaultPriceGrowth

    private let solarService: any SolarResourceService
    private let tariffService: any TariffService
    /// Le tarif CRE ne dépend pas du lieu : on le garde après le premier chargement.
    @ObservationIgnored private var cachedTariff: ElectricityTariff?

    /// Services injectables (faux services dans les aperçus et les tests).
    init(solarService: (any SolarResourceService)? = nil,
         tariffService: (any TariffService)? = nil) {
        self.solarService = solarService ?? PowerService()
        self.tariffService = tariffService ?? CRETariffService()
    }

    func load(for place: Place) async {
        state = .loading
        do {
            let tariff: ElectricityTariff
            if let cachedTariff {
                tariff = cachedTariff
            } else {
                tariff = try await tariffService.currentBaseTariff(
                    subscribedPowerKVA: Constants.Payback.subscribedPowerKVA)
                cachedTariff = tariff
            }
            let solar = try await solarService.monthlyIrradiance(latitude: place.latitude,
                                                                 longitude: place.longitude)
            state = .loaded(PaybackData(irradiance: solar.value, tariff: tariff))
            if solar.fromCache { cacheHits += 1 }
        } catch is CancellationError {
            // lieu changé pendant le chargement : la nouvelle tâche prend le relais
        } catch let error as NetworkError where error.isCancellation {
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: Calculs (délégués aux fonctions pures)

    /// Prix de référence d'une installation de cette puissance (interpolation).
    func referenceCost(peakPowerKWc: Double) -> Double {
        PaybackMath.installationCost(peakPowerKWc: peakPowerKWc,
                                     referencePoints: Constants.Payback.priceReferencePoints)
    }

    /// Montant investi : le devis de l'utilisateur, sinon le prix de référence.
    func investment(peakPowerKWc: Double) -> Double {
        usesCustomQuote ? customQuote : referenceCost(peakPowerKWc: peakPowerKWc)
    }

    /// Active ou désactive la saisie du devis ; on part du prix de référence arrondi.
    func setUsesCustomQuote(_ isOn: Bool, peakPowerKWc: Double) {
        if isOn && !usesCustomQuote {
            customQuote = (referenceCost(peakPowerKWc: peakPowerKWc) / 100).rounded() * 100
        }
        usesCustomQuote = isOn
    }

    /// Production de F2 + prix CRE + hypothèses → simulation sur 25 ans.
    func result(for data: PaybackData, peakPowerKWc: Double) -> PaybackResult {
        let production = SolarMath.estimate(peakPowerKWc: peakPowerKWc,
                                            irradiance: data.irradiance,
                                            performanceRatio: Constants.Solar.performanceRatio).annualKWh
        let inputs = PaybackInputs(
            investment: investment(peakPowerKWc: peakPowerKWc),
            annualProductionKWh: production,
            selfConsumptionRate: selfConsumptionRate,
            electricityPrice: data.tariff.pricePerKWhTTC,
            priceGrowth: priceGrowth,
            feedInTariff: Constants.Payback.feedInTariff,
            feedInIndexation: Constants.Payback.feedInIndexation,
            feedInContractYears: Constants.Payback.feedInContractYears,
            degradation: Constants.Payback.panelDegradation,
            horizonYears: Constants.Payback.horizonYears)
        return PaybackMath.simulate(inputs)
    }

    /// Réponse en une phrase : « en combien d'années ? ».
    func answer(for result: PaybackResult) -> String {
        if let years = result.paybackYears {
            return "L'installation serait amortie en \(years.fr(1)) ans environ, "
                 + "avec un gain d'environ \(result.firstYear.gain.fr(0)) € la première année."
        }
        return "Avec ces hypothèses, l'installation ne serait pas amortie "
             + "en \(Constants.Payback.horizonYears) ans."
    }
}
