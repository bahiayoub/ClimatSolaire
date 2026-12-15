//
//  HeroCard.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import SwiftUI

/// En-tête « héros » commun aux 4 fonctionnalités : un visuel propre à chaque écran
/// (bandes climatiques, soleil, anneau de rentabilité, carte des feux), puis le chiffre clé
/// en grand et la réponse en une phrase. Une seule mise en forme → une app cohérente.
struct HeroCard<Visual: View>: View {
    let value: String
    let caption: String
    let sentence: String
    let color: Color
    @ViewBuilder let visual: Visual

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            visual

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(value)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(color.gradient)
                    .contentTransition(.numericText())     // le chiffre « roule » quand il change
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(caption)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            Text(sentence)
                .font(.subheadline)
                .foregroundStyle(.primary.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: color.opacity(0.18), radius: 16, y: 8)
        .animation(.smooth, value: value)
        .accessibilityElement(children: .combine)
    }
}

/// F1 : « bandes du réchauffement » (warming stripes du climatologue Ed Hawkins) :
/// une bande verticale par année, du bleu (année la plus froide) au rouge (la plus chaude).
struct ClimateStripes: View {
    let summary: WarmingSummary
    var height: CGFloat = 90
    var showsYears = true

    var body: some View {
        HStack(spacing: 0) {
            ForEach(summary.years) { year in
                Rectangle()
                    .fill(WarmingView.color(for: summary.relativeWarmth(of: year)))
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .bottom) {
            if showsYears {
            HStack {
                Text(String(summary.firstYear))
                Spacer()
                Text(String(summary.lastYear))
            }
            .font(.caption.bold())
            .foregroundStyle(.white)
            .shadow(radius: 2)
            .padding(8)
            }
        }
        .accessibilityLabel("Bandes climatiques de \(summary.firstYear) à \(summary.lastYear), du bleu (froid) au rouge (chaud)")
    }
}

/// F3 : anneau qui se remplit jusqu'au temps de retour, sur la durée étudiée (25 ans).
struct PaybackRing: View {
    let paybackYears: Double?
    let horizon: Int

    private var progress: Double {
        guard let paybackYears else { return 1 }
        return min(paybackYears / Double(horizon), 1)
    }

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(.green.opacity(0.15), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(paybackYears == nil ? AnyShapeStyle(.red.gradient) : AnyShapeStyle(.green.gradient),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))      // départ en haut, comme une horloge
                VStack(spacing: 0) {
                    Text(paybackYears.map { $0.fr(1) } ?? "> \(horizon)")
                        .font(.system(.title, design: .rounded).bold())
                        .contentTransition(.numericText())
                    Text("ans")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 120, height: 120)
            .animation(.smooth, value: progress)

            VStack(alignment: .leading, spacing: 4) {
                Text("Temps de retour")
                    .font(.headline)
                Text("L'anneau complet représente \(horizon) ans, la durée étudiée.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 20) {
            HeroCard(value: "19,4 ans", caption: "temps de retour",
                     sentence: "L'installation serait amortie en 19,4 ans environ.", color: .green) {
                PaybackRing(paybackYears: 19.4, horizon: 25)
            }
            HeroCard(value: "3 020 kWh", caption: "par an",
                     sentence: "À Orléans, une installation de 3,0 kWc produirait environ 3 020 kWh par an.",
                     color: .orange) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 48))
                    .symbolRenderingMode(.multicolor)
            }
        }
        .padding()
    }
}
