//
//  NominatimService.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

/// Une proposition affichée dans la liste de recherche :
/// le lieu (nom court + coordonnées) et l'adresse complète en sous-titre.
struct PlaceSuggestion: Identifiable, Hashable, Codable {
    let place: Place
    let detail: String
    var id: String { place.id }
}

/// Contrat du géocodage. Les écrans dépendent de ce protocole, pas de Nominatim :
/// on pourra injecter un faux service dans les tests et les aperçus (cours, chap. 10).
protocol GeocodingService {
    /// Nom de ville → liste de lieux possibles.
    func search(_ query: String) async throws -> [PlaceSuggestion]
    /// Coordonnées (appui long, GPS) → lieu nommé.
    func reverse(latitude: Double, longitude: Double) async throws -> Place
}

/// Implémentation avec l'API Nominatim d'OpenStreetMap (gratuite, sans clé).
/// Règles d'usage respectées : User-Agent identifiant l'app (ajouté par APIClient),
/// 1 requête par seconde maximum (RateLimiter), recherche lancée à la validation
/// et non à chaque lettre tapée.
struct NominatimService: GeocodingService {
    static let baseURL = URL(string: "https://nominatim.openstreetmap.org")!

    var client = APIClient(baseURL: Self.baseURL)
    var limiter = RateLimiter.nominatim

    func search(_ query: String) async throws -> [PlaceSuggestion] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }

        try await limiter.wait()
        let results: [NominatimResult] = try await client.get("search", query: [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "format", value: "jsonv2"),
            URLQueryItem(name: "limit", value: "8"),
            URLQueryItem(name: "accept-language", value: "fr"),
        ])
        return results.compactMap(\.suggestion)
    }

    func reverse(latitude: Double, longitude: Double) async throws -> Place {
        try await limiter.wait()
        let result: NominatimResult = try await client.get("reverse", query: [
            URLQueryItem(name: "lat", value: String(latitude)),
            URLQueryItem(name: "lon", value: String(longitude)),
            URLQueryItem(name: "format", value: "jsonv2"),
            URLQueryItem(name: "zoom", value: "10"),   // 10 = niveau ville
            URLQueryItem(name: "accept-language", value: "fr"),
        ])
        // On garde les coordonnées EXACTES du point touché ; Nominatim ne fournit que le nom.
        return Place(name: result.shortName, latitude: latitude, longitude: longitude)
    }
}

/// Réponse brute de Nominatim : on ne décode que les champs utiles.
/// Attention : Nominatim renvoie lat/lon sous forme de TEXTE ("47.90"), pas de nombres.
private struct NominatimResult: Decodable {
    let name: String?
    let displayName: String
    let lat: String
    let lon: String

    enum CodingKeys: String, CodingKey {
        case name, lat, lon
        case displayName = "display_name"
    }

    /// "Orléans" plutôt que "Orléans, Loiret, Centre-Val de Loire, France".
    var shortName: String {
        if let name, !name.isEmpty { return name }
        let first = displayName.split(separator: ",").first
        return first.map { $0.trimmingCharacters(in: .whitespaces) } ?? displayName
    }

    var suggestion: PlaceSuggestion? {
        guard let latitude = Double(lat), let longitude = Double(lon) else { return nil }
        return PlaceSuggestion(
            place: Place(name: shortName, latitude: latitude, longitude: longitude),
            detail: displayName
        )
    }
}
