//
//  RateLimiter.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

/// Garantit un délai minimum entre deux requêtes vers un même service.
/// Nominatim impose au plus 1 requête par seconde (politique d'usage d'OpenStreetMap).
/// `actor` : un seul appel à la fois peut modifier `nextAllowed`, même si
/// plusieurs tâches demandent l'accès en même temps (cours, annexe B : acteurs).
actor RateLimiter {
    /// Instance partagée : toute l'app passe par le même limiteur pour Nominatim.
    static let nominatim = RateLimiter(interval: .seconds(1))

    private let interval: Duration
    private var nextAllowed = ContinuousClock.now

    init(interval: Duration) {
        self.interval = interval
    }

    /// Attend si nécessaire avant d'autoriser une requête.
    /// On « réserve » le créneau AVANT de dormir : deux appels simultanés
    /// obtiennent donc des créneaux différents (t, puis t + 1 s).
    func wait() async throws {
        let now = ContinuousClock.now
        let start = max(now, nextAllowed)
        nextAllowed = start + interval
        if start > now {
            try await Task.sleep(until: start, clock: .continuous)
        }
    }
}
