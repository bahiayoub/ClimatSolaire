//
//  FireMath.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation
import CoreLocation

/// Une détection FIRMS : un pixel « anormalement chaud » vu par le satellite.
/// ⚠️ Ce n'est pas forcément un incendie (torchère, usine, volcan, reflet…).
struct FireDetection: Hashable, Identifiable {
    let latitude: Double
    let longitude: Double
    let date: String          // jour d'acquisition, "2026-08-14" (UTC)
    let time: String          // heure d'acquisition, "1342" = 13h42 UTC
    let frp: Double           // puissance radiative du feu, en MW
    let confidence: FireConfidence
    let isDay: Bool

    var id: String { "\(latitude),\(longitude),\(date),\(time)" }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// Confiance de la détection. VIIRS donne l / n / h, MODIS un pourcentage : on unifie.
enum FireConfidence: Int, CaseIterable, Comparable, Hashable {
    case low, nominal, high

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .low:     "Faible"
        case .nominal: "Nominale"
        case .high:    "Élevée"
        }
    }

    init?(firms text: String) {
        switch text.lowercased() {
        case "l", "low":     self = .low
        case "n", "nominal": self = .nominal
        case "h", "high":    self = .high
        default:
            guard let percent = Double(text) else { return nil }      // MODIS : 0–100 %
            self = percent < 30 ? .low : (percent < 80 ? .nominal : .high)
        }
    }
}

/// Rectangle géographique demandé à FIRMS : ouest, sud, est, nord (en degrés).
struct BoundingBox: Equatable {
    let west: Double
    let south: Double
    let east: Double
    let north: Double

    /// Format attendu dans l'URL FIRMS : "west,south,east,north" (point décimal).
    var firmsValue: String {
        [west, south, east, north].map { String(format: "%.4f", $0) }.joined(separator: ",")
    }
}

/// Un morceau de la période demandée : FIRMS accepte au plus 5 jours par requête.
struct DayChunk: Equatable {
    let firstDay: String      // "2026-08-01"
    let lastDay: String       // "2026-08-05"
    let days: Int             // 1…5
}

/// Nombre de détections pour un jour (pour l'histogramme).
struct DayCount: Hashable, Identifiable {
    let day: String
    let count: Int
    var id: String { day }
}

/// Ce qu'on affiche à l'utilisateur.
struct FireSummary {
    let count: Int
    let perDay: [DayCount]
    let mostActiveDay: DayCount?
    let strongest: FireDetection?
}

/// Calculs purs de la fonctionnalité 4 (aucun réseau → testables).
enum FireMath {
    /// Longueur d'un degré de latitude, en km.
    static let kmPerDegree = 111.32

    /// Carré de « rayon » N km autour d'un point.
    /// Un degré de longitude rétrécit vers les pôles : il mesure 111,32 × cos(latitude) km.
    static func boundingBox(latitude: Double, longitude: Double, radiusKm: Double) -> BoundingBox {
        let deltaLat = radiusKm / kmPerDegree
        let cosLat = max(cos(latitude * .pi / 180), 0.01)     // évite une division par ~0 aux pôles
        let deltaLon = radiusKm / (kmPerDegree * cosLat)
        return BoundingBox(west: max(longitude - deltaLon, -180),
                           south: max(latitude - deltaLat, -90),
                           east: min(longitude + deltaLon, 180),
                           north: min(latitude + deltaLat, 90))
    }

