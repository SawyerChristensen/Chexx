import Foundation

/// The "Total Wins" the iMessage menu shows: games won from this device in Messages. Kept under
/// 1.x's "totalWins" key, so the count survives the update. `MessagesViewController` makes one and
/// hands it to the menu and the game.
struct WinCount {
    private let defaults: UserDefaults
    private let key = "totalWins"

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var count: Int { defaults.integer(forKey: key) }

    func addWin() {
        defaults.set(count + 1, forKey: key)
    }
}
