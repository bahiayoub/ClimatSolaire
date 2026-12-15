//
//  FireView.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import SwiftUI
import MapKit
import Charts

/// Fonctionnalité 4 : « Y a-t-il eu des feux autour de ce lieu ? »
/// Vue passive (MVVM) : réglages, carte, chiffres clés et histogramme.
struct FireView: View {
    @Environment(LocationStore.self) private var locationStore
    @State private var model: FireModel

    init(service: (any FireService)? = nil) {
        _model = State(initialValue: FireModel(service: service))
    }

    var body: some View {
        Group {
            if let place = locationStore.selectedPlace {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        warning
                        SheetButton(title: "Zone et période",
                                    summary: "\(model.radiusKm.fr(0)) km · \(model.periodText) · confiance \(model.minimumConfidence.label.lowercased()) et +",
                                    icon: "slider.horizontal.3", color: .red) {
                            settings
                        }
                        // Les réglages restent visibles pendant le chargement ou en cas d'erreur.
                        StateView(hasPlace: true, state: model.state, retry: { await reload() }) { all in
                            results(model.detections(in: all, around: place), place: place)
                        }
                        .frame(minHeight: 200)
                    }
                    .padding()
                    .readableWidth()
                }
            } else {
                StateView(hasPlace: false, state: LoadState<Void>.idle, retry: {}) { _ in EmptyView() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            SourceFooter(text: "Source : NASA FIRMS, détections VIIRS du satellite NOAA-20 (pixels de 375 m).")
        }
        .task(id: model.query(for: locationStore.selectedPlace)) { await reload() }
    }

    private func reload() async {
        guard let place = locationStore.selectedPlace else { return }
        await model.load(for: place)
    }

    // MARK: - Morceaux d'écran

