//
//  CalculationTests.swift
//  ClimatSolaireTests
//
//  Created by tplocal on 13/12/2026.
//

import Foundation
import Testing
@testable import ClimatSolaire

// MARK: - F1 : calculs de température (fonctions pures)

@MainActor
struct ClimateMathTests {

    @Test func annualMeansUsesMonth13AndSkipsIncompleteYears() {
        var t2m: [String: Double] = ["198101": 2.0, "198113": 10.5]      // moyenne annuelle fournie
        for month in 1...12 { t2m[String(format: "1982%02d", month)] = Double(month) }  // pas de mois 13
        for month in 1...11 { t2m[String(format: "1983%02d", month)] = 20 }            // année incomplète
        t2m["198413"] = -999                                                           // valeur manquante

        let years = ClimateMath.annualMeans(from: t2m)

        #expect(years.map(\.year) == [1981, 1982])
        #expect(years[0].celsius == 10.5)            // mois 13 utilisé directement
        #expect(years[1].celsius == 6.5)             // moyenne de 1…12
    }

    @Test func linearTrendFindsTheSlope() throws {
        // Droite parfaite : +0,03 °C par an → +0,3 °C par décennie.
        let points = (1981...2020).map {
            YearTemperature(year: $0, celsius: 10 + 0.03 * Double($0 - 1981))
        }
        let trend = try #require(ClimateMath.linearTrend(points))

        #expect(abs(trend.perDecade - 0.3) < 1e-9)
        #expect(abs(trend.value(at: 1981) - 10) < 1e-9)
    }

    @Test func linearTrendNeedsAtLeastTwoYears() {
        #expect(ClimateMath.linearTrend([YearTemperature(year: 2000, celsius: 12)]) == nil)
    }

    @Test func decadeComparisonAndExtremes() throws {
        // 10 années à 10 °C puis 10 années à 11 °C.
        let years = (1981...2000).map {
            YearTemperature(year: $0, celsius: $0 <= 1990 ? 10 : 11)
        }
        let summary = try #require(WarmingSummary(years: years))

        #expect(summary.decadeComparison.difference == 1.0)
        #expect(summary.coldest.celsius == 10)
        #expect(summary.warmest.celsius == 11)
        #expect(summary.relativeWarmth(of: summary.warmest) == 1)
        #expect(summary.relativeWarmth(of: summary.coldest) == 0)
    }
}

// MARK: - F2 : calculs de production (fonctions pures)

@MainActor
struct SolarMathTests {

    @Test func monthlyIrradianceNeedsTwelveValidMonths() {
        var values = Dictionary(uniqueKeysWithValues: SolarMath.monthKeys.map { ($0, 3.0) })
        #expect(SolarMath.monthlyIrradiance(from: values)?.count == 12)

        values["JUL"] = -999
        #expect(SolarMath.monthlyIrradiance(from: values) == nil)    // valeur manquante

        values["JUL"] = nil
        #expect(SolarMath.monthlyIrradiance(from: values) == nil)    // mois absent
    }

    @Test func peakPowerFromArea() {
        // 15 m² × 20 % = 3 kWc
        #expect(abs(SolarMath.peakPower(areaM2: 15, moduleEfficiency: 0.20) - 3.0) < 1e-9)
    }

    @Test func productionFormula() {
        // H = 1 kWh/m²/jour tous les mois → 365,25 kWh/m² sur un an.
        let irradiance = (1...12).map { MonthlyIrradiance(month: $0, kWhPerM2PerDay: 1) }
        let estimate = SolarMath.estimate(peakPowerKWc: 3, irradiance: irradiance, performanceRatio: 0.8)

        #expect(abs(estimate.annualIrradiance - 365.25) < 1e-9)
        #expect(abs(estimate.annualKWh - 3 * 365.25 * 0.8) < 1e-9)    // P × H × jours × PR
        #expect(abs(estimate.specificYield - 365.25 * 0.8) < 1e-9)    // par kWc
        #expect(estimate.monthly.count == 12)
    }
}

// MARK: - Lecture des réponses NASA POWER + cache (sans réseau)

@MainActor
struct PowerServiceTests {

    /// Service branché sur une réponse enregistrée, avec un cache en mémoire seulement.
    private func makeService(json: String) -> PowerService {
        let mock = MockHTTPClient { _ in (Data(json.utf8), 200) }
        return PowerService(client: APIClient(baseURL: PowerService.baseURL, http: mock),
                            cache: PowerCache(directory: nil),
                            currentYear: 2026)
    }

    @Test func decodesMonthlyTemperaturesAndUsesTheCache() async throws {
        let json = """
        {"properties": {"parameter": {"T2M": {
            "198101": 3.0, "198113": 10.0,
            "198201": 4.0, "198213": 11.0
        }}}}
        """
        let service = makeService(json: json)

        let first = try await service.annualTemperatures(latitude: 47.9, longitude: 1.9)
        #expect(first.value.map(\.year) == [1981, 1982])
        #expect(first.value.map(\.celsius) == [10.0, 11.0])
        #expect(first.fromCache == false)

        // Même requête : la réponse doit venir du cache (sujet 2.1).
        let second = try await service.annualTemperatures(latitude: 47.9, longitude: 1.9)
        #expect(second.fromCache == true)
    }

    @Test func decodesSolarClimatology() async throws {
        let months = SolarMath.monthKeys.map { "\"\($0)\": 2.0" }.joined(separator: ", ")
        let json = """
        {"properties": {"parameter": {"ALLSKY_SFC_SW_DWN": {\(months), "ANN": 2.0}}}}
        """
        let result = try await makeService(json: json).monthlyIrradiance(latitude: 47.9, longitude: 1.9)

        #expect(result.value.count == 12)
        #expect(result.value.allSatisfy { $0.kWhPerM2PerDay == 2.0 })
    }

    @Test func missingParameterIsADecodingError() async {
        let json = #"{"properties": {"parameter": {"AUTRE": {"JAN": 1.0}}}}"#
        let service = makeService(json: json)

        await #expect(throws: NetworkError.self) {
            _ = try await service.monthlyIrradiance(latitude: 47.9, longitude: 1.9)
        }
    }
}
