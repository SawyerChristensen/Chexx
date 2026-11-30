//
//  AppEnvironment.swift
//  Chexx
//
//  How the running process was launched.
//

import Foundation

/// Launch-time configuration, used to put the app in a self-contained offline mode for UI tests.
///
/// XCUITest drives the real app, and in normal operation launching it configures Firebase, signs
/// in anonymously, authenticates Game Center, registers for push, and reads and writes saved games
/// in the Documents directory. None of that belongs in a UI test: it needs a network, the results
/// are non-deterministic, and it would leave real saves and a real anonymous account behind.
///
/// `-uiTesting` turns all of it off. Each check is a read of the process arguments, computed once,
/// so a normal launch pays a single array scan and behaves exactly as it did before.
///
/// This is a seam, not an architecture: once services sit behind protocols (see Phase 4 in
/// REFACTOR_PLAN.md) the fakes get injected instead, and these checks collapse into the injection
/// site.
enum AppEnvironment {

    enum LaunchArgument: String, CaseIterable {
        /// Offline mode: no Firebase, no Game Center, no push, saves kept away from real ones.
        case uiTesting = "-uiTesting"
        /// Remove anything a previous test run saved before this launch reads it.
        case resetSavedGames = "-uiTestingResetSavedGames"
        /// Start the main menu with a resumable single-player game already on disk.
        case seedSinglePlayerGame = "-uiTestingSeedSinglePlayerGame"
    }

    /// Whether this process was launched by the UI tests.
    static let isUITesting = contains(.uiTesting)

    static func contains(_ argument: LaunchArgument) -> Bool {
        ProcessInfo.processInfo.arguments.contains(argument.rawValue)
    }

    /// Folder under Documents that saved games live in while testing, so a test run can never
    /// read or overwrite a real player's saves. `nil` during a normal launch, which keeps saves
    /// exactly where they have always been.
    static var saveDirectoryName: String? {
        isUITesting ? "UITesting" : nil
    }

    /// Applies whatever launch state the tests asked for. Called once, at launch.
    ///
    /// Reset runs before seeding, since reset empties the directory the seed writes into.
    static func prepareForUITestingIfNeeded() {
        guard isUITesting else { return }

        if contains(.resetSavedGames) {
            resetSavedState()
        }
        if contains(.seedSinglePlayerGame) {
            seedResumableSinglePlayerGame()
        }
    }

    private static func resetSavedState() {
        let directory = getDocumentsDirectory()
        let contents = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )
        for url in contents ?? [] {
            try? FileManager.default.removeItem(at: url)
        }

        // Settings the app reads through @AppStorage/UserDefaults, reset so each run starts from
        // the same place. Only the keys the app actually owns, so nothing else on the simulator
        // is touched.
        let defaults = UserDefaults.standard
        for key in [
            "highlightEnabled", "soundEffectsEnabled", "lowMotionEnabled", "backgroundMusicEnabled",
            "wobbleEffect", "rotateBoard", "singlePlayerHumanColor", "hasEnteredOnlineGame",
            "isLoggedIn", "email", "displayName", "profileImageURL", "country", "eloScore",
            "mostRecentGameId", "playerTurnNotifEnabled", "gameCenterPhotoBase64",
            "deviceToken", "fcmToken",
        ] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Writes a resumable single-player save, so a test can exercise the main menu's "continue"
    /// path without having to play a game first.
    ///
    /// Written synchronously and directly, bypassing `saveGameStateToFile`: that enqueues onto
    /// `GameFileStore`'s background queue, and the menu checks for the file with `fileExists` as
    /// soon as it appears, which would race. A lone variant byte is a complete, valid save at the
    /// opening position — `HexPgnToGameState` treats it as a game with no moves played.
    private static func seedResumableSinglePlayerGame() {
        let save = HexPgnSaveData(date: Date(), hexPgn: [0], cpuColor: "black")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(save) else { return }
        let url = getDocumentsDirectory().appendingPathComponent("currentSinglePlayer")
        try? data.write(to: url)
    }
}
