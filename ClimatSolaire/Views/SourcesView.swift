//
//  SourcesView.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import SwiftUI

/// Écran « Sources et hypothèses » (sujet : citer les sources des données dans l'application).
/// Contenu statique : pas de ViewModel nécessaire. Les hypothèses sont lues dans Constants,
/// donc l'écran reste toujours cohérent avec les calculs.
struct SourcesView: View {
    @Environment(\.dismiss) private var dismiss

    /// Une source de données citée dans l'application.
    struct DataSource: Identifiable {
        let name: String
        let usage: String
        let url: String
        let icon: String
        var id: String { name }
    }

    static let sources: [DataSource] = [
        DataSource(name: "NASA POWER",
                   usage: "Températures mensuelles depuis 1981 (Réchauffement) et ensoleillement ALLSKY_SFC_SW_DWN (Production, Rentabilité).",
                   url: "https://power.larc.nasa.gov",
                   icon: "thermometer.sun"),
        DataSource(name: "NASA FIRMS",
                   usage: "Détections de points chauds VIIRS du satellite NOAA-20, pixels de 375 m (Feux).",
                   url: "https://firms.modaps.eosdis.nasa.gov",
                   icon: "flame"),
        DataSource(name: "CRE — tarifs réglementés (data.gouv.fr)",
                   usage: "Prix du kWh et abonnement du tarif Bleu option Base, lus via l'API tabulaire de data.gouv.fr (Rentabilité).",
                   url: "https://www.data.gouv.fr",
                   icon: "eurosign.circle"),
        DataSource(name: "Arrêté tarifaire du 1er juin 2026",
                   usage: "Tarif de rachat du surplus photovoltaïque (≤ 9 kWc) en vigueur depuis le 5 juin 2026 (Rentabilité).",
                   url: "https://www.legifrance.gouv.fr",
                   icon: "doc.text"),
        DataSource(name: "Nominatim / OpenStreetMap",
                   usage: "Recherche d'un lieu par son nom et nom du lieu d'un point de la carte. © contributeurs OpenStreetMap, licence ODbL.",
                   url: "https://www.openstreetmap.org/copyright",
                   icon: "magnifyingglass"),
        DataSource(name: "Apple MapKit",
                   usage: "Fond de carte (choix du lieu, carte des feux).",
                   url: "https://developer.apple.com/maps/",
                   icon: "map"),
        DataSource(name: "PVGIS (Commission européenne)",
                   usage: "Outil de référence utilisé pour vérifier l'ordre de grandeur de la production estimée.",
                   url: "https://re.jrc.ec.europa.eu/pvg_tools/fr/",
                   icon: "checkmark.seal"),
    ]

    var body: some View {
        List {
            Section("Données utilisées") {
                ForEach(Self.sources) { source in
                    if let url = URL(string: source.url) {
                        Link(destination: url) {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(source.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text(source.usage)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: source.icon)
                            }
                        }
                    }
                }
            }

            Section("Hypothèses — Production") {
                hypothesis("Ratio de performance",
                           "\((Constants.Solar.performanceRatio * 100).fr(0)) % (pertes : onduleur, câbles, chaleur, salissures)")
                hypothesis("Rendement des modules",
                           "\((Constants.Solar.moduleEfficiency * 100).fr(0)) % (pour convertir m² ↔ kWc)")
                hypothesis("Orientation",
                           "Ensoleillement sur plan horizontal : estimation prudente (un toit bien orienté et incliné produit un peu plus)")
            }

            Section("Hypothèses — Rentabilité") {
                hypothesis("Prix d'installation",
                           "Interpolé entre \(priceGrid) (\(Constants.Payback.priceReferenceSource))")
                hypothesis("Rachat du surplus",
                           "\((Constants.Payback.feedInTariff * 100).fr(1)) c€/kWh depuis le \(Constants.Payback.feedInTariffDate), contrat de \(Constants.Payback.feedInContractYears) ans, +\((Constants.Payback.feedInIndexation * 100).fr(0)) %/an")
                hypothesis("Tarif d'électricité",
                           "Tarif Bleu option Base, \(Constants.Payback.subscribedPowerKVA) kVA (CRE)")
                hypothesis("Autoconsommation par défaut",
                           "\((Constants.Payback.defaultSelfConsumption * 100).fr(0)) % (modifiable)")
                hypothesis("Hausse du prix de l'électricité",
                           "+\((Constants.Payback.defaultPriceGrowth * 100).fr(0)) %/an par défaut (modifiable)")
                hypothesis("Vieillissement des panneaux",
                           "−\((Constants.Payback.panelDegradation * 100).fr(1)) %/an de production")
                hypothesis("Durée étudiée", "\(Constants.Payback.horizonYears) ans")
            }

            Section("Feux") {
                hypothesis("Détection",
                           "Un pixel anormalement chaud n'est pas forcément un incendie (brûlage agricole, torchère, industrie…)")
                hypothesis("Données",
                           "Définitives (SP) quand elles existent, sinon quasi temps réel (NRT). Heures en UTC.")
            }

            Section {
                if let url = URL(string: Constants.App.repositoryURL) {
                    Link(destination: url) {
                        Label("Code source sur GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
            } footer: {
                Text("Projet SAM9DNAR — Université d'Orléans, 2026. Les estimations sont indicatives et ne remplacent pas l'étude d'un professionnel.")
            }
        }
        .navigationTitle("Sources et hypothèses")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("OK") { dismiss() }
            }
        }
    }

    /// « 1 kWc : 3 200 €/kWc · 3 kWc : 2 500 €/kWc · … »
    private var priceGrid: String {
        Constants.Payback.priceReferencePoints
            .map { "\($0.kWc.fr(0)) kWc : \($0.eurosPerKWc.fr(0)) €/kWc" }
            .joined(separator: " · ")
    }

    private func hypothesis(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.bold())
            Text(value)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack { SourcesView() }
}
