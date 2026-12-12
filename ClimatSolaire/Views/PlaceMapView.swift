import SwiftUI
import MapKit

/// Choix d'un lieu sur la carte par appui long.
/// Vue « passive » (MVVM) : elle affiche l'état du `PlacePickerModel`
/// et lui transmet le point touché ; elle ne fait aucun appel réseau.
struct PlaceMapView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(\.dismiss) private var dismiss

    let model: PlacePickerModel
    @State private var position: MapCameraPosition

    /// `start` : lieu déjà choisi (la carte s'ouvre dessus), sinon la France.
    init(model: PlacePickerModel, start: Place?) {
        self.model = model
        let region = if let start {
            MKCoordinateRegion(center: start.coordinate,
                               span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5))
        } else {
            MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 46.6, longitude: 2.4),
                               span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 9))
        }
        _position = State(initialValue: .region(region))
    }

    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                if let pin = model.pin {
                    Marker(model.pinnedPlace?.name ?? "Point choisi", coordinate: pin)
                        .tint(.red)
                }
            }
            // Appui long (0,5 s) puis position du doigt → coordonnées GPS.
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.5)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onEnded { value in
                        guard case .second(true, let drag?) = value,
                              let coordinate = proxy.convert(drag.location, from: .local)
                        else { return }
                        model.dropPin(at: coordinate)
                    }
            )
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .navigationTitle("Choisir un lieu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Fermer") { dismiss() }
            }
        }
    }

    /// Consigne, chargement du nom, ou bouton de validation.
    private var bottomBar: some View {
        Group {
            if model.pin == nil {
                Label("Appui long sur la carte pour choisir un point",
                      systemImage: "hand.tap")
                    .foregroundStyle(.secondary)
            } else if let place = model.pinnedPlace {
                HStack {
                    Label(place.name, systemImage: "mappin.circle.fill")
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                    Button("Choisir") {
                        locationStore.select(place)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                ProgressView("Recherche du nom du lieu…")
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }
}
