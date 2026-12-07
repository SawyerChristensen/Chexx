import HexChessCore
import HexChessEngine
import HexChessTestSupport
import Testing

/// `MateSolver` against the plainest way to find a mate: the rules' own legal moves, one position
/// at a time.
@Suite struct MateSolverTests {
    let glinski = Variant.glinski

    func position(white: String, black: String, toMove side: Side = .white) -> Position {
        Position(glinski, white: white, black: black, sideToMove: side)
    }

    func names(_ moves: [Move]) -> Set<String> {
        Set(moves.map { "\(glinski.board.name(of: $0.from)) \(glinski.board.name(of: $0.to))" })
    }

    // MARK: - The plain way

    /// The side to move can force mate within `moves` of its own.
    static func canMate(_ position: Position, within moves: Int) -> Bool {
        position.legalMoves().contains { isLost(position.applying($0), within: moves - 1) }
    }

    /// The side to move is mated, or will be within `moves` more of the other side's.
    static func isLost(_ position: Position, within moves: Int) -> Bool {
        if moves == 0 { return position.isInCheck && !position.hasLegalMove }
        let replies = position.legalMoves()
        if replies.isEmpty { return position.isInCheck }
        return replies.allSatisfy { canMate(position.applying($0), within: moves) }
    }

    /// The fewest moves each first move mates in, up to `limit`.
    static func matingMoves(_ position: Position, within limit: Int) -> [Move: Int] {
        var found: [Move: Int] = [:]
        for move in position.legalMoves() {
            let next = position.applying(move)
            if let left = (0..<limit).first(where: { isLost(next, within: $0) }) { found[move] = left + 1 }
        }
        return found
    }

    // MARK: - Positions

    /// The king has one tile to go to, f10, and a rook on the f-file takes it away.
    let boxedIn = "Kf11 Pe10 Pg10 Pe9 Pg9"

    @Test func findsEveryMateInOne() {
        let solver = MateSolver(glinski)
        let two = solver.matingMoves(in: position(white: "Ka1 Rb1", black: boxedIn), within: 1)
        #expect(names(two.map(\.move)) == ["b1 f5", "b1 f1"])
        #expect(two.allSatisfy { $0.moves == 1 })

        let one = solver.matingMoves(in: position(white: "Ka1 Rb1 Pc1", black: boxedIn), within: 3)
        #expect(names(one.filter { $0.moves == 1 }.map(\.move)) == ["b1 f5"])
    }

    @Test func theStartHoldsNoMate() {
        let solver = MateSolver(glinski)
        #expect(!solver.canMate(in: Position(glinski), within: 2))
        #expect(solver.matingMoves(in: Position(glinski), within: 2).isEmpty)
    }

    /// Black has no move and is not in check: most of a win in Gliński's game, but no mate.
    @Test func stalemateIsNotMate() {
        let stalemating = position(white: "Kc2 Qb4", black: "Ka1")
        let solver = MateSolver(glinski)
        let afterwards = stalemating.legalMoves().map(stalemating.applying).filter { next in
            !next.hasLegalMove && !next.isInCheck
        }
        #expect(!afterwards.isEmpty, "the position should offer a stalemate")
        for move in solver.matingMoves(in: stalemating, within: 1).map(\.move) {
            #expect(stalemating.applying(move).isInCheck)
        }
    }

    /// Random games leave kings in the open, so mates are common; every answer must be the plain
    /// way's, for the mates and for the moves that only look like one.
    @Test func agreesWithThePlainWayInRandomGames() throws {
        let solver = MateSolver(glinski)
        var (positions, withMate) = (0, 0)
        for seed in 1...12 as ClosedRange<UInt64> {
            try Game.random(glinski, seed: seed, plies: 120) { game in
                guard game.outcome == nil, game.moves.count % 3 == 0 else { return }
                positions += 1
                let expected = Self.matingMoves(game.position, within: 2)
                let found = solver.matingMoves(in: game.position, within: 2)
                #expect(Dictionary(uniqueKeysWithValues: found.map { ($0.move, $0.moves) }) == expected)
                #expect(solver.canMate(in: game.position, within: 2) == !expected.isEmpty)
                #expect(solver.canMate(in: game.position, within: 1) == expected.values.contains(1))
                if !expected.isEmpty { withMate += 1 }
            }
        }
        #expect(positions > 300)
        #expect(withMate >= 10, "random games should hold mates to find")
    }

    /// A mate in three is a hundred times the work, so only a few positions, where one is near.
    @Test func agreesWithThePlainWayThreeMovesDeep() throws {
        let solver = MateSolver(glinski)
        var checked = 0
        for seed in 1...40 as ClosedRange<UInt64> where checked < 6 {
            try Game.random(glinski, seed: seed, plies: 120) { game in
                guard checked < 6, game.outcome == nil,
                      solver.canMate(in: game.position, within: 3, startingWithCheck: true),
                      !solver.canMate(in: game.position, within: 2) else { return }
                checked += 1
                let expected = Self.matingMoves(game.position, within: 3)
                let found = solver.matingMoves(in: game.position, within: 3)
                #expect(Dictionary(uniqueKeysWithValues: found.map { ($0.move, $0.moves) }) == expected)
                #expect(expected.values.allSatisfy { $0 == 3 })
            }
        }
        #expect(checked == 6)
    }
}
