import HexChessCore
import HexChessEngine
import HexChessTestSupport
import Testing

@Suite struct SearchTests {
    let glinski = Variant.glinski

    func game(white: String, black: String, toMove side: Side = .white) -> Game {
        Game(glinski, from: Position(glinski, white: white, black: black, sideToMove: side))
    }

    func best(_ game: Game, depth: Int, seed: UInt64 = 1) -> Search.Result? {
        var random = SeededGenerator(seed: seed)
        var limits = Search.Limits()
        limits.depth = depth
        return Search(game.variant).run(game, limits, using: &random)
    }

    /// 1.x could not see checkmate: Hard found 1 of these 60, Medium 14.
    @Test func findsEveryMateInOne() throws {
        let positions = try matesInOne(60)
        #expect(positions.count == 60)
        for depth in 1...4 {
            let found = try positions.filter { game in
                let move = try #require(best(game, depth: depth)).move
                return try isMate(game.playing(move).game)
            }
            #expect(found.count == 60, "at depth \(depth)")
        }
    }

    @Test func avoidsBeingMatedWhenItCan() throws {
        var checked = 0
        for game in try matesInOne(60) {
            // Step back to before the blunder, and see whether the CPU would make it.
            let before = try Game(glinski, replaying: Array(game.moves.dropLast()))
            let canEscape = try before.position.legalMoves().contains { move in
                let after = try before.playing(move).game
                return after.outcome == nil && !allowsMate(after)
            }
            guard canEscape else { continue }
            let move = try #require(best(before, depth: 3)).move
            #expect(try !allowsMate(before.playing(move).game))
            checked += 1
        }
        #expect(checked > 30)
    }

    @Test func findsMateInTwo() throws {
        let result = try #require(best(game(white: "Ka1 Qf1 Rb1", black: "Kf11"), depth: 6))
        #expect(result.score > 29_000)
    }

    /// The horizon effect: a queen taking a defended pawn looks good until the recapture.
    @Test func doesNotGrabADefendedPawn() throws {
        let start = game(white: "Ka1 Qf1", black: "Kl6 Pf6 Rf9")
        let move = try #require(best(start, depth: 1)).move
        #expect(glinski.board.name(of: move.to) != "f6")
    }

    @Test func wouldRatherMateThanStalemate() throws {
        let start = game(white: "Kg8 Qb1", black: "Kg10")
        let result = try #require(best(start, depth: 5))
        #expect(result.score > 29_000)
    }

    /// In Gliński's game the side giving stalemate scores three quarters.
    @Test func stalemateIsWorthSomethingInBetween() {
        #expect(Score.forResult(0.75) == 200)
        #expect(Score.forResult(0.5) == 0)
        #expect(Score.forResult(0.25) == -200)
    }

    @Test func aLosingSideTakesADraw() throws {
        let cycle = ["c2 b2", "a3 a4", "b2 c2", "a4 a3"]
        var game = game(white: "Ka1 Qc2", black: "Ka3 Qa6 Rl1 Pb6 Qb7 Qc8")
        for move in cycle { game = try game.playing(move) }
        let result = try #require(best(game, depth: 4))
        #expect(result.score >= 0)
    }

    // MARK: - The search itself

    @Test(arguments: Variant.testVariants.map(\.id))
    func playsWholeGamesInEveryVariant(id: Variant.ID) throws {
        let variant = Variant.testVariants.first { $0.id == id }!
        var random = SeededGenerator(seed: 4)
        let search = Search(variant)
        var game = Game(variant)
        while game.outcome == nil, game.moves.count < 60 {
            var limits = Search.Limits()
            limits.depth = 3
            let result = try #require(search.run(game, limits, using: &random))
            // Three moves ahead, even with checks and captures followed further, is not much work.
            #expect(result.nodes < 300_000)
            game = try game.playing(result.move).game
        }
        #expect(game.moves.count > 10)
    }

    @Test func leavesTheBoardAsItFoundIt() throws {
        var random = SeededGenerator(seed: 2)
        let search = Search(glinski)
        try Game.random(glinski, seed: 8, plies: 30) { game in
            for nodes in [1, 50, 3_000] {
                var limits = Search.Limits()
                limits.nodes = nodes
                _ = search.run(game, limits, using: &random)
                #expect(Position(search.board) == game.position)
                #expect(Position(search.board).hash == game.position.hash)
            }
        }
    }

