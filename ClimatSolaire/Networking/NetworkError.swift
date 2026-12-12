//
//  NetworkError.swift
//  ClimatSolaire
//
//  Created by tplocal on 12/12/2026.
//

import Foundation

enum NetworkError: LocalizedError {
    case invalidURL
    case badStatus(Int)
    case decoding(Error)
    case transport(URLError)

    var errorDescription: String? {
        switch self {
        case .invalidURL:            "Adresse invalide."
        case .badStatus(404):        "Ressource introuvable."
        case .badStatus(429):        "Trop de requêtes : patientez quelques instants."
        case .badStatus(let code):   "Le serveur a répondu avec le code \(code)."
        case .decoding:              "Réponse du serveur inattendue."
        case .transport(let error) where error.code == .notConnectedToInternet:
                                     "Pas de connexion Internet."
        case .transport(let error) where error.code == .timedOut:
                                     "Le serveur met trop de temps à répondre."
        case .transport:             "Le serveur est injoignable."
        }
    }

    var isCancellation: Bool {
        if case .transport(let error) = self { error.code == .cancelled } else { false }
    }
}
