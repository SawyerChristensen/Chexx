import HexChessCore
import HexChessEngine
import HexChessTestSupport
import Testing

/// The mates that `hexchess puzzles` mines: one answer, and the defender holding out.
@Suite struct PuzzleFinderTests {
    let glinski = Variant.glinski

    func game(white: String, black: String, toMove side: Side = .white) -> Game {
        Game(glinski, from: Position(glinski, white: white, black: black, sideToMove: side))
    }

    func notation(_ puzzle: Puzzle) throws -> [String] {
        var game = puzzle.game
        return try puzzle.line.map { move in
            game = try game.playing(move).game
            return try #require(game.lastMove).notation
        }
    }

    // MARK: - Positions from CPU games

    /// The queen checks, the bishop can only step between, and the rook mates behind it.
    let mateInTwo = (
        white: "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
        black: "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7"
    )
    /// The rook is given up to bring the queen in.
    let mateInThree = (
        white: "Kg1 Qg3 Rg5 Bd1 Bh3 Nh6 Pb2 Pc2 Pd4 Pe4",
        black: "Kh8 Qf9 Ri8 Be6 Nf8 Pb3 Pc7 Pd6 Ph5 Pi4 Pk4"
    )

    @Test func findsAMateInTwo() throws {
        let start = game(white: mateInTwo.white, black: mateInTwo.black)
        let puzzle = try #require(PuzzleFinder(glinski).puzzle(at: start))
        #expect(puzzle.mateIn == 2)
        #expect(try notation(puzzle) == ["Qf9+", "Bf10", "Re10#"])
        #expect(puzzle.traits.keyChecks)
        #expect(puzzle.traits.keyPiece == "Q")
        #expect(puzzle.traits.keyTakes == 0)
        #expect(puzzle.traits.quietMoves == 0)
        #expect(puzzle.traits.sacrifices == 0)
        #expect(puzzle.traits.lead == -2, "a queen, two rooks and a bishop each; Black has a pawn and a bishop more")
        #expect(puzzle.traits.choices == start.position.legalMoves().count)
    }

    @Test func findsAMateInThree() throws {
        let start = game(white: mateInThree.white, black: mateInThree.black)
        let puzzle = try #require(PuzzleFinder(glinski).puzzle(at: start))
        #expect(puzzle.mateIn == 3)
        #expect(try notation(puzzle) == ["Rg9+", "Qxg9", "Qxg9+", "Ki6", "Qh7#"])
        #expect(puzzle.traits.keyIsOffered, "the rook can be taken, and is")
        #expect(puzzle.traits.sacrifices == 1)
        #expect(puzzle.traits.keyPiece == "R")

        // Told to look no further than two moves, it finds nothing.
        let finder = PuzzleFinder(glinski)
        finder.longest = 2
        #expect(finder.puzzle(at: start) == nil)
        #expect(finder.mayHoldPuzzle(start.position) == false)
    }

    @Test func aQuickLookLetsThePuzzlesThrough() {
        let finder = PuzzleFinder(glinski)
        #expect(finder.mayHoldPuzzle(game(white: mateInTwo.white, black: mateInTwo.black).position))
        #expect(finder.mayHoldPuzzle(game(white: mateInThree.white, black: mateInThree.black).position))
        #expect(!finder.mayHoldPuzzle(Position(glinski)))
    }

    /// The rook mates from f5; with nothing on c1 it mates from f1 as well. Either way the mate is
    /// one move off, and that is no puzzle.
    @Test func aMateInOneIsNoPuzzle() {
        let boxedIn = "Kf11 Pe10 Pg10 Pe9 Pg9"
        let finder = PuzzleFinder(glinski)
        #expect(finder.puzzle(at: game(white: "Ka1 Rb1", black: boxedIn)) == nil)
        #expect(finder.puzzle(at: game(white: "Ka1 Rb1 Pc1", black: boxedIn)) == nil)
        #expect(!finder.mayHoldPuzzle(game(white: "Ka1 Rb1 Pc1", black: boxedIn).position))
    }

    @Test func theStartHoldsNoPuzzle() {
        #expect(PuzzleFinder(glinski).puzzle(at: Game(glinski)) == nil)
    }

    // MARK: - Every puzzle it finds

    /// In random games, where mates are common: a puzzle wherever exactly one move mates in two
    /// and none mates in one, and nowhere else. Its line is that move, a reply, and mate.
    @Test func setsAPuzzleOnlyWhereOneMoveMates() throws {
        let finder = PuzzleFinder(glinski)
        finder.longest = 2
        var (puzzles, twoAnswers) = (0, 0)
        for seed in 1...12 as ClosedRange<UInt64> {
            try Game.random(glinski, seed: seed, plies: 140) { played in
                guard played.outcome == nil else { return }
                let start = Game(glinski, from: played.position)
                let mating = MateSolverTests.matingMoves(start.position, within: 2)
                let puzzle = finder.puzzle(at: start)
                guard mating.count == 1, mating.values.first == 2 else {
                    #expect(puzzle == nil, "\(mating.count) moves mate after \(played.moves.count) moves, seed \(seed)")
                    if mating.count > 1, !mating.values.contains(1) { twoAnswers += 1 }
                    return
                }
                puzzles += 1
                let line = try #require(puzzle).line
                #expect(line.count == 3)
                #expect(line[0] == mating.keys.first)
                let end = try start.playing(line[0]).game.playing(line[1]).game.playing(line[2]).game
                #expect(end.outcome == .checkmate(winner: start.sideToMove))
            }
        }
        #expect(puzzles >= 5, "random games should hold puzzles to find")
        #expect(twoAnswers >= 5, "and mates with two answers to pass over")
    }

    /// With two moves to go the solver has one good move, and the defender has not given in: no
    /// other reply to the first move holds out longer.
    @Test func theDefenderHoldsOutInAMateInThree() throws {
        let start = game(white: mateInThree.white, black: mateInThree.black)
        let puzzle = try #require(PuzzleFinder(glinski).puzzle(at: start))
        let afterKey = start.position.applying(puzzle.line[0])
        let afterReply = afterKey.applying(puzzle.line[1])
        #expect(!MateSolverTests.canMate(afterReply, within: 1), "the reply allows no mate at once")
        let answers = MateSolverTests.matingMoves(afterReply, within: 2)
        #expect(Array(answers.keys) == [puzzle.line[2]], "one move keeps the mate")
    }
}

extension Puzzle: Equatable {
    package static func == (a: Puzzle, b: Puzzle) -> Bool {
        a.game.position == b.game.position && a.line == b.line && a.traits == b.traits
    }
}
