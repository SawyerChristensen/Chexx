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
public enum SettingsKey: String, CaseIterable, Sendable {

    // MARK: - Player preferences, surfaced in Settings

    case soundEffectsEnabled
    case backgroundMusicEnabled
    case highlightEnabled
    case lowMotionEnabled
    case playerTurnNotifEnabled

    // MARK: - Remembered game choices

    /// The side the player takes against the CPU. A `PieceColor` raw value.
    case singlePlayerHumanColor
    /// How hard the CPU plays. A `CPULevel` id from `HexChessEngine`.
    case cpuLevel
    /// Set the first time an online game is entered; gates the online onboarding.
    case hasEnteredOnlineGame
    /// The online game to offer "resume" for, cleared when that game ends.
    case mostRecentGameId

    // MARK: - Cached account data

    /// Mirrors of the signed-in user's Firestore document, so the profile can be shown before the
    /// server answers. Written by `AuthViewModel.saveUserDataToDevice`.
    case isLoggedIn
    case email
    case displayName
    case profileImageURL
    case country
    case eloScore
    case gameCenterPhotoBase64
    case deviceToken
    case fcmToken

    /// Spelled out for `@AppStorage`, which takes a `String`.
    public var name: String { rawValue }
}

public extension UserDefaults {
    public func bool(for key: SettingsKey) -> Bool { bool(forKey: key.rawValue) }
    public func integer(for key: SettingsKey) -> Int { integer(forKey: key.rawValue) }
    public func string(for key: SettingsKey) -> String? { string(forKey: key.rawValue) }
    public func set(_ value: Any?, for key: SettingsKey) { set(value, forKey: key.rawValue) }
    public func removeObject(for key: SettingsKey) { removeObject(forKey: key.rawValue) }
}
