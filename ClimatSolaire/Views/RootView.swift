import SwiftUI

/// Les quatre onglets. `String` permet de mémoriser l'onglet avec @SceneStorage.
enum AppTab: String, Hashable {
    case overview, warming, solar, payback, fires

    /// Couleur d'accent de chaque fonctionnalité.
    var color: Color {
        switch self {
        case .overview: .indigo  // accueil
        case .warming: .pink     // chaleur
        case .solar:   .orange   // soleil
        case .payback: .green    // argent
        case .fires:   .red      // feu
        }
    }
}

/// Racine de l'application : TabView à la racine, une NavigationStack par onglet
/// (règle du cours, chap. 6.1). Syntaxe `Tab(...)` d'iOS 18.
/// `.sidebarAdaptable` : barre d'onglets en bas sur iPhone, barre latérale possible sur iPad.
struct RootView: View {
    @SceneStorage("selectedTab") private var selectedTab: AppTab = .overview
    @Environment(LocationStore.self) private var locationStore
    @State private var locationManager = LocationManager()

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Mon lieu", systemImage: "square.grid.2x2", value: AppTab.overview) {
                FeatureScreen(title: "Mon lieu", color: AppTab.overview.color) {
                    OverviewView { selectedTab = $0 }     // une tuile touchée ouvre son onglet
                }
            }
            Tab("Réchauffement", systemImage: "thermometer.sun", value: AppTab.warming) {
                FeatureScreen(title: "Réchauffement", color: AppTab.warming.color) {
                    WarmingView()
                }
            }
            Tab("Production", systemImage: "sun.max", value: AppTab.solar) {
                FeatureScreen(title: "Production", color: AppTab.solar.color) {
                    SolarView()
                }
            }
            Tab("Rentabilité", systemImage: "eurosign.circle", value: AppTab.payback) {
                FeatureScreen(title: "Rentabilité", color: AppTab.payback.color) {
                    PaybackView()
                }
            }
            Tab("Feux", systemImage: "flame", value: AppTab.fires) {
                FeatureScreen(title: "Feux", color: AppTab.fires.color) {
                    FireView()
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(selectedTab.color)
        // Lieu par défaut = position de l'appareil (si autorisé), au lancement (sujet 3.1).
        .task {
            await locationStore.useDeviceLocationIfNoPlace(locationManager: locationManager,
                                                           geocoder: NominatimService())
        }
    }
}

/// Écran commun aux 4 fonctionnalités : titre, pastille du lieu choisi + étoile favori,
/// bouton Favoris (☰), fond coloré et feuilles (choix du lieu, favoris).
struct FeatureScreen<Content: View>: View {
    let title: String
    let color: Color
    @ViewBuilder let content: Content

    @Environment(LocationStore.self) private var locationStore
    @Environment(FavoritesStore.self) private var favorites
    @State private var showsPlacePicker = false
    @State private var showsFavorites = false
    @State private var showsSources = false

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
                    // Bouton « hamburger » → écran de gestion des favoris (sujet 3.1).
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Favoris", systemImage: "line.3.horizontal") {
                            showsFavorites = true
                        }
                    }
                    // Sources des données et hypothèses de calcul (exigé par le sujet).
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Sources", systemImage: "info.circle") {
                            showsSources = true
                        }
                    }
                }
                .sheet(isPresented: $showsPlacePicker) {
                    NavigationStack { PlacePickerView() }
                }
                .sheet(isPresented: $showsFavorites) {
                    NavigationStack { FavoritesView() }
                }
                .sheet(isPresented: $showsSources) {
                    NavigationStack { SourcesView() }
                }
        }
    }

    /// « 📍 Orléans ⌄  ☆ » : lieu choisi (ouvre le choix du lieu) + étoile favori.
    private var placeChip: some View {
        HStack(spacing: 8) {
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

            if let place = locationStore.selectedPlace {
                let isFavorite = favorites.contains(place)
                Button {
                    favorites.toggle(place)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(.yellow)
                        .padding(8)
                        .background(Color.yellow.opacity(0.15), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.bar)          // fond opaque : le contenu défile DESSOUS sans se mélanger
    }
}


// MARK: - Aperçus

#Preview("Sans lieu") {
    RootView()
        .environment(LocationStore())
        .environment(FavoritesStore())
        .environment(InstallationStore())
}

#Preview("Avec un lieu") {
    let store = LocationStore()
    store.select(.orleans)
    return RootView()
        .environment(store)
        .environment(FavoritesStore())
        .environment(InstallationStore())
}
