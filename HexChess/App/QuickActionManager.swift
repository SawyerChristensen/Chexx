//
//  QuickActionManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 7/21/26.
//

import Foundation

// Mirrors the UIApplicationShortcutItemType values declared in Info.plist's
// UIApplicationShortcutItems (Home Screen quick actions), and the daily puzzle reminder's tap.
enum QuickAction: String {
    case vsCPU = "com.hexchess.quickaction.vsCPU"
    case passAndPlay = "com.hexchess.quickaction.passAndPlay"
    case online = "com.hexchess.quickaction.online"
    /// A daily puzzle reminder was tapped (`PuzzleReminders`); not a Home Screen quick action.
    case dailyPuzzle = "com.hexchess.quickaction.dailyPuzzle"
}

// Bridges a Home Screen quick action tap (handled in AppDelegate, for both
// cold launch and while already running) to HomeView, which consumes and
// clears it once handled.
/// The Home Screen quick action the app was opened with, until the menu acts on it.
final class QuickActionManager: ObservableObject {

    @Published var pendingAction: QuickAction?
    /// The code of the online game a notification was tapped for, until the Online page opens it.
    @Published var pendingGame: String?
    /// The code of the game an invite link was opened for (`GameLink`), until Join joins it.
    @Published var pendingInvite: String?
    /// A link opened, an invite's or a finished game's, until the home screen opens it. The window
    /// takes it (`HexChessApp`), since the home screen is built a few frames after a launch's first
    /// (`LaunchHandoff.showsWindow`), and a link a launch is for arrives before then.
    @Published var pendingLink: URL?
}
