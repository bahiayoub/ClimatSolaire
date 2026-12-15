//
//  OverviewView.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import SwiftUI

/// Écran d'accueil « Mon lieu » : les 4 réponses d'un coup d'œil, chacune dans une grande
/// tuile qui ouvre l'onglet détaillé, et une fiche du lieu à partager en image.
/// Vue passive (MVVM) : elle affiche ce que prépare `OverviewModel`.
struct OverviewView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(InstallationStore.self) private var installation
    @State private var model: OverviewModel
    /// Ouvre l'onglet d'une fonctionnalité (fourni par RootView).
    let open: (AppTab) -> Void

    init(model: OverviewModel? = nil, open: @escaping (AppTab) -> Void = { _ in }) {
        _model = State(initialValue: model ?? OverviewModel())
        self.open = open
    }

    var body: some View {
        Group {
            if let place = locationStore.selectedPlace {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header(place)
                        tiles(place)
                        shareButton(place)
                    }
                    .padding()
                    .readableWidth()
                }
            } else {
                StateView(hasPlace: false, state: LoadState<Void>.idle, retry: {}) { _ in EmptyView() }
            }
        }
        // 4 tâches indépendantes : les 4 chargements se font EN PARALLÈLE,
        // et chacune est annulée si le lieu change.
        .task(id: locationStore.selectedPlace) {
            if let place = locationStore.selectedPlace { await model.warming.load(for: place) }
        }
        .task(id: locationStore.selectedPlace) {
            if let place = locationStore.selectedPlace { await model.solar.load(for: place) }
        }
        .task(id: locationStore.selectedPlace) {
            if let place = locationStore.selectedPlace { await model.payback.load(for: place) }
        }
        .task(id: locationStore.selectedPlace) {
            if let place = locationStore.selectedPlace { await model.fire.load(for: place) }
        }
    }

    // MARK: - Morceaux d'écran

    private func header(_ place: Place) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Votre lieu en un coup d'œil")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)
            Text(place.name)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .lineLimit(2)
            Text("Touchez une carte pour voir le détail.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func tiles(_ place: Place) -> some View {
        let peakPower = installation.effectivePeakPower
        let warming = model.warmingSummary
        let solar = model.solarEstimate(peakPowerKWc: peakPower)
        let payback = model.paybackResult(peakPowerKWc: peakPower)
        let fires = model.fireCount(around: place)

        return TileGrid {
            OverviewTile(title: "Réchauffement", icon: "thermometer.sun.fill", color: .pink,
                         value: warming.map { "\($0.totalChange.fr(1, signed: true)) °C" },
                         caption: warming.map { "depuis \($0.firstYear) (tendance)" } ?? "température moyenne",
                         failed: model.warming.state.isFailed,
                         action: { open(.warming) }) {
                if let warming {
                    ClimateStripes(summary: warming, height: 44, showsYears: false)
                }
            }
            OverviewTile(title: "Production", icon: "sun.max.fill", color: .orange,
                         value: solar.map { "\($0.annualKWh.fr(0)) kWh" },
                         caption: "par an pour \(peakPower.fr(1)) kWc de panneaux",
                         failed: model.solar.state.isFailed,
                         action: { open(.solar) }) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 36))
                    .symbolRenderingMode(.multicolor)
            }
            OverviewTile(title: "Rentabilité", icon: "eurosign.circle.fill", color: .green,
                         value: payback.map { result in
                             result.paybackYears.map { "\($0.fr(1)) ans" } ?? "> \(Constants.Payback.horizonYears) ans"
                         },
                         caption: "pour rentabiliser l'installation",
                         failed: model.payback.state.isFailed,
                         action: { open(.payback) }) {
                MiniRing(progress: payback.map { result in
                    min((result.paybackYears ?? Double(Constants.Payback.horizonYears))
                        / Double(Constants.Payback.horizonYears), 1)
                } ?? 0)
            }
            OverviewTile(title: "Feux", icon: "flame.fill", color: .red,
                         value: fires.map { "\($0)" },
                         caption: model.fireCaption,
                         failed: model.fire.state.isFailed,
                         action: { open(.fires) }) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 36))
                    .symbolRenderingMode(.multicolor)
            }
        }
    }

    /// Bouton « Partager » : la fiche est dessinée en image (ImageRenderer) puis partagée
    /// avec la feuille de partage d'iOS (ShareLink) : Messages, Mail, Photos…
    @ViewBuilder
    private func shareButton(_ place: Place) -> some View {
        let peakPower = installation.effectivePeakPower
        if let facts = model.facts(for: place, peakPowerKWc: peakPower),
           let image = Self.render(PlaceShareCard(place: place, facts: facts, peakPowerKWc: peakPower,
                                                  fireCaption: model.fireCaption)) {
            ShareLink(item: image,
                      preview: SharePreview("Fiche climat et énergie — \(place.name)", image: image)) {
                Label("Partager la fiche du lieu", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
        } else {
            Label("La fiche à partager sera prête après le chargement.", systemImage: "hourglass")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Transforme une vue SwiftUI en image (×3 pour une image nette).
    private static func render(_ card: some View) -> Image? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

/// Une grande tuile de l'écran d'accueil : titre, mini-visuel, chiffre clé, légende.
struct OverviewTile<Visual: View>: View {
    let title: String
    let icon: String
    let color: Color
    /// nil tant que la donnée n'est pas chargée.
    let value: String?
    let caption: String
    let failed: Bool
    let action: () -> Void
    @ViewBuilder let visual: Visual

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(title, systemImage: icon)
                        .font(.subheadline.bold())
                        .foregroundStyle(color)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
                visual
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                if let value {
                    Text(value)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(color.gradient)
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                } else if failed {
                    Text("Indisponible")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                        .frame(height: 36)
                }
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: color, cornerRadius: 20)
            .animation(.smooth, value: value)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Ouvre l'onglet \(title)")
    }
}

/// Petit anneau de progression (temps de retour sur 25 ans).
struct MiniRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle().stroke(.green.opacity(0.15), lineWidth: 7)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.green.gradient, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 40, height: 40)
        .animation(.smooth, value: progress)
    }
}

