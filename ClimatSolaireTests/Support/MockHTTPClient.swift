//
//  MockHTTPClient.swift
//  ClimatSolaireTests
//
//  Created by tplocal on 12/12/2026.
//

import Foundation
@testable import ClimatSolaire

/// Faux client réseau pour les tests : aucune requête ne part sur Internet.
/// Le `handler` reçoit la requête (pour la vérifier) et renvoie le corps et le code HTTP.
struct MockHTTPClient: HTTPClient {
    let handler: @Sendable (URLRequest) throws -> (Data, Int)

    init(handler: @escaping @Sendable (URLRequest) throws -> (Data, Int)) {
        self.handler = handler
    }

    /// Réponse fixe à partir d'un texte (JSON ou CSV).
    init(body: String, statusCode: Int = 200) {
        self.init { _ in (Data(body.utf8), statusCode) }
    }

    /// Erreur réseau (pas de connexion, annulation…).
    init(error: URLError) {
        self.init { _ in throw error }
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let (data, statusCode) = try handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: statusCode,
                                       httpVersion: nil, headerFields: nil)!
        return (data, response)
    }
}
