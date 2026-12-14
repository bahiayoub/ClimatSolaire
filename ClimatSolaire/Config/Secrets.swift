//
//  Secrets.swift
//  ClimatSolaire
//
//  Created by Mounir Lukili on 14/12/2026.
//

import Foundation

/// Lit les clés d'API injectées à la compilation (Secrets.xcconfig → Info.plist).
/// Aucune clé n'est écrite dans le code ni dans le dépôt Git.
enum Secrets {
    static var firmsMapKey: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "FIRMSMapKey") as? String else {
            return nil
        }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Vide ou "$(FIRMS_MAP_KEY)" non remplacé → pas de clé configurée
        return key.isEmpty || key.hasPrefix("$(") ? nil : key
    }
}
