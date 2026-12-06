import HexChessCore
import HexChessTestSupport
import Testing

@Suite struct GameTests {
    let glinski = Variant.glinski

    func game(white: String, black: String, toMove side: Side = .white) -> Game {
        Game(glinski, from: Position(glinski, white: white, black: black, sideToMove: side))
    }

    // MARK: - The start

    @Test func startsLikeGlinskis() {
        let game = Game(glinski)
        #expect(game.position.pieces(of: .white).count == 18)
        #expect(game.position.pieces(of: .black).count == 18)
        #expect(game.position.royalCell(of: .white) == glinski.board.cell(named: "g1"))
        #expect(game.position.royalCell(of: .black) == glinski.board.cell(named: "g10"))
        #expect(game.sideToMove == .white)
        #expect(game.outcome == nil)
        #expect(!game.position.isInCheck)
    }

    @Test func refusesIllegalMoves() {
        #expect(throws: Game.IllegalMove.self) { try Game(glinski).playing("a1 a2") }
        #expect(throws: Game.IllegalMove.self) { try Game(glinski).playing("g10 h9") }
        #expect(throws: Game.IllegalMove.self) { try Game(glinski).playing("e1 e10") }
    }

    @Test func playingLeavesTheOriginalGameAlone() throws {
        let game = Game(glinski)
        let after = try game.playing("b1 b2")
        #expect(game.moves.isEmpty && after.moves.count == 1)
        #expect(game.position == Position(glinski))
    }

    @Test func replayingReachesTheSamePosition() throws {
        var last = Game(glinski)
        try Game.random(glinski, seed: 3, plies: 100) { last = $0 }
        let replayed = try Game(glinski, replaying: last.moves)
        #expect(replayed.position == last.position)
        #expect(replayed.records == last.records)
        #expect(replayed.outcome == last.outcome)
    }

    // MARK: - Check

    @Test func reportsChecks() throws {
        let start = game(white: "Ka1 Qf1", black: "Kg10")
        let (after, events) = try start.playing(glinski.move("f1 g1"))
        let queen = glinski.board.cell(named: "g1")!
        #expect(after.lastMove?.checkers == [queen])
        #expect(after.lastMove?.notation == "Qg1+")
        #expect(after.tally.timesInCheck(.black) == 1)
        #expect(after.tally.timesInCheck(.white) == 0)
        #expect(events.count == 2)
        #expect(events.last == .check(.black, from: [queen]))
    }

    @Test func aPinnedPieceStaysOnItsLine() {
        let position = Position(glinski, white: "Kf1 Nf3 Rg3", black: "Kl6 Rf8 Bk1")
        #expect(position.destinations(glinski, from: "f3") == [])
    }

    // MARK: - Endings

    @Test func checkmate() throws {
        let start = game(white: "Kg8 Qb1", black: "Kg10 Pa6")
        let mates = start.position.legalMoves().filter { move in
            let after = start.position.applying(move)
            return after.isInCheck && !after.hasLegalMove
        }
        let mate = try #require(mates.first)
        let (after, events) = try start.playing(mate)
        #expect(after.outcome == .checkmate(winner: .white))
        #expect(events.last == .ended(.checkmate(winner: .white)))
        #expect(after.lastMove?.notation.hasSuffix("#") == true)
        #expect(throws: Game.IllegalMove.self) { try after.playing("a6 a5") }
    }

