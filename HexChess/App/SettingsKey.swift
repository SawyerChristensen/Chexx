//
//  SettingsKey.swift
//  HexChess
//
//  Introduced by Phase 4 of REFACTOR_PLAN.md.
//
//  The audit's fifth finding: the user-defaults keys were raw string literals spread across eight
//  files, written once at each `@AppStorage` site and again at each `UserDefaults.standard` call.
//  A typo in one of them is silent — the setting reads back as its default and the one that was
//  written is never read by anything.
//
//  These are the key *names*, in one place. SwiftUI views still declare `@AppStorage`, because
//  that is what makes a settings change redraw them; they just no longer spell the key out.
//

import Foundation

/// Every `UserDefaults` key the app owns.
enum SettingsKey: String, CaseIterable, Sendable {

    // MARK: - Player preferences, surfaced in Settings

    case soundEffectsEnabled
    case backgroundMusicEnabled
    case highlightEnabled
    case lowMotionEnabled
    case playerTurnNotifEnabled
    /// 2.0's: a notification each morning that the day's puzzle is ready (`PuzzleReminders`).
    case dailyPuzzleReminderEnabled

    // MARK: - Remembered game choices

    /// The side the player takes against the CPU: "white" or "black", as 1.x wrote it.
    case singlePlayerHumanColor
    /// How hard the CPU plays. A `CPULevel` id from `HexChessEngine`.
    case cpuLevel
    /// Which game a new single-player or Pass & Play game is. A `Variant` id from `HexChessCore`.
    case variant
    /// Set the first time an online game is entered; gates the online onboarding.
    case hasEnteredOnlineGame
    /// The online game to offer "resume" for, cleared when that game ends.
    case mostRecentGameId
    /// 2.0's: the days in a row the daily puzzle was solved, and how today's went (`PuzzleStreak`).
    case puzzleStreak

    // MARK: - Cached account data

    /// Mirrors of the signed-in user's Firestore document, so the profile can be shown before the
    /// server answers. Written by `Account`.
    case isLoggedIn
    case email
    case displayName
    case profileImageURL
    case country
    case eloScore
    case gameCenterPhotoBase64
    case deviceToken
    case fcmToken
    /// 2.0's: the Game Center player (`teamPlayerID`) whose account this device is signed in to,
    /// so that a launch with the same player asks the server nothing.
    case gameCenterPlayerID
    /// 2.0's: the base64 JPEG last put in the player's document as `avatar`.
    case avatar

    /// Spelled out for `@AppStorage`, which takes a `String`.
    var name: String { rawValue }
}

extension UserDefaults {
    func bool(for key: SettingsKey) -> Bool { bool(forKey: key.rawValue) }
    func integer(for key: SettingsKey) -> Int { integer(forKey: key.rawValue) }
    func string(for key: SettingsKey) -> String? { string(forKey: key.rawValue) }
    func set(_ value: Any?, for key: SettingsKey) { set(value, forKey: key.rawValue) }
    func removeObject(for key: SettingsKey) { removeObject(forKey: key.rawValue) }
}
