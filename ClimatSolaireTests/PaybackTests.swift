//
//  PaybackTests.swift
//  ClimatSolaireTests
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation
import Testing
@testable import ClimatSolaire

// MARK: - F3 : calculs de rentabilité (fonctions pures)

@MainActor
struct PaybackMathTests {

    /// Hypothèses simples : pas de dégradation, pas de hausse de prix, rachat nul.
    private func inputs(investment: Double = 2_000,
                        production: Double = 1_000,
                        selfConsumption: Double = 1,
                        price: Double = 0.20,
                        priceGrowth: Double = 0,
                        feedIn: Double = 0,
                        contractYears: Int = 20,
                        degradation: Double = 0,
                        horizon: Int = 25) -> PaybackInputs {
        PaybackInputs(investment: investment, annualProductionKWh: production,
                      selfConsumptionRate: selfConsumption, electricityPrice: price,
                      priceGrowth: priceGrowth, feedInTariff: feedIn, feedInIndexation: 0,
                      feedInContractYears: contractYears, degradation: degradation,
                      horizonYears: horizon)
    }

    @Test func pricePerKWcIsInterpolated() {
        let points = Constants.Payback.priceReferencePoints
        #expect(PaybackMath.pricePerKWc(for: 3, referencePoints: points) == 2_500)   // point exact
        #expect(PaybackMath.pricePerKWc(for: 4.5, referencePoints: points) == 2_250) // milieu de 3 et 6 kWc
        #expect(PaybackMath.pricePerKWc(for: 0.5, referencePoints: points) == 3_200) // sous la plage
        #expect(PaybackMath.pricePerKWc(for: 12, referencePoints: points) == 1_800)  // au-dessus
    }

    @Test func threeKWcCostsAbout7500Euros() {
        // Exemple du sujet : 3 kWc ≈ 2 500 €/kWc ≈ 7 500 €.
        let cost = PaybackMath.installationCost(peakPowerKWc: 3,
                                                referencePoints: Constants.Payback.priceReferencePoints)
        #expect(cost == 7_500)
    }

    @Test func simplePaybackIsInvestmentDividedByGain() throws {
        // 1 000 kWh × 0,20 € = 200 €/an → 2 000 € remboursés en 10 ans.
        let result = PaybackMath.simulate(inputs())
        #expect(abs(result.firstYear.gain - 200) < 1e-9)
        #expect(abs(try #require(result.paybackYears) - 10) < 1e-9)
        #expect(abs(result.totalGain - 200 * 25) < 1e-9)
    }

    @Test func paybackIsInterpolatedInsideTheYear() throws {
        // 2 100 € avec 200 €/an : 10 ans + la moitié de la 11e année.
        let result = PaybackMath.simulate(inputs(investment: 2_100))
        #expect(abs(try #require(result.paybackYears) - 10.5) < 1e-9)
    }

    @Test func notAmortisedGivesNil() {
        let result = PaybackMath.simulate(inputs(investment: 1_000_000))
        #expect(result.paybackYears == nil)
        #expect(result.netGain < 0)
    }

    @Test func selfConsumptionSavesAndSurplusIsSold() {
        // 1 000 kWh, 60 % autoconsommés à 0,20 €, 40 % revendus à 0,011 €.
        let result = PaybackMath.simulate(inputs(selfConsumption: 0.6, feedIn: 0.011))
        #expect(abs(result.firstYear.savings - 600 * 0.20) < 1e-9)
        #expect(abs(result.firstYear.sales - 400 * 0.011) < 1e-9)
    }

    @Test func feedInStopsAfterTheContract() {
        let result = PaybackMath.simulate(inputs(selfConsumption: 0, feedIn: 0.10,
                                                 contractYears: 2, horizon: 3))
        #expect(result.years.map(\.sales) == [100, 100, 0])
    }

