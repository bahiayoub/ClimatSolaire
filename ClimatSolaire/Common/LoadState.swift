//
//  LoadState.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

/// Les états d'un écran qui charge des données (cours, chap. 10.3.4).
/// Une énumération rend les combinaisons impossibles… impossibles :
/// on ne peut pas être à la fois « en chargement » et « en erreur ».
enum LoadState<Value> {
    case idle                  // rien demandé
    case loading               // requête en cours
    case loaded(Value)         // données reçues
    case failed(String)        // message d'erreur à afficher

    /// Les données, si elles sont chargées.
    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }
}
