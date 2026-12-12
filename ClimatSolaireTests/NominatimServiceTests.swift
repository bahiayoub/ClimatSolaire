//
//  NominatimServiceTests.swift
//  ClimatSolaireTests
//
//  Created by tplocal on 12/12/2026.
//

import Foundation
import Testing
@testable import ClimatSolaire

/// Lecture des réponses Nominatim, SANS réseau (sujet 3.3) :
/// le MockHTTPClient renvoie une réponse enregistrée.
@MainActor
struct NominatimServiceTests {

    /// Service branché sur un faux client, sans délai d'1 s pour aller vite.
    private func makeService(json: String) -> NominatimService {
        let mock = MockHTTPClient { _ in (Data(json.utf8), 200) }
        return NominatimService(
            client: APIClient(baseURL: NominatimService.baseURL, http: mock),
            limiter: RateLimiter(interval: .zero)
        )
    }

    @Test func searchDecodesResultsAndSkipsInvalidOnes() async throws {
        let json = """
        [
          {"name": "Orléans", "display_name": "Orléans, Loiret, Centre-Val de Loire, France",
           "lat": "47.9027", "lon": "1.9086"},
          {"name": "", "display_name": "Orléans, Ontario, Canada",
           "lat": "45.4700", "lon": "-75.5200"},
          {"name": "Cassé", "display_name": "Cassé", "lat": "pas-un-nombre", "lon": "1"}
        ]
        """
        let results = try await makeService(json: json).search("Orléans")

        #expect(results.count == 2)                       // le 3e (lat invalide) est ignoré
        #expect(results[0].place.name == "Orléans")
        #expect(results[0].place.latitude == 47.9027)
        #expect(results[0].detail.contains("Loiret"))
        #expect(results[1].place.name == "Orléans")       // nom vide → début de display_name
    }

    @Test func emptyQueryMakesNoRequest() async throws {
        let mock = MockHTTPClient { _ in
            Issue.record("Aucune requête ne doit partir pour un texte vide")
            return (Data("[]".utf8), 200)
        }
        let service = NominatimService(
            client: APIClient(baseURL: NominatimService.baseURL, http: mock),
            limiter: RateLimiter(interval: .zero)
        )
        let results = try await service.search("   ")
        #expect(results.isEmpty)
    }

    @Test func reverseKeepsExactCoordinates() async throws {
        let json = """
        {"name": "Tours", "display_name": "Tours, Indre-et-Loire, France",
         "lat": "47.3941", "lon": "0.6848"}
        """
        let place = try await makeService(json: json).reverse(latitude: 47.40, longitude: 0.70)

        #expect(place.name == "Tours")
        #expect(place.latitude == 47.40)   // point touché, pas celui de Nominatim
        #expect(place.longitude == 0.70)
    }
}
