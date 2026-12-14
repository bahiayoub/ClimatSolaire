//
//  TariffService.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation

/// Contrat d'accès au prix de l'électricité (injectable → faux service en test).
protocol TariffService {
    /// Tarif réglementé « Base » en vigueur pour une puissance souscrite (kVA).
    func currentBaseTariff(subscribedPowerKVA: Int) async throws -> ElectricityTariff
}

/// Tarifs réglementés de la CRE, jeu « Historique des tarifs réglementés de vente
/// d'électricité pour les consommateurs résidentiels », fichier « Option Base »,
/// lu via l'API tabulaire de data.gouv.fr (le CSV converti en JSON, avec filtres).
struct CRETariffService: TariffService {
    static let baseURL = URL(string: "https://tabular-api.data.gouv.fr")!
    /// Identifiant du fichier « Option Base » sur data.gouv.fr.
    static let baseOptionResourceID = "c13d05e5-9e55-4d03-bf7e-042a2ade7e49"

    var client = APIClient(baseURL: Self.baseURL)

    func currentBaseTariff(subscribedPowerKVA: Int) async throws -> ElectricityTariff {
        // Filtre côté serveur : uniquement la puissance souscrite voulue (~25 lignes).
        let page: TabularPage = try await client.get(
            "api/resources/\(Self.baseOptionResourceID)/data/",
            query: [
                URLQueryItem(name: "P_SOUSCRITE__exact", value: String(subscribedPowerKVA)),
                URLQueryItem(name: "page_size", value: "50"),
            ])
        guard let current = PaybackMath.currentTariff(page.data.compactMap(\.tariff)) else {
            throw NetworkError.decoding(DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "Aucun tarif Base pour \(subscribedPowerKVA) kVA")))
        }
        return current
    }
}

/// Une page de l'API tabulaire : { "data": [...], "links": ..., "meta": ... }.
private struct TabularPage: Decodable {
    let data: [CRERow]
}

/// Une ligne du fichier CRE. Les noms de colonnes sont ceux du CSV d'origine.
private struct CRERow: Decodable {
    let dateDebut: String?
    let dateFin: String?
    let puissance: FlexibleDouble?
    let partFixeTTC: FlexibleDouble?
    let partVariableTTC: FlexibleDouble?

    enum CodingKeys: String, CodingKey {
        case dateDebut = "DATE_DEBUT"
        case dateFin = "DATE_FIN"
        case puissance = "P_SOUSCRITE"
        case partFixeTTC = "PART_FIXE_TTC"
        case partVariableTTC = "PART_VARIABLE_TTC"
    }

    var tariff: ElectricityTariff? {
        guard let price = partVariableTTC?.value, let power = puissance?.value else { return nil }
        return ElectricityTariff(subscribedPowerKVA: Int(power),
                                 pricePerKWhTTC: price,
                                 annualFixedTTC: partFixeTTC?.value ?? 0,
                                 startDate: dateDebut,
                                 endDate: dateFin)
    }
}

/// Nombre reçu soit en JSON (0.2001), soit en texte au format français ("0,2001")
/// comme dans le CSV de la CRE : on accepte les deux.
struct FlexibleDouble: Decodable, Hashable {
    let value: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
            return
        }
        let text = try container.decode(String.self)
        guard let number = PaybackMath.parseDecimal(text) else {
            throw DecodingError.dataCorruptedError(in: container,
                                                   debugDescription: "Nombre illisible : \(text)")
        }
        value = number
    }
}
