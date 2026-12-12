import SwiftUI

/// Les deux façons de choisir un lieu : par nom ou sur la carte.
enum PickerMode: String, CaseIterable, Identifiable {
    case search = "Recherche"
    case map = "Carte"
    var id: Self { self }
}

/// Feuille « Choisir un lieu » : Recherche | Carte + « Ma position ».
/// Toute la logique (GPS, nommage) est dans `PlacePickerModel` (MVVM).
struct PlacePickerView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: PickerMode = .search
    @State private var model = PlacePickerModel()

    var body: some View {
        VStack(spacing: 0) {
            Picker("Mode", selection: $mode) {
                ForEach(PickerMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)

            myPositionSection
                .padding(.horizontal)
                .padding(.vertical, 8)

            switch mode {
            case .search: PlaceSearchView(service: model.geocoder)
            case .map:    PlaceMapView(model: model, start: locationStore.selectedPlace)
            }
        }
    }

    /// Bouton GPS + message d'erreur + lien vers les Réglages si refus (cours 11.5).
    private var myPositionSection: some View {
        VStack(spacing: 6) {
            Button {
                Task {
                    if let place = await model.locateMe() {
                        locationStore.select(place)
                        dismiss()
                    }
                }
            } label: {
                Label(model.isLocating ? "Localisation…" : "Utiliser ma position",
                      systemImage: "location.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(model.isLocating)

            if let error = model.locationError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
            if model.isLocationDenied,
               let settings = URL(string: UIApplication.openSettingsURLString) {
                Link("Ouvrir les Réglages", destination: settings)
                    .font(.caption.bold())
            }
        }
    }
}
