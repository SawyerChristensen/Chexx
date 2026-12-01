//
//  AccessibilityIdentifiers.swift
//  HexChess
//
//  Stable identifiers for the controls the UI tests drive.
//

import Foundation

/// Identifiers for UI the tests need to find.
///
/// Compiled into both the app and HexChessUITests, so the two cannot drift apart: a renamed case is a
/// compile error in the tests rather than a test that silently stops finding its button.
///
/// Identifiers rather than labels on purpose — the app is localized (Localizable.xcstrings covers
/// every menu string), so a test keyed on "Single Player" passes in English and fails in Dutch.
/// Identifiers are not localized and not shown to anyone.
enum A11y {

    enum Menu {
        static let title = "menu.title"
        static let singlePlayer = "menu.singlePlayer"
        static let passAndPlay = "menu.passAndPlay"
        static let online = "menu.online"
        static let settings = "menu.settings"
        static let profile = "menu.profile"
        static let tutorial = "menu.tutorial"
        static let leaderboard = "menu.leaderboard"
        static let playAsPicker = "menu.playAsPicker"
        static let newGame = "menu.newGame"
        static let resumeGame = "menu.resumeGame"
    }

    enum Game {
        /// The SpriteKit board as a whole. Individual hexagons are SKNodes, which XCUITest cannot
        /// address, so tile-level interaction stays in the unit tests against GameScene.
        static let board = "game.board"
        static let back = "game.back"
        static let moveHistory = "game.moveHistory"
    }

    enum Sheet {
        static let settings = "sheet.settings"
    }

    enum Settings {
        static let highlightToggle = "settings.highlight"
        static let soundEffectsToggle = "settings.soundEffects"
        static let backgroundMusicToggle = "settings.backgroundMusic"
    }
}
