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
}
