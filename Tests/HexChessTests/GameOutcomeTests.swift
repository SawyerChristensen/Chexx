import XCTest
import HexChessKit
@testable import HexChess

/// `GameOutcome` holds two things that were literals repeated at three call sites inside
/// `GameScene.finalizeMove`: the Elo score for a result, and the method name the game-over window
/// shows. Phase 3 of REFACTOR_PLAN.md collapsed those three near-identical blocks into one, which
/// only works if the scores still come out the way they did.
final class GameOutcomeTests: XCTestCase {

    // MARK: - Elo scores

    func testCheckmateScoresAFullWinAndAFullLoss() {
        let outcome = GameOutcome.checkmate(winner: .white)

        XCTAssertEqual(outcome.score(for: .white), 1.0)
        XCTAssertEqual(outcome.score(for: .black), 0.0)
    }

    /// Stalemate is deliberately *not* a draw in this game.
    func testStalemateScoresThreeQuartersToTheSideDeliveringIt() {
        let outcome = GameOutcome.stalemate(winner: .black)

        XCTAssertEqual(outcome.score(for: .black), 0.75)
        XCTAssertEqual(outcome.score(for: .white), 0.25)
    }

    func testARealDrawScoresHalfEach() {
        for outcome in [GameOutcome.fiftyMoveRule, .threefoldRepetition] {
            XCTAssertEqual(outcome.score(for: .white), 0.5, "\(outcome)")
            XCTAssertEqual(outcome.score(for: .black), 0.5, "\(outcome)")
        }
    }

    func testEverySideScoresSumToOne() {
        for outcome: GameOutcome in [.checkmate(winner: .white), .checkmate(winner: .black),
                                     .stalemate(winner: .white), .stalemate(winner: .black),
                                     .fiftyMoveRule, .threefoldRepetition] {
            XCTAssertEqual(outcome.score(for: .white) + outcome.score(for: .black), 1.0,
                           "a result has to be zero-sum, or Elo drifts: \(outcome)")
        }
    }

    // MARK: - Winner, loser, draw

    func testOnlyTheTwoDrawsHaveNoWinner() {
        XCTAssertEqual(GameOutcome.checkmate(winner: .white).winner, .white)
        XCTAssertEqual(GameOutcome.checkmate(winner: .white).loser, .black)
        XCTAssertFalse(GameOutcome.checkmate(winner: .white).isDraw)

        XCTAssertEqual(GameOutcome.stalemate(winner: .black).winner, .black)
        XCTAssertEqual(GameOutcome.stalemate(winner: .black).loser, .white)
        XCTAssertFalse(GameOutcome.stalemate(winner: .black).isDraw,
                       "stalemate has a winner — it scores 0.75/0.25, not 0.5/0.5")

        XCTAssertNil(GameOutcome.fiftyMoveRule.winner)
        XCTAssertNil(GameOutcome.threefoldRepetition.winner)
        XCTAssertTrue(GameOutcome.fiftyMoveRule.isDraw)
        XCTAssertTrue(GameOutcome.threefoldRepetition.isDraw)
    }

    /// `GameOverWindow` runs these through `NSLocalizedString`, so they have to stay exactly the
    /// strings the string catalog has keys for — they were literals at the presentation sites.
    func testMethodNamesAreTheStringsTheGameOverWindowLocalizes() {
        XCTAssertEqual(GameOutcome.checkmate(winner: .white).methodName, "Checkmate")
        XCTAssertEqual(GameOutcome.stalemate(winner: .white).methodName, "Stalemate")
        XCTAssertEqual(GameOutcome.fiftyMoveRule.methodName, "Fifty-Move Rule")
        XCTAssertEqual(GameOutcome.threefoldRepetition.methodName, "Threefold Repetition")
    }

    // MARK: - The Elo sentence

    /// The three copies of this block each formatted the rating change by hand, including the
    /// explicit "+" for an increase that `%d` would not print.
    func testAnIncreaseIsSignedAndADecreaseIsNot() {
        XCTAssertTrue(GameScene.eloChangeText(from: 1200, to: 1216).contains("+16"))
        XCTAssertTrue(GameScene.eloChangeText(from: 1200, to: 1184).contains("-16"))
        XCTAssertTrue(GameScene.eloChangeText(from: 1200, to: 1200).contains("+0"),
                      "no change still reads as +0 rather than bare 0")
    }

    func testAGuestWithNoStoredRatingIsToldToSignIn() {
        let guest = GameScene.eloChangeText(from: nil, to: nil)

        XCTAssertFalse(guest.contains("1200"))
        XCTAssertEqual(guest, GameScene.eloChangeText(from: 1200, to: nil),
                       "a missing value on either side means there is no rating to report")
    }

    // MARK: - GameStatus

    func testOnlyTerminalStatusesEndTheGame() {
        XCTAssertFalse(GameStatus.ongoing.isGameOver)
        XCTAssertFalse(GameStatus.check(from: ["b2"]).isGameOver)
        XCTAssertTrue(GameStatus.checkmate.isGameOver)
        XCTAssertTrue(GameStatus.stalemate.isGameOver)
        XCTAssertTrue(GameStatus.fiftyMoveRule.isGameOver)
        XCTAssertTrue(GameStatus.threefoldRepetition.isGameOver)
    }

    /// Every terminal status is defined from the point of view of the side to move: that is the
    /// side that has been mated or stalemated, so the winner is its opponent.
    func testTheOutcomeNamesTheOpponentOfTheSideToMoveAsWinner() {
        XCTAssertEqual(GameStatus.checkmate.outcome(sideToMove: .black), .checkmate(winner: .white))
        XCTAssertEqual(GameStatus.checkmate.outcome(sideToMove: .white), .checkmate(winner: .black))
        XCTAssertEqual(GameStatus.stalemate.outcome(sideToMove: .black), .stalemate(winner: .white))
        XCTAssertNil(GameStatus.ongoing.outcome(sideToMove: .white))
        XCTAssertNil(GameStatus.check(from: ["b2"]).outcome(sideToMove: .white))
    }

    func testCheckCarriesTheSquaresItComesFrom() {
        let status = GameStatus.check(from: ["b2", "c5"])

        XCTAssertTrue(status.isCheck)
        XCTAssertEqual(status.checkingSquares, ["b2", "c5"])
        XCTAssertTrue(GameStatus.ongoing.checkingSquares.isEmpty)
    }
}
