//
//  AchievementID.swift
//  HexChess
//
//  Introduced by Phase 3 of REFACTOR_PLAN.md.
//
//  Unlocking an achievement meant writing two string literals that had to agree with each other —
//  the local snake_case id and Game Center's UpperCamelCase identifier — at each of twenty-odd
//  call sites:
//
//      AchievementManager.shared.unlockAchievement(withID: "great_hexcape")
//      GameCenterManager.shared.reportAchievement(identifier: "TheGreatHexcape")
//
//  Nothing checked that a pair matched, or that either string named a real achievement. (Note that
//  the two forms are not mechanically related: `great_hexcape` is `TheGreatHexcape`.) One enum
//  holds both, and `AchievementManager.unlock(_:)` does both halves.
//

import Foundation

/// Every achievement in the game.
///
/// The raw value is the local id, which is what `AchievementManager.achievements` and the
/// `ach_<id>_title` / `ach_<id>_description` string-catalog keys use.
enum AchievementID: String, CaseIterable, Sendable {
    case hexceptionalWin        = "hexceptional_win"
    case hexMachina             = "hex_machina"
    case hextraPower            = "hextra_power"
    case hexceededHexpectations = "hexceeded_hexpectations"
    case friendlyHexchange      = "friendly_hexchange"
    case hexcalibur             = "hexcalibur"
    /// Named Hexterminator in English since December 2026. Its ids are kept: Game Center and the
    /// server know it by them.
    case hexecutioner           = "hexecutioner"
    case hexpedition            = "hexpedition"
    case hextremeMeasures       = "hextreme_measures"
    case tacticalHexcellence    = "tactical_hexcellence"
    case unHexcitingFinish      = "un_hexciting_finish"
    case hexceptionalMorale     = "hexceptional_morale"
    case greatHexcape           = "great_hexcape"
    case hexpectTheUnexpected   = "hexpect_the_unexpected"
    case hexhausted             = "hexhausted"
    case hexathon               = "hexathon"
    case hexperimenter          = "hexperimenter"
    case hexcuseMe              = "hexcuse_me"
    case hexcommunicated        = "hexcommunicated"
    case hexodus                = "hexodus"
    case hexistentialCrisis     = "hexistential_crisis"
    case closeHexcounters       = "close_hexcounters"
    case sixthSense             = "sixth_sense"
    case hextraordinary         = "hextraordinary"
    case seasonedHexpert        = "seasoned_hexpert"

    /// Whether Game Center keeps it hidden until it is earned, as App Store Connect has it
    /// (`NEW` in `scripts/create_achievements.py`): the profile then keeps it hidden too.
    var isSecret: Bool {
        switch self {
        case .unHexcitingFinish, .hexpectTheUnexpected, .hexhausted, .hexistentialCrisis, .seasonedHexpert: true
        default: false
        }
    }

    /// Game Center's identifier for the same achievement, as configured in App Store Connect.
    var gameCenterIdentifier: String {
        switch self {
        case .hexceptionalWin:        return "HexceptionalWin"
        case .hexMachina:             return "HexMachina"
        case .hextraPower:            return "HextraPower"
        case .hexceededHexpectations: return "HexceededHexpectations"
        case .friendlyHexchange:      return "FriendlyHexchange"
        case .hexcalibur:             return "Hexcalibur"
        case .hexecutioner:           return "Hexecutioner"
        case .hexpedition:            return "Hexpedition"
        case .hextremeMeasures:       return "HextremeMeasures"
        case .tacticalHexcellence:    return "TacticalHexcellence"
        case .unHexcitingFinish:      return "UnHexcitingFinish"
        case .hexceptionalMorale:     return "HexceptionalMorale"
        case .greatHexcape:           return "TheGreatHexcape"
        case .hexpectTheUnexpected:   return "HexpectTheUnexpected"
        case .hexhausted:             return "Hexhausted"
        case .hexathon:               return "Hexathon"
        case .hexperimenter:          return "Hexperimenter"
        case .hexcuseMe:              return "HexcuseMe"
        case .hexcommunicated:        return "Hexcommunicated"
        case .hexodus:                return "Hexodus"
        case .hexistentialCrisis:     return "HexistentialCrisis"
        case .closeHexcounters:       return "CloseHexcounters"
        case .sixthSense:             return "SixthSense"
        case .hextraordinary:         return "Hextraordinary"
        case .seasonedHexpert:        return "SeasonedHexpert"
        }
    }
}