    @Test func theRunningScoreMatchesOneCountedAfresh() throws {
        let evaluation = Evaluation(glinski)
        var total = evaluation.total(Position(glinski).board())
        #expect(total == 0)
        try Game.random(glinski, seed: 12, plies: 150) { game in
            guard let last = game.lastMove else { return }
            let board = try Game(glinski, replaying: Array(game.moves.dropLast())).position.board()
            let undo = board.make(last.move)
            total += evaluation.change(undo, board)
            #expect(total == evaluation.total(game.position.board()))
        }
    }

    /// Skipping moves that cannot matter must not change what the position is worth.
    @Test(arguments: 1...2) func agreesWithScoringEveryMove(depth: Int) throws {
        try Game.random(glinski, seed: 21, plies: 60) { game in
            guard game.moves.count.isMultiple(of: 6), game.outcome == nil else { return }
            let result = try #require(best(game, depth: depth))
            var limits = Search.Limits()
            limits.depth = depth
            let scores = Search(glinski).scores(game, limits)
            #expect(result.score == scores.map(\.score).max())
        }
    }

    /// Games that reached positions with many captures and checks, where following every one took
    /// longer than the CPU had.
    @Test(arguments: [
        "14-16 48-68 21-43 76-75 42-62 39-48 30-42 84-82 63-65 69-47 40-63 75-74 65-74 29-11 43-14 67-65 42-53 50-74 53-31 36-34 54-56 11-29 63-79 12-11 71-73 19-17 62-81 11-10 81-86",
        "30-15 49-58 41-74 57-56 74-88 84-83 13-43 60-59 71-73 19-17 63-65 69-38 65-56 77-69 33-34 69-84 54-55 67-65 15-54 59-77 6-7 48-57 23-24 76-74 14-16 58-19 24-25 36-35 7-8 39-1 21-7 1-7",
        "42-22 84-83 70-43 48-68 41-32 67-65 44-45 77-90 63-64 90-89 30-42 29-18 33-35 69-38 21-33 57-56 45-56 89-87 43-53 87-88 61-72 88-87 54-55 87-81 14-16 68-75 13-15 20-29 56-46 83-82",
        "70-62 50-38 78-79 77-68 23-24 39-18 40-23 69-47 79-80 84-82 30-22 57-55 63-65 18-45 71-73 27-25 80-81 19-17 73-74 76-75 74-82 12-10 23-10 17-16 62-53 20-18 22-43 18-19 10-19 16-24 51-30 38-27 82-75 27-35 75-76 35-44 53-51",
    ])
    func wildPositionsDoNotRunAway(text: String) throws {
        let moves = text.split(separator: " ").map { pair in
            let cells = pair.split(separator: "-").map { Cell(index: Int($0)!) }
            return Move(from: cells[0], to: cells[1])
        }
        let game = try Game(glinski, replaying: moves)
        let result = try #require(best(game, depth: 2))
        #expect(result.nodes < 60_000)
        var limits = Search.Limits()
        limits.depth = 2
        let search = Search(glinski)
        _ = search.scores(game, limits)
        #expect(search.nodes < 600_000)
    }

    @Test func stopsAtItsDeadline() throws {
        var random = SeededGenerator(seed: 1)
        var limits = Search.Limits()
        limits.deadline = .now + .milliseconds(100)
        let start = ContinuousClock.now
        _ = Search(glinski).run(Game(glinski), limits, using: &random)
        #expect(ContinuousClock.now - start < .milliseconds(600))
    }

    // MARK: - Helpers

    private func matesInOne(_ count: Int) throws -> [Game] {
        var found: [Game] = []
        var seed: UInt64 = 0
        while found.count < count, seed < 4_000 {
            seed += 1
            try Game.random(glinski, seed: seed, plies: 120) { game in
                if found.count < count, game.outcome == nil, allowsMate(game),
                   found.last?.moves.prefix(10) != game.moves.prefix(10) {
                    found.append(game)
                }
            }
        }
        return found
    }

    private func allowsMate(_ game: Game) -> Bool {
        game.position.legalMoves().contains { move in
            let after = game.position.applying(move)
            return after.isInCheck && !after.hasLegalMove
        }
    }

    private func isMate(_ game: Game) -> Bool {
        if case .checkmate = game.outcome { true } else { false }
    }
}
