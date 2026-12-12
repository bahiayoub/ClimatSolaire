//
//  ClimateMath.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

// Calculs PURS de la fonctionnalité 1 (sujet 3.3) :
// aucune dépendance à SwiftUI ni au réseau → testables facilement.

/// Température moyenne d'une année.
struct YearTemperature: Codable, Hashable, Identifiable {
    let year: Int
    let celsius: Double
    var id: Int { year }
}

/// Droite de tendance y = a·année + b (régression linéaire).
struct LinearTrend: Hashable {
    let slope: Double       // °C par an
    let intercept: Double

    func value(at year: Int) -> Double { intercept + slope * Double(year) }
    var perDecade: Double { slope * 10 }
}

enum ClimateMath {
    /// NASA POWER indique une valeur manquante par -999.
    static let missingValue = -999.0

    /// Clés NASA POWER « AAAAMM » → une température moyenne par année.
    /// Le mois « 13 » est la moyenne annuelle calculée par la NASA ; sinon on fait
    /// la moyenne des 12 mois. Une année incomplète est ignorée.
    static func annualMeans(from t2m: [String: Double]) -> [YearTemperature] {
        var byYear: [Int: [Int: Double]] = [:]          // année → (mois → valeur)
        for (key, value) in t2m {
            guard key.count == 6, value > missingValue + 1,
                  let year = Int(key.prefix(4)),
                  let month = Int(key.suffix(2)) else { continue }
            byYear[year, default: [:]][month] = value
        }
        return byYear.compactMap { year, months -> YearTemperature? in
            if let annual = months[13] {
                return YearTemperature(year: year, celsius: annual)
            }
            let monthly = (1...12).compactMap { months[$0] }
            guard monthly.count == 12 else { return nil }
            return YearTemperature(year: year, celsius: monthly.reduce(0, +) / 12)
        }
        .sorted { $0.year < $1.year }
    }

    /// Régression linéaire (moindres carrés) : pente en °C/an.
    static func linearTrend(_ points: [YearTemperature]) -> LinearTrend? {
        guard points.count >= 2 else { return nil }
        let n = Double(points.count)
        let meanX = points.map { Double($0.year) }.reduce(0, +) / n
        let meanY = points.map(\.celsius).reduce(0, +) / n
        var numerator = 0.0
        var denominator = 0.0
        for point in points {
            let dx = Double(point.year) - meanX
            numerator += dx * (point.celsius - meanY)
            denominator += dx * dx
        }
        guard denominator > 0 else { return nil }
        let slope = numerator / denominator
        return LinearTrend(slope: slope, intercept: meanY - slope * meanX)
    }
}

/// Résumé affiché par l'écran F1.
struct WarmingSummary: Hashable {
    let years: [YearTemperature]
    let trend: LinearTrend

    /// nil s'il n'y a pas assez de données pour calculer une tendance.
    init?(years: [YearTemperature]) {
        guard let trend = ClimateMath.linearTrend(years) else { return nil }
        self.years = years
        self.trend = trend
    }

    var firstYear: Int { years.first!.year }
    var lastYear: Int { years.last!.year }
    var warmest: YearTemperature { years.max { $0.celsius < $1.celsius }! }
    var coldest: YearTemperature { years.min { $0.celsius < $1.celsius }! }
    var mean: Double { years.map(\.celsius).reduce(0, +) / Double(years.count) }

    /// Réchauffement sur toute la période, mesuré sur la droite de tendance
    /// (moins sensible qu'une simple différence entre deux années isolées).
    var totalChange: Double { trend.value(at: lastYear) - trend.value(at: firstYear) }

    /// Deuxième mesure proposée par le sujet : écart entre la moyenne des
    /// 10 dernières années et celle des 10 premières (moins de 20 ans → moitié/moitié).
    var decadeComparison: (first: Double, last: Double, difference: Double) {
        let count = min(10, years.count / 2)
        let first = years.prefix(count).map(\.celsius).reduce(0, +) / Double(count)
        let last = years.suffix(count).map(\.celsius).reduce(0, +) / Double(count)
        return (first, last, last - first)
    }

    /// 0 = année la plus froide, 1 = la plus chaude (pour la couleur des cartes).
    func relativeWarmth(of year: YearTemperature) -> Double {
        let range = warmest.celsius - coldest.celsius
        guard range > 0 else { return 0.5 }
        return (year.celsius - coldest.celsius) / range
    }
}
