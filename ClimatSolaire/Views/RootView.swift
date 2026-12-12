//
//  RootView.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI

/// Les quatre onglets. `String` permet de mémoriser l'onglet avec @SceneStorage.
enum AppTab: String, Hashable {
    case warming, solar, payback, fires

    /// Couleur d'accent de chaque fonctionnalité.
    var color: Color {
        switch self {
        case .warming: .pink      // chaleur
        case .solar:   .orange    // soleil
        case .payback: .green     // argent
        case .fires:   .red       // feu
        }
    }
}

/// Racine de l'application : TabView à la racine, une NavigationStack par onglet
/// (règle du cours, chap. 6.1). Syntaxe `Tab(...)` d'iOS 18.
/// `.sidebarAdaptable` : barre d'onglets en bas sur iPhone, barre latérale possible sur iPad.
struct RootView: View {
    @SceneStorage("selectedTab") private var selectedTab: AppTab = .warming

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Réchauffement", systemImage: "thermometer.sun", value: .warming) {
                FeatureScreen(title: "Réchauffement", color: AppTab.warming.color) {
                    PlaceholderFeature(name: "Fonctionnalité 1")
                }
            }
            Tab("Production", systemImage: "sun.max", value: .solar) {
                FeatureScreen(title: "Production solaire", color: AppTab.solar.color) {
                    PlaceholderFeature(name: "Fonctionnalité 2")
                }
            }
            Tab("Rentabilité", systemImage: "eurosign.circle", value: .payback) {
                FeatureScreen(title: "Rentabilité", color: AppTab.payback.color) {
                    PlaceholderFeature(name: "Fonctionnalité 3")
                }
            }
            Tab("Feux", systemImage: "flame", value: .fires) {
                FeatureScreen(title: "Feux de forêt", color: AppTab.fires.color) {
                    PlaceholderFeature(name: "Fonctionnalité 4")
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(selectedTab.color)
    }
}

/// Cadre commun aux quatre écrans : pile de navigation, titre, couleur,
/// bouton « Favoris » (menu ☰) et bouton du lieu dans la barre d'outils.
struct FeatureScreen<Content: View>: View {
    let title: String
    let color: Color
    @ViewBuilder let content: Content

    @Environment(LocationStore.self) private var locationStore
    @State private var showsPlacePicker = false
    @State private var showsFavorites = false

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    LinearGradient(colors: [color.opacity(0.18), .clear],
                                   startPoint: .top, endPoint: .center)
                        .ignoresSafeArea()
                )
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Favoris", systemImage: "line.3.horizontal") {
                            showsFavorites = true
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showsPlacePicker = true
                        } label: {
                            Label(locationStore.selectedPlace?.name ?? "Choisir un lieu",
                                  systemImage: "mappin.and.ellipse")
                                .labelStyle(.titleAndIcon)
                                .lineLimit(1)
                                .frame(maxWidth: 200)
                        }
                    }
                }
                // Remplacées par les vraies vues à l'étape « choix du lieu » et « favoris ».
                .sheet(isPresented: $showsPlacePicker) {
                    Text("Choix du lieu : étape suivante")
                }
                .sheet(isPresented: $showsFavorites) {
                    Text("Favoris : étape suivante")
                }
        }
    }
}

/// Contenu provisoire, remplacé par chaque fonctionnalité.
struct PlaceholderFeature: View {
    let name: String
    @Environment(LocationStore.self) private var locationStore

    var body: some View {
        StateView(hasPlace: locationStore.selectedPlace != nil,
                  state: LoadState.loaded(name),
                  retry: {}) { text in
            ContentUnavailableView(text, systemImage: "hammer",
                                   description: Text("À venir."))
        }
    }
}

#Preview("Sans lieu") {
    RootView()
        .environment(LocationStore())
}

#Preview("Avec un lieu") {
    let store = LocationStore()
    store.select(.orleans)
    return RootView()
        .environment(store)
}
