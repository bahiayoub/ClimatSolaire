//
//  SolarMatch.swift
//  ClimatSolaire
//
//  Created by tplocal on 13/12/2026.
//

import Foundation

// Calculs PURS de la fonctionnalité 2 (sujet 3.3) : ni SwiftUI ni réseau.

/// Ensoleillement moyen d'un mois (kWh/m²/jour, plan horizontal, ciel réel).
struct MonthlyIrradiance: Codable, Hashable, Identifiable {
    let month: Int                  // 1 = janvier … 12 = décembre
    let kWhPerM2PerDay: Double
    var id: Int { month }
}

/// Production estimée d'un mois.
struct MonthlyProduction: Hashable, Identifiable {
    let month: Int
    let kWh: Double
    var id: Int { month }
}

/// Résultat complet affiché par l'écran F2.
struct SolarEstimate: Hashable {
    let peakPowerKWc: Double
    let monthly: [MonthlyProduction]
    /// Ensoleillement total sur un an (kWh/m²/an).
    let annualIrradiance: Double

    var annualKWh: Double { monthly.map(\.kWh).reduce(0, +) }
    /// Productible : kWh produits par kWc installé (à comparer avec PVGIS).
    var specificYield: Double { peakPowerKWc > 0 ? annualKWh / peakPowerKWc : 0 }
    var bestMonth: MonthlyProduction { monthly.max { $0.kWh < $1.kWh }! }
    var worstMonth: MonthlyProduction { monthly.min { $0.kWh < $1.kWh }! }
}

enum SolarMath {
    /// Clés de la climatologie NASA POWER.
    static let monthKeys = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN",
                            "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    /// Jours par mois (février moyen : 28,25 jours avec les années bissextiles).
    static let daysPerMonth: [Double] = [31, 28.25, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

    /// Dictionnaire NASA POWER → 12 valeurs mensuelles.
    /// nil si un mois manque ou vaut -999 (valeur manquante).
    static func monthlyIrradiance(from values: [String: Double]) -> [MonthlyIrradiance]? {
        var result: [MonthlyIrradiance] = []
        for (index, key) in monthKeys.enumerated() {
            guard let value = values[key], value >= 0 else { return nil }
            result.append(MonthlyIrradiance(month: index + 1, kWhPerM2PerDay: value))
        }
        return result
    }

    /// Surface → puissance crête. La puissance crête est mesurée sous 1 kW/m²,
    /// donc P (kWc) = surface (m²) × rendement du module.
    static func peakPower(areaM2: Double, moduleEfficiency: Double) -> Double {
        areaM2 * moduleEfficiency
    }

    /// E(mois) = P (kWc) × H (kWh/m²/jour) × jours × PR.
    /// H kWh/m²/jour = H « heures de plein soleil » à 1 kW/m².
    static func estimate(peakPowerKWc: Double,
                         irradiance: [MonthlyIrradiance],
                         performanceRatio: Double) -> SolarEstimate {
        let monthly = irradiance.map { month in
            let days = daysPerMonth[month.month - 1]
            return MonthlyProduction(month: month.month,
                                     kWh: peakPowerKWc * month.kWhPerM2PerDay * days * performanceRatio)
        }
        let annualIrradiance = irradiance
            .map { $0.kWhPerM2PerDay * daysPerMonth[$0.month - 1] }
            .reduce(0, +)
        return SolarEstimate(peakPowerKWc: peakPowerKWc,
                             monthly: monthly,
                             annualIrradiance: annualIrradiance)
    }
}
