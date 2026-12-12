//
//  ClimatSolaireApp.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//
import SwiftUI

/// Point d'entrée de l'application.
/// Le lieu choisi est stocké dans un seul objet (`LocationStore`), créé ici
/// et partagé avec toutes les vues par l'environnement : c'est la source de vérité unique.
@main
struct ClimatSolaireApp: App {
    @State private var locationStore = LocationStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(locationStore)
        }
    }
}
