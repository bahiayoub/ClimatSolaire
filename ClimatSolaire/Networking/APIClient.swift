//
//  APIClient.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

/// Client générique d'une API (cours, chap. 10.3.2), avec deux ajouts :
/// - le réseau est injecté (`HTTPClient`) pour tester sans connexion ;
/// - `getData` renvoie les octets bruts, pour les API qui répondent en CSV (FIRMS, CRE).
struct APIClient {
    let baseURL: URL
    var http: any HTTPClient = URLSessionHTTPClient()
    var decoder = JSONDecoder()

    /// Envoie une requête GET et renvoie le corps brut de la réponse.
    func getData(_ path: String, query: [URLQueryItem] = []) async throws -> Data {
        // URLComponents encode correctement espaces et accents : jamais de concaténation de chaînes.
        var components = URLComponents(url: baseURL.appending(path: path),
                                       resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw NetworkError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue(Constants.App.userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = Constants.Network.timeout

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch let error as URLError {
            throw NetworkError.transport(error)
        }

        // URLSession ne lève pas d'erreur pour un 404 ou un 500 : on vérifie le code nous-mêmes.
        guard let httpResponse = response as? HTTPURLResponse else { throw NetworkError.badStatus(0) }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw NetworkError.badStatus(httpResponse.statusCode)
        }
        return data
    }

    /// Envoie une requête GET et décode la réponse JSON dans le type attendu.
    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let data = try await getData(path, query: query)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw NetworkError.decoding(error)   // on garde l'erreur d'origine pour le débogage
        }
    }
}
