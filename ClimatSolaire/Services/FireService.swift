//
//  FireService.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation

/// Erreurs propres à FIRMS (l'API répond parfois 200 avec un message texte au lieu du CSV).
enum FireError: LocalizedError, Equatable {
    case missingKey
    case invalidKey
    case quotaExceeded
    case unexpected(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:    "Clé NASA FIRMS absente : copiez Secrets.example.xcconfig en Secrets.xcconfig et renseignez FIRMS_MAP_KEY."
        case .invalidKey:    "La clé NASA FIRMS est refusée par le serveur."
        case .quotaExceeded: "Quota NASA FIRMS dépassé (5 000 requêtes / 10 min) : réessayez dans quelques minutes."
        case .unexpected:    "Réponse inattendue du serveur NASA FIRMS."
        }
    }

    static func from(serverMessage: String) -> FireError {
        let text = serverMessage.lowercased()
        if text.contains("invalid") && text.contains("key") { return .invalidKey }
        if text.contains("exceed") || text.contains("limit") { return .quotaExceeded }
        return .unexpected(serverMessage)
    }
}

/// Contrat d'accès aux détections de feux (injectable → faux service en test).
protocol FireService {
    func detections(around place: Place, radiusKm: Double,
                    from start: Date, to end: Date) async throws -> [FireDetection]
}

/// NASA FIRMS, API « area » :
/// /api/area/csv/[CLÉ]/[SOURCE]/[ouest,sud,est,nord]/[1…5 jours]/[AAAA-MM-JJ]
struct FIRMSFireService: FireService {
    static let baseURL = URL(string: "https://firms.modaps.eosdis.nasa.gov")!
    /// Capteur VIIRS du satellite NOAA-20 (résolution 375 m).
    static let sensor = "VIIRS_NOAA20"
    static let maxDaysPerRequest = 5

    let mapKey: String
    var client = APIClient(baseURL: Self.baseURL)

    func detections(around place: Place, radiusKm: Double,
                    from start: Date, to end: Date) async throws -> [FireDetection] {
        let box = FireMath.boundingBox(latitude: place.latitude, longitude: place.longitude,
                                       radiusKm: radiusKm)
        let chunks = FireMath.chunks(from: start, to: end, maxDays: Self.maxDaysPerRequest)
        // NRT ou SP ? Si la disponibilité est illisible, on se rabat sur NRT.
        let availability = (try? await dataAvailability()) ?? [:]

        // Une requête par morceau de 5 jours, lancées en parallèle.
        return try await withThrowingTaskGroup(of: [FireDetection].self) { group in
            for chunk in chunks {
                let source = FireMath.source(sensor: Self.sensor, lastDay: chunk.lastDay,
                                             availability: availability)
                group.addTask { try await self.fetch(source: source, box: box, chunk: chunk) }
            }
            var all: [FireDetection] = []
            for try await part in group { all += part }
            return all.sorted { ($0.date, $0.time) < ($1.date, $1.time) }
        }
    }

    /// Une requête FIRMS (≤ 5 jours).
    private func fetch(source: String, box: BoundingBox, chunk: DayChunk) async throws -> [FireDetection] {
        let data = try await client.getData(
            "api/area/csv/\(mapKey)/\(source)/\(box.firmsValue)/\(chunk.days)/\(chunk.firstDay)")
        return try FireMath.parseCSV(String(decoding: data, as: UTF8.self))
    }

    /// Dernier jour disponible pour chaque source (NRT, SP…).
    private func dataAvailability() async throws -> [String: String] {
        let data = try await client.getData("api/data_availability/csv/\(mapKey)/ALL")
        return FireMath.parseAvailability(String(decoding: data, as: UTF8.self))
    }
}
