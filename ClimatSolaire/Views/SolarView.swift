//
//  SolarView.swift
//  ClimatSolaire
//
//  Created by tplocal on 13/12/2026.
//

import SwiftUI
import Charts

/// Fonctionnalité 2 : « Combien un toit produirait-il en énergie solaire ? »
/// Vue passive (MVVM) : affiche l'état de `SolarModel` et la saisie de l'installation.
struct SolarView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(InstallationStore.self) private var installation
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var model: SolarModel

    /// Noms courts des mois pour le graphique.
    static let monthNames = ["Jan", "Fév", "Mar", "Avr", "Mai", "Juin",
                             "Juil", "Aoû", "Sep", "Oct", "Nov", "Déc"]

    init(service: (any SolarResourceService)? = nil) {
        _model = State(initialValue: SolarModel(service: service))
    }

    var body: some View {
        StateView(hasPlace: locationStore.selectedPlace != nil,
                  state: model.state,
                  retry: { await reload() }) { irradiance in
            let estimate = model.estimate(irradiance: irradiance,
                                          peakPowerKWc: installation.effectivePeakPower)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    answerCard(estimate)
                    SheetButton(title: "Votre installation",
                                summary: "\(installation.effectivePeakPower.fr(1)) kWc · touchez pour modifier (kWc ou m²)",
                                icon: "square.grid.3x3.fill", color: .orange) {
                        installationEditor
                    }
                    measures(estimate)
                    productionChart(estimate)
                    SheetButton(title: "Comment c'est calculé ?",
                                summary: "Puissance × ensoleillement × jours × pertes",
                                icon: "function", color: .orange) {
                        methodNote
                    }
                }
                .padding()
                .readableWidth()
            }
        }
        .safeAreaInset(edge: .bottom) {
            SourceFooter(text: "Source : NASA POWER, ensoleillement ALLSKY_SFC_SW_DWN (climatologie mensuelle, ciel réel, plan horizontal).")
        }
        .task(id: locationStore.selectedPlace) { await reload() }
        .cacheToast(trigger: model.cacheHits)
    }

    private func reload() async {
        guard let place = locationStore.selectedPlace else { return }
        await model.load(for: place)
    }

    // MARK: - Morceaux d'écran

    /// Héros : soleil animé + production annuelle + réponse en une phrase.
    private func answerCard(_ estimate: SolarEstimate) -> some View {
        HeroCard(value: "\(estimate.annualKWh.fr(0)) kWh",
                 caption: "par an",
                 sentence: model.answer(for: estimate, placeName: locationStore.selectedPlace?.name ?? "ce lieu"),
                 color: .orange) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 52))
                .symbolRenderingMode(.multicolor)
                .symbolEffect(.pulse, options: .repeating)
                .accessibilityHidden(true)
        }
    }

    /// Saisie de l'installation : en kWc OU en m² (sujet F2).
    /// Les valeurs sont gardées dans InstallationStore (partagé avec F3, mémorisé).
    private var installationEditor: some View {
        @Bindable var installation = installation
        let efficiency = (Constants.Solar.moduleEfficiency * 100).fr(0)

        return VStack(alignment: .leading, spacing: 12) {
            Label("Votre installation", systemImage: "square.grid.3x3.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.orange)

            Picker("Saisie", selection: $installation.mode) {
                ForEach(SizingMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            switch installation.mode {
            case .peakPower:
                Stepper(value: $installation.peakPowerKWc, in: 0.5...36, step: 0.5) {
                    LabeledContent("Puissance crête", value: "\(installation.peakPowerKWc.fr(1)) kWc")
                }
                Text("≈ \(installation.equivalentArea.fr(0)) m² de panneaux (rendement des modules : \(efficiency) %)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .area:
                Stepper(value: $installation.areaM2, in: 2...200, step: 1) {
                    LabeledContent("Surface de panneaux", value: "\(installation.areaM2.fr(0)) m²")
                }
                Text("≈ \(installation.effectivePeakPower.fr(1)) kWc (rendement des modules : \(efficiency) %)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    /// Chiffres clés.
    private func measures(_ estimate: SolarEstimate) -> some View {
        TileGrid {
            MeasureTile(title: "Production annuelle",
                        value: "\(estimate.annualKWh.fr(0)) kWh",
                        caption: "par an, pertes comprises",
                        icon: "bolt.fill", color: .orange)
            MeasureTile(title: "Productible",
                        value: "\(estimate.specificYield.fr(0)) kWh/kWc",
                        caption: "à comparer avec PVGIS",
                        icon: "gauge.with.dots.needle.67percent", color: .yellow)
            MeasureTile(title: "Ensoleillement",
                        value: "\(estimate.annualIrradiance.fr(0)) kWh/m²",
                        caption: "reçu au sol sur un an",
                        icon: "sun.max", color: .orange)
            MeasureTile(title: "Meilleur mois",
                        value: Self.monthNames[estimate.bestMonth.month - 1],
                        caption: "\(estimate.bestMonth.kWh.fr(0)) kWh (plus faible : \(Self.monthNames[estimate.worstMonth.month - 1]))",
                        icon: "calendar", color: .red)
        }
    }

    /// Détail mois par mois (graphique en barres, « apprécié » par le sujet).
    private func productionChart(_ estimate: SolarEstimate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Production mois par mois")
                .font(.subheadline.bold())
            Chart(estimate.monthly) { month in
                BarMark(x: .value("Mois", Self.monthNames[month.month - 1]),
                        y: .value("Production (kWh)", month.kWh))
                    .foregroundStyle(LinearGradient(colors: [.yellow, .orange],
                                                    startPoint: .bottom, endPoint: .top))
                    .cornerRadius(4)
            }
            .chartYAxisLabel("kWh")
            .frame(height: sizeClass == .regular ? 340 : 240)
        }
    }

    /// Le modèle de calcul expliqué (exigence du sujet : grandeurs, pertes, hypothèses).
    private var methodNote: some View {
        let pr = Constants.Solar.performanceRatio.fr(2)
        let losses = ((1 - Constants.Solar.performanceRatio) * 100).fr(0)
        let kWcPerM2 = Constants.Solar.moduleEfficiency.fr(2)

        return VStack(alignment: .leading, spacing: 8) {
            Label("Comment c'est calculé ?", systemImage: "info.circle")
                .font(.subheadline.bold())
            noteRow("Grandeurs",
                    "H = ensoleillement moyen reçu au sol chaque jour du mois (kWh/m²/jour), en ciel réel, sur un plan horizontal. P = puissance crête des panneaux (kWc), mesurée sous 1 000 W/m².")
            noteRow("Calcul",
                    "Production du mois = P × H × nombre de jours × PR. H kWh/m² correspond à H heures de plein soleil.")
            noteRow("Pertes",
                    "PR (ratio de performance) = \(pr) : environ \(losses) % de pertes (échauffement des panneaux, onduleur, câbles, salissures).")
            noteRow("Hypothèses",
                    "1 m² de panneau ≈ \(kWcPerM2) kWc (rendement des modules de 20 %). Panneaux supposés à plat : estimation prudente ; inclinés plein sud, ils produiraient environ 10 à 15 % de plus.")
            noteRow("Vérification",
                    "Ordre de grandeur comparé au simulateur européen PVGIS.")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func noteRow(_ title: String, _ text: String) -> some View {
        (Text(title + " : ").bold() + Text(text))
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Aperçu (faux service, sans réseau)

#if DEBUG
private struct PreviewSolarService: SolarResourceService {
    func monthlyIrradiance(latitude: Double, longitude: Double) async throws -> CachedResult<[MonthlyIrradiance]> {
        let values = [1.0, 1.8, 3.0, 4.3, 5.2, 5.8, 5.9, 5.1, 3.7, 2.3, 1.2, 0.8]
        let months = values.enumerated().map { MonthlyIrradiance(month: $0.offset + 1, kWhPerM2PerDay: $0.element) }
        return CachedResult(value: months, fromCache: false)
    }
}

#Preview {
    let store = LocationStore()
    store.select(.orleans)
    return NavigationStack {
        SolarView(service: PreviewSolarService())
            .navigationTitle("Production")
    }
    .environment(store)
    .environment(InstallationStore())
}
#endif
