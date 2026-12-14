//
//  PaybackMath.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation


// Calculs PURS de la F3 (3.3) : ni swift ni reseau

/// Tarif réglementé « Base » de la CRE pour une puissance souscrite.
struct ElectricityTariff: Codable, Hashable {
    let subscribedPowerKVA: Int
    let pricePerKWhTTC: Double     // part variable (€/kWh, TTC)
    let annualFixedTTC: Double     // abonnement (€/an, TTC) — non modifié par les panneaux
    let startDate: String?
    let endDate: String?           // nul ou vide = tarif en vigueur
}

/// Toutes les hypothèses d'une simulation (modifiables par l'utilisateur ou constantes).
struct PaybackInputs: Hashable {
    var investment: Double             // € (devis ou prix de référence)
    var annualProductionKWh: Double    // production de la 1re année (F2)
    var selfConsumptionRate: Double    // 0…1 : part de la production consommée sur place
    var electricityPrice: Double       // €/kWh la 1re année (CRE)
    var priceGrowth: Double            // évolution annuelle du prix de l'electricite
    var feedInTariff: Double           // €/kWh pour le surplus injecté
    var feedInIndexation: Double       // indexation annuelle du tarif de rachat
    var feedInContractYears: Int       // duree du contrat de rachat
    var degradation: Double            // perte de production / an
    var horizonYears: Int              // durée de l'étude
}

/// Bilan d'une année.
struct PaybackYear: Hashable, Identifiable {
    let year: Int
    let productionKWh: Double
    let savings: Double          // € économisés grâce à l'autoconsommation
    let sales: Double            // € gagnés en revendant le surplus
    let cumulativeGain: Double   // total des gains depuis l'installation
    var gain: Double { savings + sales }
    var id: Int { year }
}

/// Résultat complet affiché par l'écran F3.
struct PaybackResult: Hashable {
    let investment: Double
    let years: [PaybackYear]
    /// Temps de retour en années (nil si l'installation n'est pas amortie sur la durée étudiée).
    let paybackYears: Double?

    var firstYear: PaybackYear { years[0] }
    var totalGain: Double { years.last?.cumulativeGain ?? 0 }
    /// Bénéfice sur toute la durée : gains cumulés − investissement.
    var netGain: Double { totalGain - investment }
}

enum PaybackMath {

    /// Prix au kWc pour une puissance donnée, par interpolation linéaire entre les points
    /// de référence ; en dehors de la plage, on garde la valeur du point le plus proche.
    static func pricePerKWc(for kWc: Double,
                            referencePoints: [(kWc: Double, eurosPerKWc: Double)]) -> Double {
        let points = referencePoints.sorted { $0.kWc < $1.kWc }
        guard let first = points.first, let last = points.last else { return 0 }
        if kWc <= first.kWc { return first.eurosPerKWc }
        if kWc >= last.kWc { return last.eurosPerKWc }
        for (a, b) in zip(points, points.dropFirst()) where kWc <= b.kWc {
            let t = (kWc - a.kWc) / (b.kWc - a.kWc)
            return a.eurosPerKWc + t * (b.eurosPerKWc - a.eurosPerKWc)
        }
        return last.eurosPerKWc
    }

    /// Prix de référence d'une installation complète (€).
    static func installationCost(peakPowerKWc: Double,
                                 referencePoints: [(kWc: Double, eurosPerKWc: Double)]) -> Double {
        pricePerKWc(for: peakPowerKWc, referencePoints: referencePoints) * peakPowerKWc
    }

    /// Simulation année par année :
    /// - production(n) = production × (1 − dégradation)^(n−1)
    /// - économies(n)  = production autoconsommée × prix du kWh × (1 + hausse)^(n−1)
    /// - ventes(n)     = production injectée × tarif de rachat × (1 + indexation)^(n−1),
    ///                   uniquement pendant le contrat de rachat (20 ans).
    static func simulate(_ inputs: PaybackInputs) -> PaybackResult {
        var cumulative = 0.0
        var years: [PaybackYear] = []
        for year in 1...max(1, inputs.horizonYears) {
            let n = Double(year - 1)
            let production = inputs.annualProductionKWh * pow(1 - inputs.degradation, n)
            let selfConsumed = production * inputs.selfConsumptionRate
            let injected = production - selfConsumed
            let savings = selfConsumed * inputs.electricityPrice * pow(1 + inputs.priceGrowth, n)
            let sales = year <= inputs.feedInContractYears
                ? injected * inputs.feedInTariff * pow(1 + inputs.feedInIndexation, n)
                : 0
            cumulative += savings + sales
            years.append(PaybackYear(year: year, productionKWh: production,
                                     savings: savings, sales: sales,
                                     cumulativeGain: cumulative))
        }
        return PaybackResult(investment: inputs.investment,
                             years: years,
                             paybackYears: paybackYears(years, investment: inputs.investment))
    }

    /// Temps de retour : première année où les gains cumulés dépassent l'investissement,
    /// avec interpolation linéaire à l'intérieur de cette année (ex. 11,4 ans).
    static func paybackYears(_ years: [PaybackYear], investment: Double) -> Double? {
        guard investment > 0 else { return 0 }
        var previous = 0.0
        for year in years {
            if year.cumulativeGain >= investment {
                let fraction = year.gain > 0 ? (investment - previous) / year.gain : 0
                return Double(year.year - 1) + fraction
            }
            previous = year.cumulativeGain
        }
        return nil
    }

    /// Tarif en vigueur : celui qui n'a pas de date de fin. S'il y en a plusieurs (ou aucun),
    /// on garde celui qui a commencé le plus tard.
    static func currentTariff(_ tariffs: [ElectricityTariff]) -> ElectricityTariff? {
        let open = tariffs.filter { ($0.endDate ?? "").isEmpty }
        let candidates = open.isEmpty ? tariffs : open
        return candidates.max { ($0.startDate ?? "") < ($1.startDate ?? "") }
    }

    /// « 0,1952 » (format français) ou « 0.1952 » → 0.1952.
    /// Double("0,1952") renvoie nil : piège signalé par le sujet.
    static func parseDecimal(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces)
                   .replacingOccurrences(of: ",", with: "."))
    }
}
