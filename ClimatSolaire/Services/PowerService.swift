import Foundation

/// Résultat accompagné de sa provenance (pour afficher « Données en cache »).
struct CachedResult<Value> {
    let value: Value
    let fromCache: Bool
}

/// Contrat d'accès aux données climatiques (injectable → faux service en test).
protocol ClimateService {
    /// F1 : température moyenne de chaque année, de 1981 à la dernière année complète.
    func annualTemperatures(latitude: Double, longitude: Double) async throws -> CachedResult<[YearTemperature]>
}

/// Réponse NASA POWER : properties.parameter.<NOM>.<clé> = valeur.
/// Les clés ne sont pas fixes ("198101", "JAN"…) → dictionnaire [String: Double] (sujet F1).
struct PowerResponse: Decodable {
    struct Properties: Decodable {
        let parameter: [String: [String: Double]]
    }
    let properties: Properties
}

/// Service NASA POWER (gratuit, sans clé). Documentation :
/// https://power.larc.nasa.gov/docs/services/api/
/// Temporalité « monthly » (et non « daily ») : elle fournit directement
/// la moyenne annuelle (mois 13), bien moins volumineuse.
struct PowerService: ClimateService {
    static let baseURL = URL(string: "https://power.larc.nasa.gov/api/temporal")!

    var client = APIClient(baseURL: Self.baseURL)
    var cache = PowerCache.shared
    var currentYear = Calendar.current.component(.year, from: .now)

    func annualTemperatures(latitude: Double, longitude: Double) async throws -> CachedResult<[YearTemperature]> {
        let lastCompleteYear = currentYear - 1
        let query = [
            URLQueryItem(name: "parameters", value: "T2M"),          // température à 2 m (°C)
            URLQueryItem(name: "community", value: "RE"),
            URLQueryItem(name: "latitude", value: Self.coordinate(latitude)),
            URLQueryItem(name: "longitude", value: Self.coordinate(longitude)),
            URLQueryItem(name: "start", value: String(Constants.Climate.firstYear)),
            URLQueryItem(name: "end", value: String(lastCompleteYear)),
            URLQueryItem(name: "format", value: "JSON"),
        ]
        let (response, fromCache) = try await fetch("monthly/point", query: query)
        guard let t2m = response.properties.parameter["T2M"] else {
            throw NetworkError.decoding(DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "Paramètre T2M absent")))
        }
        return CachedResult(value: ClimateMath.annualMeans(from: t2m), fromCache: fromCache)
    }

    // MARK: - Interne

    /// Requête via le cache, puis décodage.
    private func fetch(_ path: String, query: [URLQueryItem]) async throws -> (PowerResponse, Bool) {
        let key = path + "?" + query.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&")
        let client = self.client
        let (data, fromCache) = try await cache.data(for: key) {
            try await client.getData(path, query: query)
        }
        do {
            return (try JSONDecoder().decode(PowerResponse.self, from: data), fromCache)
        } catch {
            throw NetworkError.decoding(error)
        }
    }

    /// 2 décimales (~1 km) : la grille POWER fait ~50 km, inutile d'être plus précis,
    /// et deux points très proches partagent ainsi la même entrée du cache.
    private static func coordinate(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}   // ← fin de struct PowerService : le bloc F2 vient APRÈS cette accolade

// MARK: - F2 : ensoleillement

/// Contrat pour F2 (injectable → faux service en test).
protocol SolarResourceService {
    /// Ensoleillement moyen de chaque mois (climatologie NASA POWER).
    func monthlyIrradiance(latitude: Double, longitude: Double) async throws -> CachedResult<[MonthlyIrradiance]>
}

extension PowerService: SolarResourceService {
    /// ALLSKY_SFC_SW_DWN : rayonnement solaire reçu au sol, CIEL RÉEL (nuages compris),
    /// sur une surface HORIZONTALE, en kWh/m²/jour. Temporalité « climatology » :
    /// une moyenne pluriannuelle par mois (clés JAN…DEC, plus ANN).
    func monthlyIrradiance(latitude: Double, longitude: Double) async throws -> CachedResult<[MonthlyIrradiance]> {
        let query = [
            URLQueryItem(name: "parameters", value: "ALLSKY_SFC_SW_DWN"),
            URLQueryItem(name: "community", value: "RE"),
            URLQueryItem(name: "latitude", value: Self.coordinate(latitude)),
            URLQueryItem(name: "longitude", value: Self.coordinate(longitude)),
            URLQueryItem(name: "format", value: "JSON"),
        ]
        let (response, fromCache) = try await fetch("climatology/point", query: query)
        guard let values = response.properties.parameter["ALLSKY_SFC_SW_DWN"],
              let months = SolarMath.monthlyIrradiance(from: values) else {
            throw NetworkError.decoding(DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "ALLSKY_SFC_SW_DWN absent ou incomplet")))
        }
        return CachedResult(value: months, fromCache: fromCache)
    }
}

