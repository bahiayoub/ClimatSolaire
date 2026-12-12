//
//  PlaceSearchModel.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

/// View model de la recherche de lieux (MVVM) :
/// garde le texte tapé et l'état de chargement, et appelle le service.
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
