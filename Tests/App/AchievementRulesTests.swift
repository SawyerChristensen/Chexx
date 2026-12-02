import XCTest
import HexChessKit
@testable import HexChess

/// These conditions used to be `if` statements threaded through the 535 lines of
/// `GameScene.finalizeMove`, so the only way to check one was to play a game that earned it.
/// Phase 3 of REFACTOR_PLAN.md made them pure functions; this is the coverage that buys.
final class AchievementRulesTests: XCTestCase {

    private func emptyState(currentPlayer: PieceColor = .white) -> GameState {
        var state = GameState()
        state.board = Array(repeating: nil, count: GameState.tileCount)
        state.whiteSliderCount = 0
        state.blackSliderCount = 0
        state.currentPlayer = currentPlayer
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        return state
    }

    private func context(
        from: Square = "f5",
        to: Square = "f6",
        piece: Piece = Piece(color: .white, type: .pawn, hasMoved: true),
        wasCapture: Bool = false,
        wasPromotion: Bool = false,
        wasMoversFirstMove: Bool = false
    ) -> MoveContext {
        MoveContext(move: Move(from: from, to: to),
                    piece: piece,
                    wasCapture: wasCapture,
                    wasPromotion: wasPromotion,
                    wasMoversFirstMove: wasMoversFirstMove,
                    enPassantTarget: nil,
                    enPassantCapture: nil)
    }

    private func afterMove(_ context: MoveContext, in state: GameState,
                           local: Bool = true, cpu: Bool = false) -> [AchievementID] {
        AchievementRules.afterMove(context, in: state, moverIsLocalUser: local, moverIsCPU: cpu)
    }

    // MARK: - Per-move achievements

    func testOpeningWithTheKingEarnsHexpectTheUnexpected() {
        let state = emptyState()
        let kingOpening = context(from: "g1", to: "g2",
                                  piece: Piece(color: .white, type: .king, hasMoved: true),
                                  wasMoversFirstMove: true)

        XCTAssertTrue(afterMove(kingOpening, in: state).contains(.hexpectTheUnexpected))
    }

    func testOpeningWithAnythingElseDoesNotEarnIt() {
        let state = emptyState()
        XCTAssertFalse(afterMove(context(wasMoversFirstMove: true), in: state).contains(.hexpectTheUnexpected))
    }

    func testAKingMoveThatIsNotTheFirstMoveDoesNotEarnIt() {
        let state = emptyState()
        let later = context(from: "g1", to: "g2",
                            piece: Piece(color: .white, type: .king, hasMoved: true),
                            wasMoversFirstMove: false)

        XCTAssertFalse(afterMove(later, in: state).contains(.hexpectTheUnexpected))
    }

    func testThreePromotionsEarnHexceptionalMorale() {
        var state = emptyState()
        for _ in 0..<2 { state.recordPromotion(for: .white) }
        XCTAssertFalse(afterMove(context(), in: state).contains(.hexceptionalMorale))

        state.recordPromotion(for: .white)
        XCTAssertTrue(afterMove(context(), in: state).contains(.hexceptionalMorale))
    }

    func testPromotionsAreCountedPerColour() {
        var state = emptyState()
        for _ in 0..<3 { state.recordPromotion(for: .black) }

        XCTAssertFalse(afterMove(context(), in: state).contains(.hexceptionalMorale),
                       "White has promoted nothing; Black's three are Black's")
    }

    func testVisitingEveryTileEarnsHexplorer() {
        var state = emptyState()
        state.visitedTileIndices = Set(0..<(GameState.tileCount - 1))
        XCTAssertFalse(afterMove(context(), in: state).contains(.hexplorer))

        state.visitedTileIndices.insert(GameState.tileCount - 1)
        XCTAssertTrue(afterMove(context(), in: state).contains(.hexplorer))
    }

    func testPassingAHundredTurnsEarnsHexhausted() {
        var state = emptyState()
        // turnCount is HexPgn's move count: one variant byte plus two bytes per move.
        state.HexPgn = [0] + Array(repeating: 0, count: 100 * 2)
        XCTAssertFalse(afterMove(context(), in: state).contains(.hexhausted), "exactly 100 is not over 100")

        state.HexPgn += [0, 0]
        XCTAssertTrue(afterMove(context(), in: state).contains(.hexhausted))
    }

    func testNoneOfThoseAreAwardedForAnOpponentsMove() {
        var state = emptyState()
        state.visitedTileIndices = Set(0..<GameState.tileCount)
        for _ in 0..<3 { state.recordPromotion(for: .white) }

        XCTAssertTrue(afterMove(context(), in: state, local: false).isEmpty,
                      "achievements belong to the person holding the device")
    }

    // MARK: - Hexpedition

    func testWhiteKingReachingBlacksStartingSquareEarnsHexpedition() {
        let state = emptyState()
        let march = context(from: "g9", to: "g10",
                            piece: Piece(color: .white, type: .king, hasMoved: true))

        XCTAssertTrue(afterMove(march, in: state).contains(.hexpedition))
    }

    func testBlackKingReachingWhitesStartingSquareEarnsHexpedition() {
        let state = emptyState()
        let march = context(from: "g2", to: "g1",
                            piece: Piece(color: .black, type: .king, hasMoved: true))

        XCTAssertTrue(afterMove(march, in: state).contains(.hexpedition))
    }

    func testEachColourHasItsOwnFarCorner() {
        let state = emptyState()
        let whiteToG1 = context(from: "g2", to: "g1",
                                piece: Piece(color: .white, type: .king, hasMoved: true))

        XCTAssertFalse(afterMove(whiteToG1, in: state).contains(.hexpedition),
                       "g1 is White's own starting square")
    }

