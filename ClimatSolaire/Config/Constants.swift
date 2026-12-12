import Foundation

/// Toutes les constantes de l'application, regroupées ici (exigence du sujet).
/// Un `enum` sans cas ne peut pas être instancié : il sert seulement d'espace de noms.
/// Les constantes des calculs (solaire, finance) seront ajoutées avec F2 et F3,
/// avec leur source et leur date en commentaire.
enum Constants {

    enum App {
        static let name = "ClimatSolaire"
        /// À remplacer par l'adresse réelle de votre dépôt Git.
        static let repositoryURL = "https://github.com/bahiayoub/ClimatSolaire"
        /// Identifie l'application auprès de Nominatim (politique d'usage d'OpenStreetMap).
        static let userAgent = "\(name)/1.0 (\(repositoryURL))"
    }

    enum Network {
        /// Délai maximal d'une requête, en secondes.
        static let timeout: TimeInterval = 30
    }

    enum Climate {
        /// Première année disponible dans NASA POWER.
        static let firstYear = 1981
    }
}