    @Test func degradationAndPriceGrowthAreApplied() {
        let result = PaybackMath.simulate(inputs(priceGrowth: 0.10, degradation: 0.01))
        let second = result.years[1]
        #expect(abs(second.productionKWh - 990) < 1e-9)            // −1 % de production
        #expect(abs(second.savings - 990 * 0.20 * 1.10) < 1e-9)    // +10 % sur le prix
    }

    @Test func frenchDecimalCommaIsParsed() {
        // Piège signalé par le sujet : Double("0,1952") vaut nil.
        #expect(Double("0,1952") == nil)
        #expect(PaybackMath.parseDecimal("0,1952") == 0.1952)
        #expect(PaybackMath.parseDecimal(" 0.1952 ") == 0.1952)
        #expect(PaybackMath.parseDecimal("abc") == nil)
    }

    @Test func currentTariffIsTheOneWithoutEndDate() {
        let old = ElectricityTariff(subscribedPowerKVA: 6, pricePerKWhTTC: 0.19,
                                    annualFixedTTC: 0, startDate: "2025-02-01", endDate: "2026-01-31")
        let current = ElectricityTariff(subscribedPowerKVA: 6, pricePerKWhTTC: 0.2001,
                                        annualFixedTTC: 0, startDate: "2026-08-01", endDate: nil)
        #expect(PaybackMath.currentTariff([old, current]) == current)
        #expect(PaybackMath.currentTariff([old]) == old)              // aucun ouvert → le plus récent
        #expect(PaybackMath.currentTariff([]) == nil)
    }
}

// MARK: - Lecture de l'API tabulaire data.gouv (CRE), sans réseau

@MainActor
struct CRETariffServiceTests {

    private func makeService(json: String) -> CRETariffService {
        let mock = MockHTTPClient { request in
            // La requête filtre bien la puissance souscrite côté serveur.
            #expect(request.url?.query?.contains("P_SOUSCRITE__exact=6") == true)
            return (Data(json.utf8), 200)
        }
        return CRETariffService(client: APIClient(baseURL: CRETariffService.baseURL, http: mock))
    }

    @Test func readsTheCurrentTariffFromJSONNumbers() async throws {
        let json = """
        {"data": [
          {"__id": 107, "DATE_DEBUT": "2026-01-02", "DATE_FIN": "2026-07-31", "P_SOUSCRITE": 6,
           "PART_FIXE_TTC": 188.2, "PART_VARIABLE_TTC": 0.194},
          {"__id": 112, "DATE_DEBUT": "2026-01-08", "DATE_FIN": null, "P_SOUSCRITE": 6,
           "PART_FIXE_TTC": 190.81, "PART_VARIABLE_TTC": 0.2001}
        ], "meta": {"page": 1, "page_size": 50, "total": 2}}
        """
        let tariff = try await makeService(json: json).currentBaseTariff(subscribedPowerKVA: 6)
        #expect(tariff.pricePerKWhTTC == 0.2001)
        #expect(tariff.annualFixedTTC == 190.81)
        #expect(tariff.subscribedPowerKVA == 6)
    }

    @Test func readsFrenchDecimalStrings() async throws {
        // Même ligne, mais nombres au format du CSV de la CRE : "0,2001".
        let json = """
        {"data": [
          {"DATE_DEBUT": "01/08/2026", "DATE_FIN": "", "P_SOUSCRITE": "6",
           "PART_FIXE_TTC": "190,81", "PART_VARIABLE_TTC": "0,2001"}
        ]}
        """
        let tariff = try await makeService(json: json).currentBaseTariff(subscribedPowerKVA: 6)
        #expect(tariff.pricePerKWhTTC == 0.2001)
        #expect(tariff.annualFixedTTC == 190.81)
    }

    @Test func emptyResultIsAnError() async {
        let service = makeService(json: #"{"data": []}"#)
        await #expect(throws: NetworkError.self) {
            _ = try await service.currentBaseTariff(subscribedPowerKVA: 6)
        }
    }
}
