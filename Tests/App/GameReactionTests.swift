import HexChessCore
import HexChessUI
import XCTest
@testable import HexChess

/// What the reactions ask of the services, played through a real game.
@MainActor
final class GameReactionTests: XCTestCase {
    private let againstCPU = Players(white: .person, black: .cpu)

    /// Plays `moves` and hands every event to `reaction`.
    private func play(_ moves: [Move], to reaction: some GameReaction) throws {
        var game = Game(.glinski)
        for move in moves {
            let (next, events) = try game.playing(move)
            game = next
            for event in events { reaction.handle(event, in: next) }
        }
    }

    func testBeatingTheCPUUnlocksAndCountsTheWinOnce() throws {
        let achievements = SpyAchievementService()

        try play(TestGames.whiteMatesInNine, to: AchievementReaction(players: againstCPU, achievements: achievements))

        XCTAssertTrue(achievements.unlocked.contains(.hexceptionalWin))
        XCTAssertTrue(achievements.unlocked.contains(.hexMachina))
        // e4-e5: tiles 33 and 34 in 1.x's numbering.
        XCTAssertEqual(achievements.recordedWins, ["33-34"])
    }

    func testLosingToTheCPUCountsNothing() throws {
        let achievements = SpyAchievementService()

        let cpuWins = Players(white: .cpu, black: .person)
        try play(TestGames.whiteMatesInNine, to: AchievementReaction(players: cpuWins, achievements: achievements))

        XCTAssertEqual(achievements.unlocked, [])
        XCTAssertEqual(achievements.recordedWins, [])
    }

    func testBeatingTheCPUOrSomeoneElsewhereAsksForAReview() throws {
        func requests(_ players: Players) throws -> Int {
            let reviews = SpyReviewPrompting()
            try play(TestGames.whiteMatesInNine, to: ReviewReaction(players: players, reviews: reviews))
            return reviews.requests
        }
        XCTAssertEqual(try requests(againstCPU), 1)
        XCTAssertEqual(try requests(Players(white: .person, black: .remote)), 1)
        XCTAssertEqual(try requests(Players(white: .cpu, black: .person)), 0, "the CPU won")
        XCTAssertEqual(try requests(Players(white: .remote, black: .person)), 0, "the opponent won")
        XCTAssertEqual(try requests(Players(white: .person, black: .person)), 0, "pass and play")
    }

    func testAReviewAfterAMateWaitsForTheKingToFall() throws {
        let reviews = SpyReviewPrompting()
        let reaction = ReviewReaction(players: againstCPU, reviews: reviews)

        try play(TestGames.whiteMatesInNine, to: reaction)
        reaction.handle(.ended(.resignation(winner: .white)), in: Game(.glinski))

        XCTAssertEqual(reviews.waits, [BoardView.checkmateTime, .zero], "a resignation has nothing to watch")
    }
}
