import HexChessCore
import HexChessTestSupport
import Testing

@Suite struct PawnTests {
    let glinski = Variant.glinski

    func game(white: String, black: String, toMove side: Side = .white) -> Game {
        Game(glinski, from: Position(glinski, white: white, black: black, sideToMove: side))
    }

    // MARK: - Pushes

    @Test func pushesOneOrTwoFromItsStart() {
        #expect(Position(glinski).destinations(glinski, from: "e4") == ["e5", "e6"])
        #expect(Position(glinski).destinations(glinski, from: "f5") == ["f6"])
    }

    @Test func cannotJumpOnAPush() {
        let position = Position(glinski, white: "Ka1 Pe4", black: "Kl6 Ne5")
        #expect(position.destinations(glinski, from: "e4") == [])
    }

    /// Official rules. 1.x did not allow this.
    @Test func pushesTwoAfterCapturingOntoAnotherPawnsStart() throws {
        let game = try game(white: "Ka1 Pe4", black: "Kl6 Nf5").playing("e4 f5", "l6 l5")
        #expect(game.position.destinations(glinski, from: "f5") == ["f6", "f7"])
    }

    // MARK: - En passant

    @Test func capturesEnPassant() throws {
        let game = try game(white: "Ka1 Pf5", black: "Kl6 Pg6").playing("f5 f7")
        #expect(game.position.destinations(glinski, from: "g6") == ["f6", "g5"])

        let record = try #require(try game.playing("g6 f6").lastMove)
        #expect(record.isEnPassant)
        #expect(record.captured == Piece(.white, .pawn))
        #expect(record.capturedOn == glinski.board.cell(named: "f7"))
        #expect(record.notation == "gxf6")
    }

    @Test func enPassantLastsOneTurn() throws {
        let game = try game(white: "Ka1 Pf5", black: "Kl6 Pg6").playing("f5 f7", "l6 l5", "a1 a2")
        #expect(game.position.destinations(glinski, from: "g6") == ["g5"])
    }

    /// In 1.x, answering a double push with another kept the first pawn capturable for ever.
    @Test func enPassantExpiresAfterTwoDoublePushes() throws {
        let game = try game(white: "Ka1 Pf5", black: "Kl6 Pg6 Pb7")
            .playing("f5 f7", "b7 b5", "a1 a2")
        #expect(game.position.destinations(glinski, from: "g6") == ["g5"])
    }

    @Test func aSinglePushCannotBeTakenEnPassant() throws {
        let game = try game(white: "Ka1 Pf6", black: "Kl6 Pg6").playing("f6 f7")
        #expect(game.position.destinations(glinski, from: "g6") == ["g5"])
    }

    @Test func onlyPawnsCaptureEnPassant() throws {
        let game = try game(white: "Ka1 Pf5", black: "Kl6 Rg5").playing("f5 f7", "g5 f6")
        #expect(game.lastMove?.captured == nil)
    }

    /// Both pawns leave the rook's line at once, which uncovers a check on i4.
    @Test func cannotCaptureEnPassantIntoCheck() throws {
        let free = try game(white: "Ka1 Pf5", black: "Ki4 Pg6").playing("f5 f7")
        #expect(free.position.destinations(glinski, from: "g6") == ["f6", "g5"])
        let pinned = try game(white: "Ka1 Rd7 Pf5", black: "Ki4 Pg6").playing("f5 f7")
        #expect(pinned.position.destinations(glinski, from: "g6") == ["g5"])
    }

    // MARK: - Promotion

    @Test func promotesAtTheEndOfItsFile() throws {
        let position = Position(glinski, white: "Ka1 Pg9", black: "Ka6")
        let moves = position.legalMoves(from: glinski.board.cell(named: "g9")!)
        #expect(moves.map(\.promotion) == [.queen, .rook, .bishop, .knight])

        let game = try Game(glinski, from: position).playing("g9 g10 rook")
        #expect(game.position[glinski.board.cell(named: "g10")!] == Piece(.white, .rook))
        #expect(game.lastMove?.piece.kind == .pawn)
        #expect(game.lastMove?.notation == "g10=R")
        #expect(game.tally.promotions(by: .white) == 1)
        #expect(game.tally.promotions(by: .black) == 0)
    }

