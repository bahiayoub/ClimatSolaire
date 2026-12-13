//
//  InstallationStore.swift
//  ClimatSolaire
//
//  Created by tplocal on 13/12/2026.
//

import Foundation

/// Comment l'utilisateur décrit son installation (sujet F2 : m² et/ou kWc).
enum SizingMode: String, CaseIterable, Identifiable {
    case peakPower = "Puissance (kWc)"
    case area = "Surface (m²)"
    var id: Self { self }
}

/// Installation solaire de l'utilisateur, PARTAGÉE entre F2 (production)
/// et F3 (rentabilité), et mémorisée entre deux lancements (UserDefaults).
@MainActor @Observable
final class InstallationStore {
    var mode: SizingMode { didSet { save() } }
    var peakPowerKWc: Double { didSet { save() } }
    var areaM2: Double { didSet { save() } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        mode = SizingMode(rawValue: defaults.string(forKey: Keys.mode) ?? "") ?? .peakPower
        peakPowerKWc = defaults.object(forKey: Keys.peakPower) as? Double ?? Constants.Solar.defaultPeakPower
        areaM2 = defaults.object(forKey: Keys.area) as? Double ?? Constants.Solar.defaultArea
    }

    /// Puissance crête utilisée dans les calculs, quel que soit le mode de saisie.
    var effectivePeakPower: Double {
        switch mode {
        case .peakPower: peakPowerKWc
        case .area: SolarMath.peakPower(areaM2: areaM2, moduleEfficiency: Constants.Solar.moduleEfficiency)
        }
    }

    /// Surface de panneaux correspondant à cette puissance (pour information).
    var equivalentArea: Double {
        effectivePeakPower / Constants.Solar.moduleEfficiency
    }

    private func save() {
        defaults.set(mode.rawValue, forKey: Keys.mode)
        defaults.set(peakPowerKWc, forKey: Keys.peakPower)
        defaults.set(areaM2, forKey: Keys.area)
    }

    private enum Keys {
        static let mode = "installation.mode"
        static let peakPower = "installation.peakPowerKWc"
        static let area = "installation.areaM2"
    }
}
