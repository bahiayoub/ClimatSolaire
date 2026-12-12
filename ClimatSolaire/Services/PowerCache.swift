//
//  PowerCache.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation
import CryptoKit

/// Cache des réponses NASA POWER (sujet 2.1 + Repères techniques) :
/// 1. en MÉMOIRE (dictionnaire, le plus rapide) ;
/// 2. en FICHIERS dans le répertoire `Caches` (survit au redémarrage de l'app).
/// `actor` : accès concurrents sans conflit (cours, B.5.1).
/// `inFlight` : si la même requête est déjà en cours, on attend son résultat
/// au lieu d'en lancer une deuxième.
actor PowerCache {
    static let shared = PowerCache()

    private var memory: [String: Data] = [:]
    private var inFlight: [String: Task<Data, Error>] = [:]
    private let directory: URL?

    /// `directory: nil` → cache en mémoire seulement (utile pour les tests).
    init(directory: URL? = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: "PowerCache", directoryHint: .isDirectory)) {
        self.directory = directory
        if let directory {
            try? FileManager.default.createDirectory(at: directory,
                                                     withIntermediateDirectories: true)
        }
    }

    /// Renvoie les données et indique si elles viennent du cache.
    func data(for key: String,
              fetch: @escaping @Sendable () async throws -> Data) async throws -> (data: Data, fromCache: Bool) {
        if let data = memory[key] {
            return (data, true)
        }
        if let data = readFile(for: key) {
            memory[key] = data
            return (data, true)
        }
        if let running = inFlight[key] {
            return (try await running.value, true)
        }

        let task = Task { try await fetch() }
        inFlight[key] = task
        defer { inFlight[key] = nil }

        let data = try await task.value     // on ne garde que les succès
        memory[key] = data
        writeFile(data, for: key)
        return (data, false)
    }

    // MARK: - Fichiers

    /// Nom de fichier sûr et court : empreinte SHA-256 de la clé (l'URL de la requête).
    private func fileURL(for key: String) -> URL? {
        let hash = SHA256.hash(data: Data(key.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return directory?.appending(path: hash + ".json")
    }

    private func readFile(for key: String) -> Data? {
        guard let url = fileURL(for: key) else { return nil }
        return try? Data(contentsOf: url)
    }

    private func writeFile(_ data: Data, for key: String) {
        guard let url = fileURL(for: key) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
