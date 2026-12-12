//
//  PlaceSearchView.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI

// MARK: - Modèle de vue

/// Gère la recherche de lieux : texte tapé + état de chargement.
/// @Observable + @MainActor : règle du cours pour les view models.
@MainActor @Observable
final class PlaceSearchModel {
    var query = ""
    private(set) var state: LoadState<[PlaceSuggestion]> = .idle

    private let service: any GeocodingService

    init(service: any GeocodingService) {
        self.service = service
    }

    func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { state = .idle; return }

        state = .loading
        do {
            state = .loaded(try await service.search(text))
        } catch is CancellationError {
            state = .idle                      // nouvelle recherche lancée : pas d'erreur
        } catch let error as NetworkError where error.isCancellation {
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

// MARK: - Vue

/// Recherche d'un lieu par son nom (Nominatim).
/// La requête part à la VALIDATION (touche Entrée), pas à chaque lettre :
/// c'est une règle d'usage de Nominatim.
struct PlaceSearchView: View {
    @Environment(LocationStore.self) private var locationStore
    @Environment(\.dismiss) private var dismiss

    @State private var model: PlaceSearchModel
    /// Incrémenté à chaque validation : relance `.task(id:)`,
    /// qui annule automatiquement la recherche précédente (cours, .task(id:)).
    @State private var searchCount = 0

    init(service: any GeocodingService = NominatimService()) {
        _model = State(initialValue: PlaceSearchModel(service: service))
    }

    var body: some View {
        @Bindable var model = model

        content
            .navigationTitle("Choisir un lieu")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $model.query,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Ville, commune, adresse…")
            .onSubmit(of: .search) { searchCount += 1 }
            .task(id: searchCount) {
                guard searchCount > 0 else { return }
                await model.search()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle:
            ContentUnavailableView("Rechercher un lieu",
                                   systemImage: "magnifyingglass",
                                   description: Text("Tapez une ville puis validez avec Entrée."))
        case .loading:
            ProgressView("Recherche…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Recherche impossible", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Réessayer") { searchCount += 1 }
                    .buttonStyle(.borderedProminent)
            }
        case .loaded(let suggestions) where suggestions.isEmpty:
            ContentUnavailableView.search(text: model.query)
        case .loaded(let suggestions):
            List(suggestions) { suggestion in
                Button {
                    locationStore.select(suggestion.place)
                    dismiss()
                } label: {
                    SuggestionRow(suggestion: suggestion)
                }
            }
        }
    }
}

/// Une ligne de résultat : nom en gras, adresse complète en dessous.
private struct SuggestionRow: View {
    let suggestion: PlaceSuggestion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.title2)
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.place.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(suggestion.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Aperçu (faux service, sans réseau)

#if DEBUG
private struct PreviewGeocodingService: GeocodingService {
    func search(_ query: String) async throws -> [PlaceSuggestion] {
        [PlaceSuggestion(place: .orleans,
                         detail: "Orléans, Loiret, Centre-Val de Loire, France")]
    }
    func reverse(latitude: Double, longitude: Double) async throws -> Place { .orleans }
}

#Preview {
    NavigationStack {
        PlaceSearchView(service: PreviewGeocodingService())
    }
    .environment(LocationStore())
}
#endif
