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
    case hexecutioner           = "hexecutioner"
    case hexpedition            = "hexpedition"
    case hextremeMeasures       = "hextreme_measures"
    case tacticalHexcellence    = "tactical_hexcellence"
    case hexclusionZone         = "hexclusion_zone"
    case unHexcitingFinish      = "un_hexciting_finish"
    case hexceptionalMorale     = "hexceptional_morale"
    case greatHexcape           = "great_hexcape"
    case hexplorer              = "hexplorer"
    case hexpectTheUnexpected   = "hexpect_the_unexpected"
    case hexhausted             = "hexhausted"
    case hexathon               = "hexathon"
    case hexperimenter          = "hexperimenter"
    case seasonedHexpert        = "seasoned_hexpert"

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
        case .hexclusionZone:         return "HexclusionZone"
        case .unHexcitingFinish:      return "UnHexcitingFinish"
        case .hexceptionalMorale:     return "HexceptionalMorale"
        case .greatHexcape:           return "TheGreatHexcape"
        case .hexplorer:              return "Hexplorer"
        case .hexpectTheUnexpected:   return "HexpectTheUnexpected"
        case .hexhausted:             return "Hexhausted"
        case .hexathon:               return "Hexathon"
        case .hexperimenter:          return "Hexperimenter"
        case .seasonedHexpert:        return "SeasonedHexpert"
        }
    }
}
