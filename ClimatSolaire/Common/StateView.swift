//
//  StateView.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI

/// Affiche, pour n'importe quel écran, l'un des quatre cas exigés par le sujet :
/// invitation (aucun lieu), chargement, erreur avec « Réessayer », ou le contenu.
/// Les quatre fonctionnalités l'utilisent : le comportement est identique partout.
struct StateView<Value, Content: View>: View {
    let hasPlace: Bool
    let state: LoadState<Value>
    let retry: () async -> Void
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        if !hasPlace {
            ContentUnavailableView {
                Label("Aucun lieu choisi", systemImage: "mappin.slash")
            } description: {
                Text("Touchez le bouton du lieu en haut de l'écran : recherche, appui long sur la carte ou votre position.")
            }
        } else {
            switch state {
            case .idle, .loading:
                ProgressView("Chargement…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ContentUnavailableView {
                    Label("Impossible de charger", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Réessayer") { Task { await retry() } }
                        .buttonStyle(.borderedProminent)
                }
            case .loaded(let value):
                content(value)
            }
        }
    }
}

#Preview("Aucun lieu") {
    StateView(hasPlace: false, state: LoadState<String>.idle, retry: {}) { Text($0) }
}

#Preview("Chargement") {
    StateView(hasPlace: true, state: LoadState<String>.loading, retry: {}) { Text($0) }
}

#Preview("Erreur") {
    StateView(hasPlace: true, state: LoadState<String>.failed("Pas de connexion Internet."), retry: {}) { Text($0) }
}

#Preview("Données") {
    StateView(hasPlace: true, state: LoadState.loaded("Contenu chargé"), retry: {}) { Text($0) }
}
