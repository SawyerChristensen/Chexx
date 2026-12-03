import HexChessCore
import HexChessEngine
import HexChessTestSupport
import Testing

/// The "one clearly best move" filter that `hexchess puzzles` mines with.
@Suite struct PuzzleFinderTests {
    let glinski = Variant.glinski
    let rule = OnlyMoveRule()

    func game(white: String, black: String, toMove side: Side = .white) -> Game {
        Game(glinski, from: Position(glinski, white: white, black: black, sideToMove: side))
    }

    func names(_ moves: [Move]) -> [String] {
        moves.map { "\(glinski.board.name(of: $0.from)) \(glinski.board.name(of: $0.to))" }
    }

    // MARK: - The rule, on scores alone

    @Test func oneMoveThatWinsIsThePuzzle() {
        let (a, b, c) = (glinski.move("f3 f9"), glinski.move("a1 a2"), glinski.move("f3 f4"))
        #expect(rule.winningMove([(b, 0), (a, 900), (c, -50)], standing: 0) == a)
    }

    @Test func twoWaysToWinAreNoPuzzle() {
        let (a, b, c) = (glinski.move("f3 f9"), glinski.move("c3 f9"), glinski.move("a1 a2"))
        #expect(rule.winningMove([(a, 900), (b, 880), (c, 0)], standing: 0) == nil)
        // A second move that wins less, but still wins, is another right answer.
        #expect(rule.winningMove([(a, 900), (b, 500), (c, 0)], standing: 0) == nil)
    }

    /// Already a rook up, saving the queen keeps what the position had; it wins nothing.
    @Test func savingAPieceIsNotWinningOne() {
        let (a, b) = (glinski.move("f3 f9"), glinski.move("a1 a2"))
        #expect(rule.winningMove([(a, 500), (b, -400)], standing: 500) == nil)
        #expect(rule.winningMove([(a, 900), (b, 500)], standing: 500) == a)
    }

    @Test func onlyOneMoveMayMate() {
        let (a, b) = (glinski.move("b1 f5"), glinski.move("b1 f1"))
        #expect(rule.winningMove([(a, 29_999), (b, 40)], standing: 0) == a)
        #expect(rule.winningMove([(a, 29_999), (b, 29_997)], standing: 0) == nil)
        #expect(OnlyMoveRule.movesToMate(29_997) == 2)
    }

    @Test func aForcedMoveIsNoPuzzle() {
        #expect(rule.winningMove([(glinski.move("f3 f9"), 900)], standing: 0) == nil)
    }

    // MARK: - Positions

    @Test func findsTheOneWayToTakeAnUndefendedQueen() throws {
        let start = game(white: "Ka1 Rf3", black: "Kl6 Qf9")
        let puzzle = try #require(PuzzleFinder(glinski).puzzle(at: start))
        #expect(names(puzzle.line) == ["f3 f9"])
        guard case .material(let gain) = puzzle.goal else { Issue.record("\(puzzle.goal)"); return }
        #expect(gain >= 800)
    }

    @Test func passesOverAQueenThatTwoPiecesCanTake() {
        let start = game(white: "Ka1 Rf3 Bc3", black: "Kl6 Qf9")
        #expect(PuzzleFinder(glinski).puzzle(at: start) == nil)
    }

    @Test func findsTheOnlyMate() throws {
        // The rook reaches the f-file at f5 or f1 and mates from either; a pawn on c1 stops one.
        let boxedIn = "Kf11 Pe10 Pg10 Pe9 Pg9"
        #expect(PuzzleFinder(glinski).puzzle(at: game(white: "Ka1 Rb1", black: boxedIn)) == nil)

        let puzzle = try #require(PuzzleFinder(glinski).puzzle(at: game(white: "Ka1 Rb1 Pc1", black: boxedIn)))
        #expect(names(puzzle.line) == ["b1 f5"])
        #expect(puzzle.goal == .mate(in: 1))
        #expect(puzzle.depthNeeded == 1)
    }

    @Test func takingBackIsTooEasy() throws {
        let before = game(white: "Ka1 Rf3 Pf5", black: "Kl6 Qf9", toMove: .black)
        let start = try before.playing("f9 f5")
        let finder = PuzzleFinder(glinski)
        #expect(finder.puzzle(at: start, after: start.lastMove) == nil)
        // Without the move before, the same position is a puzzle.
        let puzzle = try #require(finder.puzzle(at: start))
        #expect(names(puzzle.line) == ["f3 f5"])
    }

    @Test func theStartHoldsNoPuzzle() {
        #expect(PuzzleFinder(glinski).puzzle(at: Game(glinski)) == nil)
    }
}
