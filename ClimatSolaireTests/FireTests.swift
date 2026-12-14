//
//  FireTests.swift
//  ClimatSolaireTests
//
//  Created by Mounir Lukili on 14/12/2026.
//


import Foundation
import Testing
@testable import ClimatSolaire

/// En-tête réel d'un CSV VIIRS renvoyé par FIRMS.
private let viirsHeader =
    "latitude,longitude,bright_ti4,scan,track,acq_date,acq_time,satellite,instrument,confidence,version,bright_ti5,frp,daynight"

/// Date locale à minuit (comme celles choisies dans un DatePicker).
private func day(_ year: Int, _ month: Int, _ dayOfMonth: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: dayOfMonth))!
}

// MARK: - F4 : calculs purs

@MainActor
struct FireMathTests {

    private func detection(_ date: String, frp: Double,
                           confidence: FireConfidence = .nominal) -> FireDetection {
        FireDetection(latitude: 47.9, longitude: 1.9, date: date, time: "1200",
                      frp: frp, confidence: confidence, isDay: true)
    }

    @Test func boundingBoxAtEquatorIsOneDegreeEachWay() {
        let box = FireMath.boundingBox(latitude: 0, longitude: 0, radiusKm: 111.32)
        #expect(abs(box.north - 1) < 1e-9)
        #expect(abs(box.south + 1) < 1e-9)
        #expect(abs(box.east - 1) < 1e-9)
        #expect(abs(box.west + 1) < 1e-9)
    }

    @Test func boundingBoxWidensWithLatitude() {
        // À 60° de latitude, cos = 0,5 : un degré de longitude ne fait plus que ~55,7 km.
        let box = FireMath.boundingBox(latitude: 60, longitude: 10, radiusKm: 111.32)
        #expect(abs((box.north - box.south) - 2) < 1e-9)   // ±1° en latitude
        #expect(abs((box.east - box.west) - 4) < 1e-6)     // ±2° en longitude
        #expect(box.firmsValue == "8.0000,59.0000,12.0000,61.0000")
    }

    @Test func periodIsSplitIntoChunksOfFiveDays() {
        let chunks = FireMath.chunks(from: day(2026, 8, 1), to: day(2026, 8, 12))
        #expect(chunks.map(\.days) == [5, 5, 2])
        #expect(chunks.first?.firstDay == "2026-08-01")
        #expect(chunks.first?.lastDay == "2026-08-05")
        #expect(chunks.last?.firstDay == "2026-08-11")
        #expect(chunks.last?.lastDay == "2026-08-12")
    }

