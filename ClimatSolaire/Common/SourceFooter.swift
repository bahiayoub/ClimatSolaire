//
//  SourceFooter.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import SwiftUI

/// Ligne « Source : … » placée en bas de chaque écran (le sujet demande
/// de citer les sources des données dans l'application).
struct SourceFooter: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(.bar)
    }
}

#Preview {
    SourceFooter(text: "Source : NASA POWER (power.larc.nasa.gov)")
}
