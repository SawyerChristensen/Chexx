import Foundation
import Testing
@testable import HexChessUI

/// The games won in the iMessage app, handed to the app (`MessagesWins`): each once, whichever of
/// the two is running, and none lost.
@MainActor
struct MessagesWinsTests {
    private let shared: UserDefaults
    private let app: UserDefaults
    private let wins: MessagesWins

    init() {
        let name = "MessagesWinsTests.\(UUID().uuidString)"
        shared = UserDefaults(suiteName: name + ".shared")!
        app = UserDefaults(suiteName: name + ".app")!
        wins = MessagesWins(shared: shared)
    }

    @Test func aWinIsTakenOnce() {
        wins.leave(1)
        #expect(wins.take(keptIn: app) == 1)
        #expect(wins.take(keptIn: app) == 0)
    }

    /// A player from before this was counted, or from 1.x: all their games in Messages come over.
    @Test func everyEarlierWinIsTakenTheFirstTime() {
        wins.leave(41)
        #expect(wins.take(keptIn: app) == 41)
    }

    @Test func winsAddUpUntilTheAppIsOpened() {
        wins.leave(3)
        _ = wins.take(keptIn: app)
        for total in 4...7 { wins.leave(total) }
        #expect(wins.take(keptIn: app) == 4)
    }

    /// Opening the iMessage app leaves the same count again.
    @Test func theSameCountLeftAgainIsNothingNew() {
        wins.leave(5)
        _ = wins.take(keptIn: app)
        wins.leave(5)
        #expect(wins.take(keptIn: app) == 0)
    }

    /// A Mac, or a phone where the iMessage app has never been opened.
    @Test func withoutTheIMessageAppThereIsNothingToTake() {
        #expect(wins.take(keptIn: app) == 0)
    }

    /// The iMessage app lost its count and began again: nothing is taken away, and the next win
    /// counts.
    @Test func aCountThatBeganAgainIsFollowedFromThere() {
        wins.leave(10)
        _ = wins.take(keptIn: app)
        wins.leave(0)
        #expect(wins.take(keptIn: app) == 0)
        wins.leave(1)
        #expect(wins.take(keptIn: app) == 1)
    }
}
