import Foundation

/// The games won in the iMessage app, on their way to the app, where they count toward the
/// achievements for winning many (Hexathon and Hextraordinary; Sawyer, December 2026).
///
/// The app cannot read what its iMessage app keeps for itself, so the iMessage app leaves its count
/// in the App Group's defaults, and the app takes what is new each time it comes to the front. Each
/// writes a number of its own and only reads the other's: the iMessage app how many games it has
/// ever won, the app how many of those it has had. So a win is counted once, whichever of the two
/// is running, and none is lost between them.
///
/// A Mac has no iMessage app, so there is never anything to take.
@MainActor
public struct MessagesWins {
    /// The iMessage app's, in the App Group: every game it has won.
    private static let wonKey = "messagesWins"
    /// The app's, in its own defaults: how many of those it has taken.
    private static let takenKey = "messagesWinsTaken"

    private let shared: UserDefaults

    public init(shared: UserDefaults = .appGroup) {
        self.shared = shared
    }

    /// The iMessage app's side: it has won `total` games, this one included.
    public func leave(_ total: Int) {
        guard shared.object(forKey: Self.wonKey) as? Int != total else { return }
        shared.set(total, forKey: Self.wonKey)
    }

    /// The app's side: how many games have been won in Messages since it last asked. The first time,
    /// that is every game ever won there. `own` is the app's own defaults, where it keeps its place.
    public func take(keptIn own: UserDefaults) -> Int {
        guard let won = shared.object(forKey: Self.wonKey) as? Int else { return 0 }
        let taken = own.integer(forKey: Self.takenKey)
        guard won != taken else { return 0 }
        own.set(won, forKey: Self.takenKey)
        // Fewer than before: the iMessage app's count began again, so the app's place does too.
        return max(0, won - taken)
    }
}
