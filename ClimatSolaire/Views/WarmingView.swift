//
//  WarmingView.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI
import Charts

/// Les deux affichages demandés par le sujet, avec bascule.
enum WarmingDisplay: String, CaseIterable, Identifiable {
    case cards = "Cartes"
    case chart = "Graphique"
    var id: Self { self }
}

/// Fonctionnalité 1 : « De combien votre ville s'est-elle réchauffée ? »
/// Vue passive (MVVM) : elle affiche l'état de `WarmingModel`.
struct WarmingView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(\.horizontalSizeClass) private var sizeClass   // adaptation iPhone / iPad
    @State private var model: WarmingModel
    /// Choix Cartes/Graphique mémorisé (AppStorage, cours chap. 9).
    @AppStorage("warmingDisplay") private var display: WarmingDisplay = .cards

    init(service: (any ClimateService)? = nil) {
        _model = State(initialValue: WarmingModel(service: service))
    }

    var body: some View {
        StateView(hasPlace: locationStore.selectedPlace != nil,
                  state: model.state,
                  retry: { await reload() }) { summary in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    answerCard(summary)
                    measures(summary)

                    Picker("Affichage", selection: $display) {
                        ForEach(WarmingDisplay.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .sensoryFeedback(.selection, trigger: display)    // petit retour haptique

                    switch display {
                    case .cards: yearCards(summary)
                    case .chart: temperatureChart(summary)
                    }

                    SheetButton(title: "Comment c'est calculé ?",
                                summary: "Droite de tendance et comparaison des décennies",
                                icon: "function", color: .pink) {
                        methodNote
                    }
                }
                .padding()
                .readableWidth()
            }
        }
        .safeAreaInset(edge: .bottom) {
            SourceFooter(text: "Source : NASA POWER, température à 2 m (T2M), moyennes annuelles depuis 1981.")
        }
        // Recharge à chaque changement de lieu ; annule le chargement précédent.
        .task(id: locationStore.selectedPlace) { await reload() }
        .cacheToast(trigger: model.cacheHits)
    }

    private func reload() async {
        guard let place = locationStore.selectedPlace else { return }
        await model.load(for: place)
    }

    // MARK: - Morceaux d'écran

    /// Héros : bandes climatiques + réchauffement total + réponse en une phrase.
    private func answerCard(_ summary: WarmingSummary) -> some View {
        HeroCard(value: "\(summary.totalChange.fr(1, signed: true)) °C",
                 caption: "depuis \(summary.firstYear)",
                 sentence: model.answer(for: summary, placeName: locationStore.selectedPlace?.name ?? "ce lieu"),
                 color: .pink) {
            ClimateStripes(summary: summary)
        }
    }

    /// Les deux mesures du sujet + années extrêmes.
    private func measures(_ summary: WarmingSummary) -> some View {
        let decades = summary.decadeComparison
        return TileGrid {
            MeasureTile(title: "Tendance",
                        value: "\(summary.trend.perDecade.fr(2, signed: true)) °C",
                        caption: "par décennie (droite de tendance)",
                        icon: "chart.line.uptrend.xyaxis", color: .pink)
            MeasureTile(title: "10 dernières − 10 premières",
                        value: "\(decades.difference.fr(1, signed: true)) °C",
                        caption: "\(decades.first.fr()) °C → \(decades.last.fr()) °C",
                        icon: "arrow.left.and.right", color: .orange)
            MeasureTile(title: "Année la plus chaude",
                        value: String(summary.warmest.year),
                        caption: "\(summary.warmest.celsius.fr()) °C",
                        icon: "sun.max.fill", color: .red)
            MeasureTile(title: "Année la plus froide",
                        value: String(summary.coldest.year),
                        caption: "\(summary.coldest.celsius.fr()) °C",
                        icon: "snowflake", color: .blue)
        }
    }

    /// Une carte par année ; le nombre de cartes par ligne s'adapte à la largeur.
    private func yearCards(_ summary: WarmingSummary) -> some View {
        let minWidth: CGFloat = sizeClass == .regular ? 110 : 80
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minWidth), spacing: 8)], spacing: 8) {
            ForEach(summary.years) { year in
                VStack(spacing: 4) {
                    Text(String(year.year))
                        .font(.caption.bold())
                    Text("\(year.celsius.fr()) °C")
                        .font(.headline.monospacedDigit())
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(Self.textColor(for: summary.relativeWarmth(of: year)))
                .background(Self.color(for: summary.relativeWarmth(of: year)),
                            in: RoundedRectangle(cornerRadius: 10))
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Graphique Swift Charts : températures annuelles + droite de tendance en pointillés.
    private func temperatureChart(_ summary: WarmingSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(summary.years) { year in
                    LineMark(x: .value("Année", year.year),
                             y: .value("Température", year.celsius),
                             series: .value("Série", "Moyenne annuelle"))
                        .foregroundStyle(.pink)
                    PointMark(x: .value("Année", year.year),
                              y: .value("Température", year.celsius))
                        .foregroundStyle(.pink)
                }
                ForEach([summary.firstYear, summary.lastYear], id: \.self) { year in
                    LineMark(x: .value("Année", year),
                             y: .value("Température", summary.trend.value(at: year)),
                             series: .value("Série", "Tendance"))
                        .foregroundStyle(.gray)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                }
            }
            .chartXScale(domain: summary.firstYear...summary.lastYear)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: .stride(by: 10)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let year = value.as(Int.self) { Text(String(year)) }   // « 2000 », pas « 2 000 »
                    }
                }
            }
            .chartYAxisLabel("°C")
            .frame(height: sizeClass == .regular ? 360 : 260)

            HStack(spacing: 16) {
                Label("Moyenne annuelle", systemImage: "circle.fill").foregroundStyle(.pink)
                Label("Tendance", systemImage: "line.diagonal").foregroundStyle(.gray)
            }
            .font(.caption)
        }
    }

    /// Justification des mesures (le sujet demande de « proposer et justifier »).
    private var methodNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Comment c'est calculé ?", systemImage: "info.circle")
                .font(.subheadline.bold())
            Text("La tendance est une droite de régression calculée sur toutes les années : une année exceptionnelle la perturbe peu. L'écart entre les moyennes des 10 premières et des 10 dernières années donne un ordre de grandeur simple à comprendre. Le réchauffement total se lit sur la droite de tendance, entre la première et la dernière année complète.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    /// Palette des « bandes du réchauffement » (Ed Hawkins) :
    /// bleu foncé (année la plus froide) → blanc cassé → rouge foncé (année la plus chaude).
    /// `mix(with:by:)` (iOS 18) mélange deux couleurs dans la proportion donnée.
    static func color(for warmth: Double) -> Color {
        let cold = Color(red: 0.03, green: 0.19, blue: 0.42)
        let neutral = Color(red: 0.97, green: 0.95, blue: 0.93)
        let hot = Color(red: 0.60, green: 0.05, blue: 0.08)
        return warmth < 0.5
            ? cold.mix(with: neutral, by: warmth * 2)
            : neutral.mix(with: hot, by: (warmth - 0.5) * 2)
    }

    /// Texte lisible sur cette couleur : noir sur les teintes claires du milieu, blanc sinon.
    static func textColor(for warmth: Double) -> Color {
        abs(warmth - 0.5) < 0.25 ? .black : .white
    }
}

/// Une petite tuile de mesure (fond verre dépoli teinté, chiffre en police arrondie).
struct MeasureTile: View {
    let title: String
    let value: String
    let caption: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .foregroundStyle(color)
            Text(value)
                .font(.system(.title2, design: .rounded).bold().monospacedDigit())
                .contentTransition(.numericText())
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(tint: color, cornerRadius: 14)
        .animation(.smooth, value: value)
    }
}

// MARK: - Aperçu (faux service, sans réseau)

#if DEBUG
private struct PreviewClimateService: ClimateService {
    func annualTemperatures(latitude: Double, longitude: Double) async throws -> CachedResult<[YearTemperature]> {
        let years = (1981...2025).map { year in
            YearTemperature(year: year,
                            celsius: 10.5 + Double(year - 1981) * 0.04 + sin(Double(year)) * 0.4)
        }
        return CachedResult(value: years, fromCache: false)
    }
}

#Preview {
    let store = LocationStore()
    store.select(.orleans)
    return NavigationStack {
        WarmingView(service: PreviewClimateService())
            .navigationTitle("Réchauffement")
    }
    .environment(store)
}
#endif
