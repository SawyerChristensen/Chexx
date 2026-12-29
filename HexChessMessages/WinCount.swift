import Foundation
import HexChessFormats
import HexChessUI
import Observation

/// The "Total Wins" the iMessage menu shows: games won in Messages, on this device and, as far as
/// the app has heard through the player's iCloud, on their others. This device's are kept under
/// 1.x's "totalWins" key, in this app's own defaults, so the count survives the update.
/// `MessagesViewController` makes one and hands it to the menu and the game.
///
/// Each win counts toward the app's Hexathon and Hextraordinary too: the count is left where the
/// app can read it (`MessagesWins`).
@MainActor
@Observable
final class WinCount {
    /// Won on this device.
    private var count: Int
    private var elsewhere: Int

    /// What the menu shows.
    var total: Int { count + elsewhere }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let forTheApp = MessagesWins()
    @ObservationIgnored private let key = "totalWins"
    /// 2.0's own: the games whose win came in a bubble and has been counted.
    @ObservationIgnored private let countedKey = "countedWins"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        count = defaults.integer(forKey: key)
        elsewhere = forTheApp.elsewhere
    }

    func addWin() {
        count += 1
        defaults.set(count, forKey: key)
        leaveForTheApp()
    }

    /// As the window opens too, not only at a win: those from before the app counted them, 1.x's
    /// included, have never been left for it. What the app has left here is read then.
    func leaveForTheApp() {
        let resigned = (defaults.stringArray(forKey: countedKey) ?? []).compactMap {
            URL(string: $0).flatMap(MessageLink.init(url:))?.fingerprint
        }
        forTheApp.leave(count, resigned: resigned)
        elsewhere = forTheApp.elsewhere
    }

    /// A win that arrived in a bubble, such as the other person's resignation, which is there
    /// each time its bubble is opened: counted once for `game`, the bubble's link.
    func addWin(forGame game: String) {
        var counted = defaults.stringArray(forKey: countedKey) ?? []
        guard !counted.contains(game) else { return }
        counted.append(game)
        // The newest fifty: a game older than that is not opened again for the first time.
        defaults.set(Array(counted.suffix(50)), forKey: countedKey)
        addWin()
    }
}
