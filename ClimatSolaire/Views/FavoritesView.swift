//
//  FavoritesView.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI

/// Écran de gestion des favoris (sujet 3.1) :
/// ajouter le lieu actuel, choisir, supprimer (glisser), réordonner (Modifier).
struct FavoritesView: View {
    @Environment(FavoritesStore.self) private var favorites
    @Environment(LocationStore.self) private var locationStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            // Ajouter le lieu actuellement choisi, s'il n'est pas déjà favori.
            if let current = locationStore.selectedPlace, !favorites.contains(current) {
                Section {
                    Button {
                        favorites.toggle(current)
                    } label: {
                        Label("Ajouter « \(current.name) » aux favoris",
                              systemImage: "star.badge.plus")
                    }
                }
            }

            Section("Mes favoris") {
                if favorites.places.isEmpty {
                    Text("Aucun favori pour l'instant.")
                        .foregroundStyle(.secondary)
                }
                ForEach(favorites.places) { place in
                    Button {
                        locationStore.select(place)
                        dismiss()
                    } label: {
                        FavoriteRow(place: place,
                                    isSelected: place.id == locationStore.selectedPlace?.id)
                    }
                }
                .onDelete { favorites.remove(atOffsets: $0) }
                .onMove { favorites.move(fromOffsets: $0, toOffset: $1) }
            }
        }
        .overlay {
            // Rien à afficher ni à ajouter : message d'invitation.
            if favorites.places.isEmpty && locationStore.selectedPlace == nil {
                ContentUnavailableView(
                    "Aucun favori",
                    systemImage: "star",
                    description: Text("Choisissez d'abord un lieu, puis ajoutez-le ici ou avec l'étoile à côté de son nom.")
                )
            }
        }
        .navigationTitle("Favoris")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Fermer") { dismiss() }
            }
            if !favorites.places.isEmpty {
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
        }
    }
}

/// Une ligne : étoile jaune, nom, coordonnées, coche si c'est le lieu actuel.
private struct FavoriteRow: View {
    let place: Place
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "star.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(String(format: "%.3f°, %.3f°", place.latitude, place.longitude))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 4)
    }
}
