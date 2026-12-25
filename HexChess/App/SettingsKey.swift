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

/// Every `UserDefaults` key the app keeps in its own defaults. The five settings it shares with
/// its iMessage app (the theme, legal moves, coordinates, low motion and sound effects) are
/// `SharedSetting`s, in `HexChessUI`, kept in the App Group's defaults (`UserDefaults.appGroup`).
enum SettingsKey: String, CaseIterable, Sendable {

    // MARK: - Player preferences, surfaced in Settings

    case backgroundMusicEnabled
    case playerTurnNotifEnabled
    /// 2.0's: a notification each morning that the day's puzzle is ready (`PuzzleReminders`).
    case dailyPuzzleReminderEnabled
    /// 2.0's: the last day a reminder was planned for since they were turned on (`PuzzleReminders`).
    case dailyPuzzleReminderLastDay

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

    /// The player's profile as the server last had it, so it can be shown before the server
    /// answers, and without a network. 1.x's names. Written by `Account`.
    case isLoggedIn
    case email
    case displayName
    case profileImageURL
    case country
    case eloScore
    /// The APNs token, which the server sends online games' notifications to.
    case deviceToken
    /// 2.0's: the Game Center player (`teamPlayerID`) this device last signed in with.
    case gameCenterPlayerID
    /// 2.0's: the SHA-256 of the JPEG last put up as the player's photo, so that the same photo is
    /// not put up again at every launch.
    case avatar
    /// 2.0's: a Game Center player's photo, made small for games nearby (`NearbyPhoto`), and whose
    /// it is (`teamPlayerID`).
    case nearbyPhoto
    case nearbyPhotoPlayerID
    /// 2.0's: the picture of the Google account linked, made small for games nearby too, and the
    /// link it was made from (`Account.keepGooglePicture`).
    case nearbyGooglePhoto
    case nearbyGooglePhotoURL
    /// 2.0's: the server short of production that has had this device's 1.x sign-in, which the
    /// device keeps for production (`ServerLegacySession`).
    case legacyClaimedServer

    // MARK: - The device

    /// 2.0's: the country of this device's App Store, by three letters ("CHN"), as StoreKit last
    /// said it (`AppStoreRegion`), which decides the flags hidden here (`HiddenFlags`).
    case storefront

    /// Spelled out for `@AppStorage`, which takes a `String`.
    var name: String { rawValue }
}

extension UserDefaults {
    func bool(for key: SettingsKey) -> Bool { bool(forKey: key.rawValue) }
    func data(for key: SettingsKey) -> Data? { data(forKey: key.rawValue) }
    func integer(for key: SettingsKey) -> Int { integer(forKey: key.rawValue) }
    func string(for key: SettingsKey) -> String? { string(forKey: key.rawValue) }
    func set(_ value: Any?, for key: SettingsKey) { set(value, forKey: key.rawValue) }
    func removeObject(for key: SettingsKey) { removeObject(forKey: key.rawValue) }
}
