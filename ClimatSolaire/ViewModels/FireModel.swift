//
//  FireModel.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation
import CoreLocation

/// Ce qui déclenche un rechargement : lieu, rayon ou période.
/// (La confiance, elle, filtre localement sans nouvelle requête.)
struct FireQuery: Hashable {
    let place: Place?
    let radiusKm: Double
    let start: Date
    let end: Date
}

/// View model de la fonctionnalité 4 (MVVM) : charge les détections FIRMS,
/// les filtre (cercle, confiance) et prépare les textes affichés.
@MainActor @Observable
final class FireModel {
    static let radiusChoices: [Double] = [10, 25, 50, 100]
    /// Période maximale proposée (≈ 7 requêtes FIRMS de 5 jours : bien sous le quota).
    static let maxDays = 31
    /// Nombre maximal de cercles dessinés sur la carte (lisibilité + fluidité).
    static let maxMarkers = 300
    static let french = Locale(identifier: "fr_FR")

    private(set) var state: LoadState<[FireDetection]> = .idle

    // Choix de l'utilisateur (liés aux contrôles de l'écran).
    var radiusKm: Double = 25
    var startDate: Date {
        // Le « Du » est libre : c'est le « Au » qui se recale pour rester dans la limite de 31 jours.
        didSet { endDate = Self.clampedEnd(endDate, start: startDate) }
    }
    var endDate: Date
    var minimumConfidence: FireConfidence = .low

    /// nil si aucune clé FIRMS n'est configurée.
    private let service: (any FireService)?

    init(service: (any FireService)? = nil) {
        if let service {
            self.service = service
        } else if let key = Secrets.firmsMapKey {
            self.service = FIRMSFireService(mapKey: key)
        } else {
            self.service = nil
        }
        let today = Calendar.current.startOfDay(for: .now)
        endDate = today
        startDate = Calendar.current.date(byAdding: .day, value: -6, to: today) ?? today   // 7 derniers jours
    }

    func query(for place: Place?) -> FireQuery {
        FireQuery(place: place, radiusKm: radiusKm, start: startDate, end: endDate)
    }

    func load(for place: Place) async {
        guard let service else {
            state = .failed(FireError.missingKey.localizedDescription)
            return
        }
        state = .loading
        do {
            let detections = try await service.detections(around: place, radiusKm: radiusKm,
                                                          from: startDate, to: endDate)
            state = .loaded(detections)
        } catch is CancellationError {
            // réglage changé pendant le chargement : la nouvelle tâche prend le relais
        } catch let error as NetworkError where error.isCancellation {
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: - Bornes des sélecteurs de dates (au plus 31 jours, jamais dans le futur)

    /// Premier jour proposé : début des données VIIRS NOAA-20 (satellite lancé fin 2017).
    static let firstAvailableDay = Calendar.current.date(from: DateComponents(year: 2018, month: 1, day: 1))!

    var startRange: ClosedRange<Date> {
        Self.firstAvailableDay...Calendar.current.startOfDay(for: .now)
    }

    var endRange: ClosedRange<Date> {
        let today = Calendar.current.startOfDay(for: .now)
        let latest = min(Calendar.current.date(byAdding: .day, value: Self.maxDays - 1, to: startDate) ?? startDate,
                         today)
        return startDate...max(latest, startDate)
    }

    /// Domaine de l'axe de l'histogramme : du début du 1er jour à la fin du dernier.
    var chartDomain: ClosedRange<Date> {
        let calendar = Calendar.current
        let first = calendar.startOfDay(for: startDate)
        let last = calendar.startOfDay(for: endDate)
        return first...(calendar.date(byAdding: .day, value: 1, to: last) ?? last)
    }

    /// Une étiquette tous les N jours (≈ 5 étiquettes sur l'axe).
    var axisStrideDays: Int {
        max(1, periodDays / 5)
    }

    /// Garde la fin entre le début et (début + 30 jours), sans dépasser aujourd'hui.
    private static func clampedEnd(_ end: Date, start: Date) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let latest = min(calendar.date(byAdding: .day, value: maxDays - 1, to: start) ?? start, today)
        return min(max(end, start), latest)
    }

    var periodDays: Int {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: startDate),
                                           to: calendar.startOfDay(for: endDate)).day ?? 0
        return days + 1
    }

    // MARK: - Préparation des données affichées

    /// La bbox FIRMS est un carré : on ne garde que les détections DANS le cercle,
    /// puis celles qui ont la confiance minimale choisie.
    func detections(in all: [FireDetection], around place: Place) -> [FireDetection] {
        let center = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let inCircle = all.filter {
            CLLocation(latitude: $0.latitude, longitude: $0.longitude).distance(from: center) <= radiusKm * 1_000
        }
        return FireMath.filter(inCircle, minimum: minimumConfidence)
    }

    func summary(of detections: [FireDetection]) -> FireSummary {
        FireMath.summary(of: detections)
    }

    func markers(for detections: [FireDetection]) -> [FireDetection] {
        FireMath.strongest(detections, limit: Self.maxMarkers)
    }

    /// Réponse en une phrase à la question de F4.
    func answer(count: Int, placeName: String) -> String {
        let what = switch count {
        case 0:  "Aucun point chaud détecté"
        case 1:  "1 point chaud détecté"
        default: "\(count) points chauds détectés"
        }
        let elision = placeName.first.map { "AEIOUYÉÈÊÀÂÎÔÛaeiouyéèêàâîôû".contains($0) } == true
        return "\(what) dans un rayon de \(radiusKm.fr(0)) km autour \(elision ? "d'" : "de ")\(placeName), \(periodText)."
    }

    var periodText: String {
        let full = Date.FormatStyle.dateTime.day().month(.wide).year().locale(Self.french)
        if Calendar.current.isDate(startDate, inSameDayAs: endDate) {
            return "le \(endDate.formatted(full))"
        }
        let short = Date.FormatStyle.dateTime.day().month(.wide).locale(Self.french)
        return "du \(startDate.formatted(short)) au \(endDate.formatted(full))"
    }

    // MARK: - Formats FIRMS → texte français

    /// "2026-08-14" → "14 août"
    nonisolated static func displayDay(_ iso: String) -> String {
        let months = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
                      "août", "septembre", "octobre", "novembre", "décembre"]
        let parts = iso.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month) else { return iso }
        return "\(day) \(months[month - 1])"
    }

    /// "2026-08-14" → Date (axe de l'histogramme)
    nonisolated static func date(fromISO iso: String) -> Date? {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// "1342" → "13h42 UTC" (FIRMS donne l'heure en UTC, parfois sans zéro initial : "215")
    nonisolated static func displayTime(_ hhmm: String) -> String {
        let padded = String(repeating: "0", count: max(0, 4 - hhmm.count)) + hhmm
        return "\(padded.prefix(2))h\(padded.suffix(2)) UTC"
    }
}