    /// Avertissement demandé par le sujet : une détection n'est pas forcément un incendie.
    private var warning: some View {
        Label {
            Text("Une détection est un **pixel anormalement chaud** vu par satellite, pas forcément un incendie : brûlage agricole, torchère, site industriel…")
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        .font(.footnote)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }

    /// Rayon, période et confiance minimale.
    private var settings: some View {
        @Bindable var model = model

        return VStack(alignment: .leading, spacing: 12) {
            Label("Zone et période", systemImage: "slider.horizontal.3")
                .font(.subheadline.bold())
                .foregroundStyle(.red)

            Picker("Rayon", selection: $model.radiusKm) {
                ForEach(FireModel.radiusChoices, id: \.self) { radius in
                    Text("\(radius.fr(0)) km").tag(radius)
                }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: model.radiusKm)

            DatePicker("Du", selection: $model.startDate, in: model.startRange, displayedComponents: .date)
            DatePicker("Au", selection: $model.endDate, in: model.endRange, displayedComponents: .date)
            Text("\(model.periodDays) jour(s) · \(FireModel.maxDays) jours au plus, interrogés par tranches de 5 jours en parallèle.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Confiance minimale")
                .font(.caption.bold())
            Picker("Confiance minimale", selection: $model.minimumConfidence) {
                Text("Toutes").tag(FireConfidence.low)
                Text("Nominale +").tag(FireConfidence.nominal)
                Text("Élevée").tag(FireConfidence.high)
            }
            .pickerStyle(.segmented)
        }
        .padding()
        .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .environment(\.locale, FireModel.french)    // dates en français dans les DatePicker
    }

    @ViewBuilder
    private func results(_ detections: [FireDetection], place: Place) -> some View {
        let summary = model.summary(of: detections)
        VStack(alignment: .leading, spacing: 16) {
            answerCard(count: summary.count, place: place,
                       markers: model.markers(for: detections))
            measures(summary)
            if !summary.perDay.isEmpty {
                histogram(summary)
            }
            SheetButton(title: "Comment c'est calculé ?",
                        summary: "Zone, découpage en tranches de 5 jours, données NRT / SP",
                        icon: "function", color: .red) {
                methodNote
            }
        }
    }

    /// Héros : la carte des détections en grand + leur nombre + réponse en une phrase.
    private func answerCard(count: Int, place: Place, markers: [FireDetection]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HeroCard(value: "\(count)",
                     caption: count > 1 ? "points chauds" : "point chaud",
                     sentence: model.answer(count: count, placeName: place.name),
                     color: count == 0 ? .green : .red) {
                map(markers, place: place)
            }
            legend
            if count > markers.count {
                Text("Seules les \(markers.count) détections les plus puissantes sont dessinées (sur \(count)).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Chiffres clés.
    private func measures(_ summary: FireSummary) -> some View {
        TileGrid {
            MeasureTile(title: "Détections",
                        value: "\(summary.count)",
                        caption: "dans le cercle de \(model.radiusKm.fr(0)) km",
                        icon: "flame.fill", color: .red)
            MeasureTile(title: "Jours touchés",
                        value: "\(summary.perDay.count) / \(model.periodDays)",
                        caption: "jours avec au moins une détection",
                        icon: "calendar", color: .orange)
            MeasureTile(title: "Jour le plus actif",
                        value: summary.mostActiveDay.map { FireModel.displayDay($0.day) } ?? "—",
                        caption: summary.mostActiveDay.map { "\($0.count) détection(s)" } ?? "aucune détection",
                        icon: "chart.bar.fill", color: .orange)
            MeasureTile(title: "Feu le plus puissant",
                        value: summary.strongest.map { "\($0.frp.fr(1)) MW" } ?? "—",
                        caption: summary.strongest.map {
                            "le \(FireModel.displayDay($0.date)) à \(FireModel.displayTime($0.time))"
                        } ?? "puissance radiative (FRP)",
                        icon: "bolt.fill", color: .pink)
        }
    }

    /// Carte : cercle de recherche + un MapCircle par détection (couleur = confiance, taille = FRP).
    private func map(_ markers: [FireDetection], place: Place) -> some View {
        let span = model.radiusKm * 2_400    // diamètre du cercle + marge, en mètres
        return Map(initialPosition: .region(MKCoordinateRegion(center: place.coordinate,
                                                               latitudinalMeters: span,
                                                               longitudinalMeters: span))) {
            MapCircle(center: place.coordinate, radius: model.radiusKm * 1_000)
                .foregroundStyle(.red.opacity(0.06))
                .stroke(.red.opacity(0.6), lineWidth: 1.5)
            Marker(place.name, systemImage: "mappin", coordinate: place.coordinate)
                .tint(.blue)
            ForEach(markers) { detection in
                MapCircle(center: detection.coordinate, radius: markerRadius(detection))
                    .foregroundStyle(color(for: detection.confidence).opacity(0.75))
            }
        }
        .id("\(place.id)-\(model.radiusKm)")      // recentre la carte si le lieu ou le rayon change
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    /// Rayon du cercle dessiné : proportionnel à la taille de la carte, grossi selon la FRP.
    private func markerRadius(_ detection: FireDetection) -> Double {
        let base = model.radiusKm * 15                      // 25 km → 375 m (taille d'un pixel VIIRS)
        return base * (1 + min(detection.frp, 100) / 25)    // jusqu'à ×5 pour les feux les plus puissants
    }

    private func color(for confidence: FireConfidence) -> Color {
        switch confidence {
        case .low:     .yellow
        case .nominal: .orange
        case .high:    .red
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(FireConfidence.allCases, id: \.self) { confidence in
                HStack(spacing: 4) {
                    Circle().fill(color(for: confidence)).frame(width: 10, height: 10)
                    Text("Confiance \(confidence.label.lowercased())")
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    /// Bonus du sujet : histogramme des détections par jour.
    private func histogram(_ summary: FireSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Détections par jour")
                .font(.subheadline.bold())
            Chart(summary.perDay) { day in
                BarMark(x: .value("Jour", FireModel.date(fromISO: day.day) ?? .now, unit: .day),
                        y: .value("Détections", day.count))
                    .foregroundStyle(LinearGradient(colors: [.orange, .red],
                                                    startPoint: .bottom, endPoint: .top))
            }
            // Axe = toute la période choisie (les jours sans détection restent visibles),
            // une étiquette tous les N jours, en français.
            .chartXScale(domain: model.chartDomain)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: model.axisStrideDays)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(FireModel.french))
                }
            }
            .frame(height: 200)
        }
    }

    private var methodNote: some View {
        Text("""
        Méthode : capteur VIIRS du satellite NOAA-20 (pixels de 375 m). \
        On interroge un carré de ± \(model.radiusKm.fr(0)) km (un degré de longitude mesure 111 km × cos(latitude)), \
        puis on ne garde que les détections situées dans le cercle. FIRMS limite une requête à 5 jours : \
        la période est découpée et les requêtes partent en parallèle. Données définitives (SP) quand elles existent, \
        sinon quasi temps réel (NRT). Heures en UTC. FRP = puissance radiative du feu, en mégawatts.
        """)
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Aperçu

#if DEBUG
/// Faux service : 3 détections autour du lieu, sans réseau ni clé.
private struct FakeFireService: FireService {
    func detections(around place: Place, radiusKm: Double,
                    from start: Date, to end: Date) async throws -> [FireDetection] {
        let last = FireMath.dayString(end)
        return [
            FireDetection(latitude: place.latitude + 0.05, longitude: place.longitude + 0.08,
                          date: last, time: "1342", frp: 24.5, confidence: .high, isDay: true),
            FireDetection(latitude: place.latitude - 0.10, longitude: place.longitude + 0.02,
                          date: last, time: "215", frp: 3.2, confidence: .nominal, isDay: false),
            FireDetection(latitude: place.latitude + 0.12, longitude: place.longitude - 0.15,
                          date: FireMath.dayString(start), time: "1250", frp: 1.1, confidence: .low, isDay: true),
        ]
    }
}

#Preview {
    let store = LocationStore()
    store.select(.orleans)
    return FireView(service: FakeFireService())
        .environment(store)
}
#endif
