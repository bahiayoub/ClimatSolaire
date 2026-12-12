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
/// Écran commun aux 4 fonctionnalités : titre, pastille du lieu choisi,
/// bouton Favoris, fond coloré et feuilles (choix du lieu, favoris).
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
                // Pastille du lieu, toujours visible sous le titre.
                .safeAreaInset(edge: .top) { placeChip }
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
                }
                .sheet(isPresented: $showsPlacePicker) {
                    NavigationStack { PlaceSearchView() }
                }
                .sheet(isPresented: $showsFavorites) {
                    NavigationStack {
                        ContentUnavailableView("Favoris", systemImage: "star",
                                               description: Text("À venir."))
                    }
                }
        }
    }

    /// « 📍 Orléans ⌄ » : affiche le lieu choisi et ouvre le choix du lieu.
    private var placeChip: some View {
        Button {
            showsPlacePicker = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse")
                Text(locationStore.selectedPlace?.name ?? "Choisir un lieu")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(color.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.bottom, 4)
    }
}/// Contenu provisoire, remplacé par chaque fonctionnalité.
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
