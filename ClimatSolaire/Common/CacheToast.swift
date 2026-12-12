//
//  CacheToast.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI

/// Petit message « Données en cache » affiché 1,5 s en haut de l'écran
/// (exigence du sujet pour NASA POWER).
/// Le view model incrémente un compteur à chaque lecture dans le cache ;
/// chaque changement de ce compteur affiche le message.
struct CacheToast: ViewModifier {
    let trigger: Int
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if isVisible {
                    Label("Données en cache", systemImage: "internaldrive")
                        .font(.footnote.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: .capsule)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            // .task(id:) annule la tâche précédente si le compteur change à nouveau.
            .task(id: trigger) {
                guard trigger > 0 else { return }          // pas de message au premier affichage
                withAnimation { isVisible = true }
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }    // un nouveau message a pris le relais
                withAnimation { isVisible = false }
            }
    }
}

extension View {
    func cacheToast(trigger: Int) -> some View {
        modifier(CacheToast(trigger: trigger))
    }
}
