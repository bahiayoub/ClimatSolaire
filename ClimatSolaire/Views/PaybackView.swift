//
//  PaybackView.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import SwiftUI
import Charts

/// Fonctionnalité 3 : « En combien d'années l'installation serait-elle amortie ? »
/// Vue passive (MVVM) : affiche l'état de `PaybackModel` et lui transmet les réglages.
struct PaybackView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(InstallationStore.self) private var installation
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var model: PaybackModel

    init(solarService: (any SolarResourceService)? = nil,
         tariffService: (any TariffService)? = nil) {
        _model = State(initialValue: PaybackModel(solarService: solarService,
                                                  tariffService: tariffService))
    }

    var body: some View {
        StateView(hasPlace: locationStore.selectedPlace != nil,
                  state: model.state,
                  retry: { await reload() }) { data in
            let result = model.result(for: data, peakPowerKWc: installation.effectivePeakPower)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    answerCard(result)
                    measures(result, tariff: data.tariff)
                    SheetButton(title: "Vos hypothèses",
                                summary: "\(model.investment(peakPowerKWc: installation.effectivePeakPower).fr(0)) € · autoconsommation \((model.selfConsumptionRate * 100).fr(0)) % · prix \((model.priceGrowth * 100).fr(0, signed: true)) %/an",
                                icon: "slider.horizontal.3", color: .green) {
                        assumptionsEditor
                    }
                    gainsChart(result)
                    SheetButton(title: "Comment c'est calculé ?",
                                summary: "Simulation année par année sur \(Constants.Payback.horizonYears) ans",
                                icon: "function", color: .green) {
                        methodNote(tariff: data.tariff)
                    }
                }
                .padding()
                .readableWidth()
            }
        }
        .safeAreaInset(edge: .bottom) {
            SourceFooter(text: "Sources : CRE (tarif Bleu Base, data.gouv.fr), arrêté du 1er juin 2026 (rachat du surplus), NASA POWER (production), baromètres de devis 2025-2026.")
        }
        .task(id: locationStore.selectedPlace) { await reload() }
        .cacheToast(trigger: model.cacheHits)
    }

    private func reload() async {
        guard let place = locationStore.selectedPlace else { return }
        await model.load(for: place)
    }

    // MARK: - Morceaux d'écran

    /// Héros : anneau du temps de retour + gain annuel + réponse en une phrase.
    private func answerCard(_ result: PaybackResult) -> some View {
        HeroCard(value: "\(result.firstYear.gain.fr(0)) €",
                 caption: "de gain la 1re année",
                 sentence: model.answer(for: result),
                 color: .green) {
            PaybackRing(paybackYears: result.paybackYears, horizon: Constants.Payback.horizonYears)
        }
    }

    /// Le minimum exigé (temps de retour, gain annuel) + le contexte.
    private func measures(_ result: PaybackResult, tariff: ElectricityTariff) -> some View {
        TileGrid {
            MeasureTile(title: "Temps de retour",
                        value: result.paybackYears.map { "\($0.fr(1)) ans" }
                               ?? "> \(Constants.Payback.horizonYears) ans",
                        caption: "gains cumulés ≥ coût",
                        icon: "hourglass", color: .green)
            MeasureTile(title: "Gain annuel",
                        value: "\(result.firstYear.gain.fr(0)) €",
                        caption: "1re année : \(result.firstYear.savings.fr(0)) € économisés + \(result.firstYear.sales.fr(0)) € de revente",
                        icon: "banknote", color: .mint)
            MeasureTile(title: "Investissement",
                        value: "\(result.investment.fr(0)) €",
                        caption: model.usesCustomQuote ? "votre devis" : "prix de référence",
                        icon: "hammer", color: .orange)
            MeasureTile(title: "Bilan sur \(Constants.Payback.horizonYears) ans",
                        value: "\(result.netGain.fr(0, signed: true)) €",
                        caption: "gains cumulés − investissement",
                        icon: "chart.line.uptrend.xyaxis", color: result.netGain >= 0 ? .green : .red)
            MeasureTile(title: "Prix du kWh (CRE)",
                        value: "\(tariff.pricePerKWhTTC.fr(4)) €",
                        caption: "tarif Bleu Base \(tariff.subscribedPowerKVA) kVA TTC, en vigueur",
                        icon: "bolt.fill", color: .yellow)
        }
    }

    /// Les hypothèses que l'utilisateur peut modifier (exigence du sujet).
    private var assumptionsEditor: some View {
        @Bindable var model = model
        let peakPower = installation.effectivePeakPower
        let reference = model.referenceCost(peakPowerKWc: peakPower)
        let pricePerKWc = reference / max(peakPower, 0.1)

        return VStack(alignment: .leading, spacing: 14) {
            Label("Vos hypothèses", systemImage: "slider.horizontal.3")
                .font(.subheadline.bold())
                .foregroundStyle(.green)

            // Installation : la même qu'en F2 (InstallationStore partagé).
            LabeledContent("Installation", value: "\(peakPower.fr(1)) kWc")
            Text("Modifiable dans l'onglet Production.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            // 1. Coût réel du devis
            Toggle("J'ai un devis", isOn: Binding(
                get: { model.usesCustomQuote },
                set: { model.setUsesCustomQuote($0, peakPowerKWc: peakPower) }))
            if model.usesCustomQuote {
                HStack {
                    TextField("Montant du devis", value: $model.customQuote,
                              format: .number.precision(.fractionLength(0)))
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                    Text("€")
                    Stepper("", value: $model.customQuote, in: 0...100_000, step: 100)
                        .labelsHidden()
                }
            } else {
                Text("Prix de référence : \(reference.fr(0)) € (≈ \(pricePerKWc.fr(0)) €/kWc, \(Constants.Payback.priceReferenceSource))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // 2. Taux d'autoconsommation
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Autoconsommation", value: "\((model.selfConsumptionRate * 100).fr(0)) %")
                Slider(value: $model.selfConsumptionRate, in: 0...1, step: 0.05)
                Text("Part de la production consommée chez vous : chaque kWh autoconsommé évite d'acheter un kWh ; le reste est revendu \((Constants.Payback.feedInTariff * 100).fr(1)) c€/kWh.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // 3. Évolution du prix de l'électricité
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Hausse du prix de l'électricité",
                               value: "\((model.priceGrowth * 100).fr(1)) %/an")
                Slider(value: $model.priceGrowth, in: 0...0.08, step: 0.005)
            }
        }
        .padding()
        .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    /// Gains cumulés comparés au coût (graphique « apprécié » par le sujet).
    private func gainsChart(_ result: PaybackResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Gains cumulés comparés au coût")
                .font(.subheadline.bold())
            Chart {
                ForEach(result.years) { year in
                    AreaMark(x: .value("Année", Double(year.year)),
                             y: .value("Gains cumulés", year.cumulativeGain))
                        .foregroundStyle(.green.opacity(0.15))
                    LineMark(x: .value("Année", Double(year.year)),
                             y: .value("Gains cumulés", year.cumulativeGain))
                        .foregroundStyle(.green)
                }
                RuleMark(y: .value("Coût", result.investment))
                    .foregroundStyle(.red)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Coût : \(result.investment.fr(0)) €")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                if let payback = result.paybackYears {
                    RuleMark(x: .value("Retour", payback))
                        .foregroundStyle(.gray)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text("\(payback.fr(1)) ans")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .chartXScale(domain: 0...Double(Constants.Payback.horizonYears))
            .chartXAxis {
                AxisMarks(values: .stride(by: 5)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let year = value.as(Double.self) { Text("\(Int(year)) ans") }
                    }
                }
            }
            .chartYAxisLabel("€")
            .frame(height: sizeClass == .regular ? 340 : 240)

            HStack(spacing: 16) {
                Label("Gains cumulés", systemImage: "circle.fill").foregroundStyle(.green)
                Label("Coût de l'installation", systemImage: "line.diagonal").foregroundStyle(.red)
            }
            .font(.caption)
        }
    }

    /// Le modèle expliqué : grandeurs, hypothèses et sources datées.
    private func methodNote(tariff: ElectricityTariff) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Comment c'est calculé ?", systemImage: "info.circle")
                .font(.subheadline.bold())
            noteRow("Chaque année",
                    "gain = production autoconsommée × prix du kWh + production injectée × tarif de rachat.")
            noteRow("Prix du kWh",
                    "tarif réglementé Bleu option Base (\(tariff.subscribedPowerKVA) kVA, TTC) en vigueur, publié par la CRE ; il augmente de \((model.priceGrowth * 100).fr(1)) %/an (réglable). L'abonnement ne change pas avec des panneaux : il n'est pas compté.")
            noteRow("Rachat du surplus",
                    "\((Constants.Payback.feedInTariff * 100).fr(1)) c€/kWh HT (arrêté tarifaire, demandes depuis le \(Constants.Payback.feedInTariffDate)), indexé de \((Constants.Payback.feedInIndexation * 100).fr(0)) %/an pendant \(Constants.Payback.feedInContractYears) ans, puis plus rien.")
            noteRow("Panneaux",
                    "production de l'onglet Production ; ils perdent \((Constants.Payback.panelDegradation * 100).fr(1)) % par an.")
            noteRow("Prix de l'installation",
                    "valeurs de référence (\(Constants.Payback.priceReferenceSource)) interpolées selon la puissance, ou votre devis.")
            noteRow("Temps de retour",
                    "première année où les gains cumulés dépassent l'investissement (simulation sur \(Constants.Payback.horizonYears) ans).")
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

// MARK: - Aperçu (faux services, sans réseau)

#if DEBUG
private struct PreviewSolarService: SolarResourceService {
    func monthlyIrradiance(latitude: Double, longitude: Double) async throws -> CachedResult<[MonthlyIrradiance]> {
        let values = [1.0, 1.8, 3.0, 4.3, 5.2, 5.8, 5.9, 5.1, 3.7, 2.3, 1.2, 0.8]
        return CachedResult(value: values.enumerated().map {
            MonthlyIrradiance(month: $0.offset + 1, kWhPerM2PerDay: $0.element)
        }, fromCache: false)
    }
}

private struct PreviewTariffService: TariffService {
    func currentBaseTariff(subscribedPowerKVA: Int) async throws -> ElectricityTariff {
        ElectricityTariff(subscribedPowerKVA: 6, pricePerKWhTTC: 0.2001, annualFixedTTC: 190.81,
                          startDate: nil, endDate: nil)
    }
}

#Preview {
    let store = LocationStore()
    store.select(.orleans)
    return NavigationStack {
        PaybackView(solarService: PreviewSolarService(), tariffService: PreviewTariffService())
            .navigationTitle("Rentabilité")
    }
    .environment(store)
    .environment(InstallationStore())
}
#endif