/// La fiche partagée en image : largeur fixe, fond clair, pas de carte MapKit
/// (ImageRenderer ne sait pas dessiner une carte).
struct PlaceShareCard: View {
    let place: Place
    let facts: PlaceFacts
    let peakPowerKWc: Double
    let fireCaption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("CLIMAT ET ÉNERGIE SOLAIRE")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text(place.name)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(Date.now.formatted(.dateTime.day().month(.wide).year().locale(FireModel.french)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ClimateStripes(summary: facts.warming, height: 60)

            row(icon: "thermometer.sun.fill", color: .pink,
                value: "\(facts.warming.totalChange.fr(1, signed: true)) °C",
                text: "de réchauffement depuis \(facts.warming.firstYear)")
            row(icon: "sun.max.fill", color: .orange,
                value: "\(facts.solar.annualKWh.fr(0)) kWh/an",
                text: "produits par \(peakPowerKWc.fr(1)) kWc de panneaux")
            row(icon: "eurosign.circle.fill", color: .green,
                value: facts.payback.paybackYears.map { "\($0.fr(1)) ans" }
                    ?? "> \(Constants.Payback.horizonYears) ans",
                text: "pour rentabiliser l'installation")
            if let fireCount = facts.fireCount {
                row(icon: "flame.fill", color: .red, value: "\(fireCount)", text: fireCaption)
            }

            Text("Sources : NASA POWER, NASA FIRMS, CRE (data.gouv.fr)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .background(LinearGradient(colors: [.indigo.opacity(0.10), .white],
                                   startPoint: .top, endPoint: .bottom))
        .background(.white)
        .environment(\.colorScheme, .light)
    }

    private func row(icon: String, color: Color, value: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.system(.title3, design: .rounded).bold())
                Text(text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
