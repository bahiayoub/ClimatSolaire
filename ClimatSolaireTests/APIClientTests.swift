//
//  APIClientTests.swift
//  ClimatSolaireTests
//
//  Created by tplocal on 12/12/2026.
//

import Testing
import Foundation
@testable import ClimatSolaire

/// Tests du client générique, sans réseau réel (faux client injecté).
@MainActor
struct APIClientTests {
    struct Dummy: Decodable, Equatable { let value: Int }

    private let baseURL = URL(string: "https://example.com")!

    @Test func decodesJSONOnSuccess() async throws {
        let client = APIClient(baseURL: baseURL, http: MockHTTPClient(body: #"{"value": 42}"#))
        let result: Dummy = try await client.get("test")
        #expect(result == Dummy(value: 42))
    }

    @Test func sendsUserAgentAndEncodesQuery() async throws {
        let expectedUserAgent = Constants.App.userAgent
        let mock = MockHTTPClient { request in
            #expect(request.value(forHTTPHeaderField: "User-Agent") == expectedUserAgent)
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
            #expect(items == [URLQueryItem(name: "q", value: "Orléans")])   // accent bien encodé
            return (Data(#"{"value": 1}"#.utf8), 200)
        }
        let client = APIClient(baseURL: baseURL, http: mock)
        let _: Dummy = try await client.get("search", query: [URLQueryItem(name: "q", value: "Orléans")])
    }

    @Test(arguments: [404, 429, 500])
    func badStatusIsReported(statusCode: Int) async {
        let client = APIClient(baseURL: baseURL, http: MockHTTPClient(body: "{}", statusCode: statusCode))
        do {
            let _: Dummy = try await client.get("test")
            Issue.record("Une erreur était attendue")
        } catch NetworkError.badStatus(let code) {
            #expect(code == statusCode)
        } catch {
            Issue.record("Erreur inattendue : \(error)")
        }
    }

    @Test func invalidJSONGivesDecodingError() async {
        let client = APIClient(baseURL: baseURL, http: MockHTTPClient(body: #"{"autre": "x"}"#))
        do {
            let _: Dummy = try await client.get("test")
            Issue.record("Une erreur était attendue")
        } catch NetworkError.decoding {
            // attendu
        } catch {
            Issue.record("Erreur inattendue : \(error)")
        }
    }

    @Test func noConnectionIsWrappedAndNotACancellation() async {
        let client = APIClient(baseURL: baseURL, http: MockHTTPClient(error: URLError(.notConnectedToInternet)))
        do {
            _ = try await client.getData("test")
            Issue.record("Une erreur était attendue")
        } catch let error as NetworkError {
            #expect(error.errorDescription == "Pas de connexion Internet.")
            #expect(!error.isCancellation)
        } catch {
            Issue.record("Erreur inattendue : \(error)")
        }
    }

    @Test func cancelledRequestIsACancellation() async {
        let client = APIClient(baseURL: baseURL, http: MockHTTPClient(error: URLError(.cancelled)))
        do {
            _ = try await client.getData("test")
            Issue.record("Une erreur était attendue")
        } catch let error as NetworkError {
            #expect(error.isCancellation)
        } catch {
            Issue.record("Erreur inattendue : \(error)")
        }
    }
}