    /// Découpe [début, fin] (bornes incluses) en morceaux d'au plus `maxDays` jours.
    static func chunks(from start: Date, to end: Date, maxDays: Int = 5,
                       calendar: Calendar = .current) -> [DayChunk] {
        let first = calendar.startOfDay(for: min(start, end))
        let last = calendar.startOfDay(for: max(start, end))
        let total = (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1

        var result: [DayChunk] = []
        var offset = 0
        while offset < total {
            let days = min(maxDays, total - offset)
            guard let chunkStart = calendar.date(byAdding: .day, value: offset, to: first),
                  let chunkEnd = calendar.date(byAdding: .day, value: days - 1, to: chunkStart) else { break }
            result.append(DayChunk(firstDay: dayString(chunkStart, calendar: calendar),
                                   lastDay: dayString(chunkEnd, calendar: calendar),
                                   days: days))
            offset += days
        }
        return result
    }

    /// "2026-08-14" (format ISO, indépendant de la langue du téléphone).
    static func dayString(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Lit le CSV renvoyé par FIRMS. Les colonnes sont repérées par leur nom
    /// (VIIRS et MODIS n'ont pas exactement les mêmes).
    /// Si la première ligne n'est pas un en-tête, FIRMS a renvoyé un message d'erreur.
    static func parseCSV(_ text: String) throws -> [FireDetection] {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let header = lines.first else { return [] }

        let columns = header.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        guard let lat = columns.firstIndex(of: "latitude"),
              let lon = columns.firstIndex(of: "longitude"),
              let date = columns.firstIndex(of: "acq_date") else {
            throw FireError.from(serverMessage: header)
        }
        let time = columns.firstIndex(of: "acq_time")
        let frp = columns.firstIndex(of: "frp")
        let confidence = columns.firstIndex(of: "confidence")
        let dayNight = columns.firstIndex(of: "daynight")

        return lines.dropFirst().compactMap { line in
            let fields = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == columns.count,
                  let latitude = Double(fields[lat]),
                  let longitude = Double(fields[lon]) else { return nil }   // ligne abîmée : ignorée
            return FireDetection(
                latitude: latitude,
                longitude: longitude,
                date: fields[date],
                time: time.map { fields[$0] } ?? "",
                frp: frp.flatMap { Double(fields[$0]) } ?? 0,
                confidence: confidence.flatMap { FireConfidence(firms: fields[$0]) } ?? .nominal,
                isDay: dayNight.map { fields[$0] == "D" } ?? true)
        }
    }

    /// Lit la réponse de /api/data_availability : "data_id,min_date,max_date".
    /// Renvoie [source : dernier jour disponible].
    static func parseAvailability(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline).dropFirst() {
            let fields = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if fields.count >= 3 { result[fields[0]] = fields[2] }
        }
        return result
    }

    /// SP (« Standard Processing ») = données définitives, mais publiées avec ~2 mois de retard.
    /// NRT (« Near Real Time ») = quasi temps réel. On prend SP quand il couvre tout le morceau.
    static func source(sensor: String, lastDay: String, availability: [String: String]) -> String {
        if let spEnd = availability["\(sensor)_SP"], lastDay <= spEnd {   // dates ISO : l'ordre alphabétique est l'ordre chronologique
            return "\(sensor)_SP"
        }
        return "\(sensor)_NRT"
    }

    /// Ne garde que les détections d'au moins la confiance demandée.
    static func filter(_ detections: [FireDetection], minimum: FireConfidence) -> [FireDetection] {
        detections.filter { $0.confidence >= minimum }
    }

    /// Les `limit` détections les plus puissantes (pour ne pas surcharger la carte).
    static func strongest(_ detections: [FireDetection], limit: Int) -> [FireDetection] {
        Array(detections.sorted { $0.frp > $1.frp }.prefix(limit))
    }

    /// Nombre total, détections par jour, jour le plus actif, feu le plus puissant.
    static func summary(of detections: [FireDetection]) -> FireSummary {
        let perDay = Dictionary(grouping: detections, by: { $0.date })
            .map { DayCount(day: $0.key, count: $0.value.count) }
            .sorted { $0.day < $1.day }
        return FireSummary(count: detections.count,
                           perDay: perDay,
                           mostActiveDay: perDay.max { $0.count < $1.count },
                           strongest: detections.max { $0.frp < $1.frp })
    }
}