    @Test func stalemateIsScoredForTheSideThatGaveIt() throws {
        let stalemated = Fixtures.v1Games.first { $0.status == "stalemate" }!
        let game = try Game(glinski, trusting: stalemated.moves)
        guard case .stalemate(let side) = try #require(game.outcome) else {
            Issue.record("expected stalemate"); return
        }
        #expect(side == game.sideToMove.opponent)
        #expect(glinski.score(of: side, for: .stalemate(by: side)) == 0.75)
        #expect(glinski.score(of: side.opponent, for: .stalemate(by: side)) == 0.25)
        #expect(Variant.bishopPawns.score(of: side, for: .stalemate(by: side)) == 0.5)
    }

    /// 1.x did not count the starting position, so this took a fourth visit.
    @Test func thirdRepetitionDrawsCountingTheStart() throws {
        let shuffle = ["g1 h1", "g10 h9", "h1 g1", "h9 g10"]
        var game = game(white: "Kg1 Pa1", black: "Kg10 Pa6")
        for move in shuffle + shuffle.dropLast() { game = try game.playing(move) }
        #expect(game.outcome == nil)
        game = try game.playing(shuffle[3])
        #expect(game.outcome == .repetition)
    }

    /// 1.x never drew a game while a king was in check.
    @Test func perpetualCheckIsADraw() throws {
        let cycle = ["c2 b2", "a3 a4", "b2 c2", "a4 a3"]
        var game = game(white: "Ka1 Qc2", black: "Ka3 Qa6 Rl1 Pb6")
        for move in cycle + cycle { game = try game.playing(move) }
        #expect(game.outcome == .repetition)
        #expect(game.tally.timesInCheck(.black) == 4)
    }

    @Test func fiftyQuietMovesEachIsADraw() throws {
        var random = SeededGenerator(seed: 5)
        var game = game(white: "Kg1 Rf1", black: "Kg10 Ra6")
        while game.outcome == nil {
            let quiet = game.position.legalMoves().filter { move in
                let after = game.position.applying(move)
                return game.position[move.to] == nil && after.hasLegalMove
                    && game.tally.occurrences(of: after) < 2
            }
            game = try game.playing(#require(quiet.randomElement(using: &random))).game
        }
        #expect(game.outcome == .quietMoveLimit)
        #expect(game.moves.count == 100)
    }

    @Test func aVariantWithoutAQuietMoveLimitPlaysOn() {
        #expect(Variant.bishopPawns.draws.quietMoveLimit == nil)
        #expect(Variant.glinski.draws.quietMoveLimit == 50)
    }

    // MARK: - Ended by its players

    @Test func aGameGivenUpIsWonByTheOtherSideAndTakesNoMoreMoves() throws {
        let game = try Game(glinski).playing("b1 b2")
        let (resigned, events) = try #require(game.ended(.resignation(winner: .white)))

        #expect(resigned.outcome == .resignation(winner: .white))
        #expect(events == [.ended(.resignation(winner: .white))])
        #expect(resigned.moves == game.moves, "the board is as it was left")
        #expect(glinski.winner(of: .resignation(winner: .white)) == .white)
        #expect(glinski.score(of: .white, for: .resignation(winner: .white)) == 1)
        #expect(glinski.score(of: .black, for: .resignation(winner: .white)) == 0)
        #expect(throws: Game.IllegalMove.self) { try resigned.playing("g10 h9") }
        // Nor one played on trust, as an opponent's is, which may go on past a draw by rule.
        #expect(throws: Game.IllegalMove.self) { try resigned.playing(trusting: glinski.move("g10 h9")) }
        #expect(resigned.ended(.agreement) == nil, "a game ends once")
    }

    @Test func aDrawAgreedIsAHalfEach() throws {
        let (drawn, events) = try #require(Game(glinski).ended(.agreement))

        #expect(drawn.outcome == .agreement)
        #expect(events == [.ended(.agreement)])
        #expect(glinski.winner(of: .agreement) == nil)
        #expect(glinski.score(of: .white, for: .agreement) == 0.5)
        #expect(glinski.score(of: .black, for: .agreement) == 0.5)
    }

    /// Mate, stalemate and the two draws by rule come from the moves alone.
    @Test func onlyThePlayersEndsAreTheirsToMake() {
        let game = Game(glinski)
        let onTheBoard: [Outcome] = [.checkmate(winner: .white), .stalemate(by: .black), .quietMoveLimit, .repetition]
        for outcome in onTheBoard {
            #expect(outcome.isOnTheBoard)
            #expect(game.ended(outcome) == nil)
        }
        #expect(!Outcome.resignation(winner: .black).isOnTheBoard)
        #expect(!Outcome.agreement.isOnTheBoard)
    }

    // MARK: - Variants

    @Test func everyVariantHasItsOwnPermanentName() {
        #expect(Set(Variant.all.map(\.id)).count == Variant.all.count)
        #expect(Variant.withID("glinski")?.id == "glinski")
        for variant in Variant.all {
            #expect(Game(variant).outcome == nil)
            #expect(Set(variant.pieces.map(\.letter)).count == variant.pieces.count)
            #expect(Set(variant.pieces.map(\.name)).count == variant.pieces.count)
        }
    }
}
