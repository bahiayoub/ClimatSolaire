//
//  SheetButton.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import SwiftUI

/// Une ligne compacte (icône, titre, résumé, chevron) qui ouvre son contenu dans une feuille.
/// Sert à DÉSENCOMBRER les écrans : réglages et explications de méthode ne prennent plus
/// de place, mais restent à un toucher (feuille à mi-hauteur, agrandissable).
struct SheetButton<Content: View>: View {
    let title: String
    let summary: String
    let icon: String
    let color: Color
    @ViewBuilder let content: Content

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 36, height: 36)
                    .background(color.opacity(0.15), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: color)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                ScrollView {
                    content
                        .padding()
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("OK") { isPresented = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

/// Grille des tuiles de chiffres : 2 colonnes sur iPhone, 4 sur iPad.
/// Colonnes « flexibles » : les tuiles occupent toute la largeur (pas de trou à droite).
struct TileGrid<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ViewBuilder let content: Content

    var body: some View {
        let count = sizeClass == .regular ? 4 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: count),
                  spacing: 10) {
            content
        }
    }
}

extension View {
    /// Fond « verre dépoli » légèrement teinté, commun à toutes les cartes de l'app.
    func glassCard(tint: Color, cornerRadius: CGFloat = 16) -> some View {
        background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: cornerRadius))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1))
    }

    /// Sur iPad, limite la largeur du contenu (texte et cartes moins étirés), centré.
    func readableWidth() -> some View {
        frame(maxWidth: 900).frame(maxWidth: .infinity)
    }
}