    /// Gated on the mover not being the CPU rather than on it being the local user, because in
    /// pass-and-play both colours are the local user and either may earn it.
    func testTheCPUCannotEarnHexpedition() {
        let state = emptyState()
        let march = context(from: "g9", to: "g10",
                            piece: Piece(color: .white, type: .king, hasMoved: true))

        XCTAssertFalse(afterMove(march, in: state, local: false, cpu: true).contains(.hexpedition))
    }

    func testAPassAndPlayOpponentCanStillEarnHexpedition() {
        let state = emptyState()
        let march = context(from: "g2", to: "g1",
                            piece: Piece(color: .black, type: .king, hasMoved: true))

        XCTAssertTrue(afterMove(march, in: state, local: true, cpu: false).contains(.hexpedition))
    }

    // MARK: - End-of-game achievements

    func testABareKingEarnsHexecutioner() {
        var state = emptyState()
        let earned = AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                in: &state, localUserWon: true)

        XCTAssertTrue(earned.contains(.hexecutioner), "Black is down to its king in this position")
    }

    func testALoserWithOtherPiecesDoesNotEarnHexecutioner() {
        var state = emptyState()
        state.setPiece(Piece(color: .black, type: .pawn), at: "l5")

        let earned = AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                in: &state, localUserWon: true)

        XCTAssertFalse(earned.contains(.hexecutioner))
    }

    func testBeingPutInCheckThreeTimesAndStillWinningEarnsTheGreatHexcape() {
        var state = emptyState()
        for _ in 0..<2 { state.recordPutInCheck(.white) }
        XCTAssertFalse(AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                  in: &state, localUserWon: true).contains(.greatHexcape))

        state.recordPutInCheck(.white)
        XCTAssertTrue(AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                 in: &state, localUserWon: true).contains(.greatHexcape))
    }

    func testTheGreatHexcapeIsNotAwardedWhenTheLocalUserLost() {
        var state = emptyState()
        for _ in 0..<3 { state.recordPutInCheck(.white) }

        XCTAssertFalse(AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                  in: &state, localUserWon: false).contains(.greatHexcape))
    }

    func testWinningWithEveryPieceStillOnTheBoardEarnsTacticalHexcellence() {
        var full = GameState()   // the real opening position: both sides have their full 18
        let earned = AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                in: &full, localUserWon: true)

        XCTAssertTrue(earned.contains(.tacticalHexcellence))
    }

    func testLosingAPieceCostsTacticalHexcellence() {
        var state = GameState()
        state[Square("b1")] = nil   // a White pawn

        let earned = AchievementRules.atGameEnd(outcome: .checkmate(winner: .white),
                                                in: &state, localUserWon: true)

        XCTAssertFalse(earned.contains(.tacticalHexcellence))
    }

    func testDeliveringAStalemateEarnsUnHexcitingFinish() {
        var state = emptyState()

        XCTAssertTrue(AchievementRules.atGameEnd(outcome: .stalemate(winner: .white),
                                                 in: &state, localUserWon: true).contains(.unHexcitingFinish))
        XCTAssertFalse(AchievementRules.atGameEnd(outcome: .stalemate(winner: .white),
                                                  in: &state, localUserWon: false).contains(.unHexcitingFinish))
    }

    func testARealDrawEarnsNothing() {
        var state = emptyState()

        for outcome in [GameOutcome.fiftyMoveRule, .threefoldRepetition] {
            XCTAssertTrue(AchievementRules.atGameEnd(outcome: outcome, in: &state, localUserWon: true).isEmpty,
                          "nobody won \(outcome), so nothing is earned")
        }
    }

    func testEndOfGameRulesDoNotDisturbThePosition() {
        var state = GameState()
        let before = state.board

        _ = AchievementRules.atGameEnd(outcome: .checkmate(winner: .white), in: &state, localUserWon: true)

        XCTAssertEqual(state.board, before, "the king-mobility rules ask the generator for pseudo-legal moves; nothing is played")
    }
}

/// Phase 3 of REFACTOR_PLAN.md replaced twenty-odd pairs of string literals — a snake_case local id
/// and an UpperCamelCase Game Center identifier, which had to agree and which nothing checked —
/// with one enum.
final class AchievementIDTests: XCTestCase {

    @MainActor
    func testEveryLocalIdNamesARealAchievement() {
        let known = Set(AchievementManager.shared.achievements.map(\.id))

        for achievement in AchievementID.allCases {
            XCTAssertTrue(known.contains(achievement.rawValue),
                          "\(achievement.rawValue) is not in AchievementManager.achievements")
        }
    }

    @MainActor
    func testEveryAchievementInTheStoreHasAnId() {
        let cases = Set(AchievementID.allCases.map(\.rawValue))

        for achievement in AchievementManager.shared.achievements {
            XCTAssertTrue(cases.contains(achievement.id),
                          "\(achievement.id) has no AchievementID case")
        }
    }

    func testGameCenterIdentifiersAreDistinctAndNonEmpty() {
        let identifiers = AchievementID.allCases.map(\.gameCenterIdentifier)

        XCTAssertEqual(Set(identifiers).count, identifiers.count, "two achievements share a Game Center identifier")
        XCTAssertFalse(identifiers.contains(where: \.isEmpty))
    }

    /// The two forms are not mechanically related, which is exactly why they were easy to get
    /// wrong as a pair of literals: `great_hexcape` reports as `TheGreatHexcape`.
    func testTheIdentifierPairingsThatArentMechanical() {
        XCTAssertEqual(AchievementID.greatHexcape.gameCenterIdentifier, "TheGreatHexcape")
        XCTAssertEqual(AchievementID.hexMachina.gameCenterIdentifier, "HexMachina")
        XCTAssertEqual(AchievementID.unHexcitingFinish.gameCenterIdentifier, "UnHexcitingFinish")
    }
}
