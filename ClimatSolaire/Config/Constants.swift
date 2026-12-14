import Foundation

/// Constantes de l'application, regroupées dans un fichier dédié (exigence du sujet).
enum Constants {
    enum App {
        static let name = "ClimatSolaire"
        static let repositoryURL = "https://github.com/bahiayoub/ClimatSolaire"
        static let userAgent = "\(name)/1.0 (\(repositoryURL))"
    }

    enum Network {
        static let timeout: TimeInterval = 30
    }

    enum Climate {
        static let firstYear = 1981
    }

    /// Hypothèses du modèle de production solaire (F2), justifiées dans le README.
    enum Solar {
        /// Ratio de performance : ~20 % de pertes (température, onduleur, câbles, salissures).
        static let performanceRatio = 0.80
        /// Rendement d'un module photovoltaïque récent (monocristallin) : ~20 %
        /// → 1 m² de panneau ≈ 0,20 kWc.
        static let moduleEfficiency = 0.20
        /// Installation résidentielle typique (exemple du sujet : 3 kWc).
        static let defaultPeakPower = 3.0
        static let defaultArea = 15.0
    }

    /// Hypothèses de rentabilité (F3), sourcées et datées (détail dans le README).
    enum Payback {
        /// Prix d'une installation clé en main (TTC, pose comprise), en €/kWc, d'après des
        /// baromètres de devis 2025-2026. Le prix par kWc baisse avec la puissance :
        /// on interpole entre ces points (le sujet donne ~2 500 €/kWc pour 3 kWc).
        static let priceReferencePoints: [(kWc: Double, eurosPerKWc: Double)] = [
            (1, 3_200), (3, 2_500), (6, 2_000), (9, 1_800),
        ]
        static let priceReferenceSource = "baromètres de devis 2025-2026"

        /// Tarif de rachat du surplus : 1,1 c€/kWh HT (arrêté du 1er juin 2026,
        /// demandes de raccordement depuis le 5 juin 2026), contrat de 20 ans indexé +2 %/an.
        static let feedInTariff = 0.011
        static let feedInTariffDate = "5 juin 2026"
        static let feedInIndexation = 0.02
        static let feedInContractYears = 20

        /// Puissance souscrite utilisée pour lire le tarif CRE « Base » (la plus courante).
        static let subscribedPowerKVA = 6

        /// Valeurs de départ des réglages modifiables par l'utilisateur.
        static let defaultSelfConsumption = 0.50   // 50 % de la production consommée sur place
        static let defaultPriceGrowth = 0.03       // +3 %/an pour le prix de l'électricité

        /// Perte de production des panneaux par an (garanties constructeurs ≈ 0,5 %/an).
        static let panelDegradation = 0.005
        /// Durée de l'étude : durée de vie usuelle des panneaux.
        static let horizonYears = 25
    }
}