    @Test func aPromotionMustNameAPiece() {
        let game = game(white: "Ka1 Pg9", black: "Ka6")
        #expect(throws: Game.IllegalMove.self) { try game.playing("g9 g10") }
        #expect(throws: Game.IllegalMove.self) { try game.playing("g9 g10 king") }
        #expect(throws: Game.IllegalMove.self) { try game.playing("a1 a2 queen") }
    }

    @Test func blackPromotesAtTheBottom() throws {
        let game = try game(white: "Kl6", black: "Ka6 Pd2", toMove: .black).playing("d2 d1 queen")
        #expect(game.position[glinski.board.cell(named: "d1")!] == Piece(.black, .queen))
    }

    // MARK: - The board's edge

    /// 1.x looked for a pawn to take en passant on the tile before or after the one a pawn landed
    /// on, and crashed when a pawn took a piece on the first or last tile of an edge file (the
    /// Organizer's most common crash, 1.1 to 1.3.3). Played here, and on trust, as a move from
    /// a 1.x opponent comes.
    @Test func capturesOntoTheEndsOfTheEdgeFiles() throws {
        let white = game(white: "Kf1 Pb1 Pk1", black: "Kf11 Na1 Nl1")
        let black = game(white: "Kf1 Na6 Nl6", black: "Kf11 Pb7 Pk7", toMove: .black)
        let captures = [(white, "b1 a1"), (white, "k1 l1"), (black, "b7 a6"), (black, "k7 l6")]
        for (start, text) in captures {
            let move = glinski.move(text)
            let side = start.position.sideToMove
            for game in [try start.playing(text), try start.playing(trusting: move).game] {
                #expect(game.position[move.to] == Piece(side, .pawn), "\(text)")
                #expect(game.lastMove?.captured == Piece(side.opponent, .knight), "\(text)")
                #expect(game.lastMove?.isEnPassant == false, "\(text)")
            }
        }
    }
}

/// Saved 1.x games may contain moves these rules would refuse.
@Suite struct TrustedReplayTests {
    let glinski = Variant.glinski
    var lateCapture: [Move] {
        ["b1 b2", "f7 f6", "e4 e6", "b7 b5", "c2 c3", "f6 e5"].map(glinski.move)
    }

    @Test func aLateEnPassantCaptureIsReplayedAs1xPlayedIt() throws {
        _ = try Game(glinski, replaying: Array(lateCapture.dropLast()))
        #expect(throws: Game.IllegalMove.self) { try Game(glinski, replaying: lateCapture) }
        let game = try Game(glinski, trusting: lateCapture)
        #expect(game.lastMove?.capturedOn == glinski.board.cell(named: "e6"))
        #expect(game.position[glinski.board.cell(named: "e6")!] == nil)
        #expect(game.position.hash == game.position.hashFromScratch)
    }

    @Test func movesFromNowhereAreRefused() {
        #expect(throws: Game.IllegalMove.self) { try Game(glinski, trusting: [glinski.move("f6 f7")]) }
        #expect(throws: Game.IllegalMove.self) { try Game(glinski, trusting: [glinski.move("b7 b6")]) }
        #expect(throws: Game.IllegalMove.self) { try Game(glinski).playing(trusting: glinski.move("b7 b6")) }
    }

    /// How an online game takes a move from a player on 1.x.
    @Test func oneTrustedMoveIsPlayedAsAWholeTrustedGameIs() throws {
        let before = try Game(glinski, replaying: Array(lateCapture.dropLast()))
        let (after, events) = try before.playing(trusting: lateCapture.last!)
        let whole = try Game(glinski, trusting: lateCapture)
        #expect(after.records == whole.records)
        #expect(after.position == whole.position)
        #expect(events.first == .moved(whole.lastMove!))
    }

    @Test func aLegalMovePlayedOnTrustGivesTheSameEvents() throws {
        let start = try Game(glinski, replaying: Array(lateCapture.dropLast()))
        let move = glinski.move("b5 b4")
        let trusted = try start.playing(trusting: move)
        let checked = try start.playing(move)
        #expect(trusted.events == checked.events)
        #expect(trusted.game.position == checked.game.position)
    }
}