    @Test func singleDayAndReversedDates() {
        #expect(FireMath.chunks(from: day(2026, 8, 3), to: day(2026, 8, 3)).map(\.days) == [1])
        // Dates inversées : même découpage que dans le bon ordre.
        #expect(FireMath.chunks(from: day(2026, 8, 12), to: day(2026, 8, 1))
                == FireMath.chunks(from: day(2026, 8, 1), to: day(2026, 8, 12)))
    }

    @Test func parsesViirsCSVAndSkipsBrokenLines() throws {
        let csv = """
        \(viirsHeader)
        47.91,1.92,330.5,0.39,0.36,2026-08-14,1342,N20,VIIRS,h,2.0NRT,290.1,12.5,D
        47.85,1.80,310.2,0.40,0.37,2026-08-14,0215,N20,VIIRS,n,2.0NRT,285.0,3.1,N
        47.80,abc,300.0,0.40,0.40,2026-08-15,1200,N20,VIIRS,l,2.0NRT,280.0,1.0,D
        """
        let detections = try FireMath.parseCSV(csv)
        #expect(detections.count == 2)                       // la 3e ligne est abîmée
        #expect(detections[0].latitude == 47.91)
        #expect(detections[0].frp == 12.5)
        #expect(detections[0].confidence == .high)
        #expect(detections[0].isDay)
        #expect(detections[1].confidence == .nominal)
        #expect(!detections[1].isDay)
    }

    @Test func headerOnlyMeansNoDetection() throws {
        #expect(try FireMath.parseCSV(viirsHeader + "\n").isEmpty)
        #expect(try FireMath.parseCSV("").isEmpty)
    }

    @Test func serverMessagesBecomeErrors() {
        #expect(throws: FireError.invalidKey) { try FireMath.parseCSV("Invalid MAP_KEY.") }
        #expect(throws: FireError.quotaExceeded) {
            try FireMath.parseCSV("Exceeding allowed transaction limit.")
        }
    }

    @Test func confidenceFromViirsAndModis() {
        #expect(FireConfidence(firms: "h") == .high)
        #expect(FireConfidence(firms: "l") == .low)
        #expect(FireConfidence(firms: "15") == .low)        // MODIS : pourcentage
        #expect(FireConfidence(firms: "50") == .nominal)
        #expect(FireConfidence(firms: "95") == .high)
        #expect(FireConfidence(firms: "x") == nil)
    }

    @Test func sourceIsSPOnlyWhenItCoversTheChunk() {
        let availability = FireMath.parseAvailability("""
        data_id,min_date,max_date
        VIIRS_NOAA20_NRT,2026-09-01,2026-12-13
        VIIRS_NOAA20_SP,2018-04-01,2026-08-31
        """)
        #expect(availability["VIIRS_NOAA20_SP"] == "2026-08-31")
        #expect(FireMath.source(sensor: "VIIRS_NOAA20", lastDay: "2026-08-14",
                                availability: availability) == "VIIRS_NOAA20_SP")
        #expect(FireMath.source(sensor: "VIIRS_NOAA20", lastDay: "2026-12-10",
                                availability: availability) == "VIIRS_NOAA20_NRT")
        #expect(FireMath.source(sensor: "VIIRS_NOAA20", lastDay: "2026-08-14",
                                availability: [:]) == "VIIRS_NOAA20_NRT")   // pas d'info → NRT
    }

    @Test func summaryFindsMostActiveDayAndStrongestFire() {
        let detections = [
            detection("2026-08-14", frp: 5),
            detection("2026-08-15", frp: 40),
            detection("2026-08-15", frp: 2),
            detection("2026-08-15", frp: 1),
        ]
        let summary = FireMath.summary(of: detections)
        #expect(summary.count == 4)
        #expect(summary.perDay.map(\.day) == ["2026-08-14", "2026-08-15"])
        #expect(summary.mostActiveDay == DayCount(day: "2026-08-15", count: 3))
        #expect(summary.strongest?.frp == 40)
        #expect(FireMath.summary(of: []).mostActiveDay == nil)
    }

    @Test func filterAndMarkerLimit() {
        let detections = [
            detection("2026-08-14", frp: 5, confidence: .low),
            detection("2026-08-14", frp: 9, confidence: .nominal),
            detection("2026-08-14", frp: 7, confidence: .high),
        ]
        #expect(FireMath.filter(detections, minimum: .nominal).count == 2)
        #expect(FireMath.filter(detections, minimum: .high).count == 1)
        #expect(FireMath.strongest(detections, limit: 2).map(\.frp) == [9, 7])
    }
}

// MARK: - F4 : service FIRMS (réseau simulé)

@MainActor
struct FIRMSFireServiceTests {

    /// Faux serveur FIRMS :
    /// - data_availability : SP disponible jusqu'au 2026-08-08 ;
    /// - area : renvoie 1 détection datée du 1er jour demandé, frp = nombre de jours,
    ///   confiance « h » si la source est SP, « n » si NRT (pour vérifier les URL).
    private func service() -> FIRMSFireService {
        let mock = MockHTTPClient { request in
            let parts = request.url!.pathComponents
            if parts.contains("data_availability") {
                return (Data("data_id,min_date,max_date\nVIIRS_NOAA20_SP,2018-04-01,2026-08-08\n".utf8), 200)
            }
            let date = parts[parts.count - 1]
            let days = parts[parts.count - 2]
            let source = parts[parts.count - 4]
            let confidence = source.hasSuffix("_SP") ? "h" : "n"
            let csv = "\(viirsHeader)\n47.9,1.9,300,0.4,0.4,\(date),1200,N20,VIIRS,\(confidence),2.0,280,\(days),D\n"
            return (Data(csv.utf8), 200)
        }
        return FIRMSFireService(mapKey: "TEST",
                                client: APIClient(baseURL: FIRMSFireService.baseURL, http: mock))
    }

    @Test func requestsEveryChunkAndChoosesSPOrNRT() async throws {
        let detections = try await service().detections(around: .orleans, radiusKm: 50,
                                                         from: day(2026, 8, 1), to: day(2026, 8, 12))
        // 3 requêtes (5 + 5 + 2 jours), résultats remis dans l'ordre chronologique.
        #expect(detections.map(\.date) == ["2026-08-01", "2026-08-06", "2026-08-11"])
        #expect(detections.map(\.frp) == [5, 5, 2])
        // 1er morceau (jusqu'au 05/08) couvert par SP ; les suivants dépassent le 08/08 → NRT.
        #expect(detections.map(\.confidence) == [.high, .nominal, .nominal])
    }

    @Test func invalidKeyIsReported() async {
        let service = FIRMSFireService(
            mapKey: "MAUVAISE",
            client: APIClient(baseURL: FIRMSFireService.baseURL,
                              http: MockHTTPClient(body: "Invalid MAP_KEY.")))
        await #expect(throws: FireError.invalidKey) {
            _ = try await service.detections(around: .orleans, radiusKm: 50,
                                             from: day(2026, 8, 1), to: day(2026, 8, 3))
        }
    }
}
