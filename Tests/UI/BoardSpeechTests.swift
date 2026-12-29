import HexChessCore
import Testing
@testable import HexChessUI

/// What VoiceOver hears of a game: the move just played, and each tile as it stands. Read in
/// English, the language the tests run in.
@MainActor struct BoardSpeechTests {
    /// Plays moves given by the names of their tiles.
    private func game(_ moves: [(String, String)], from start: Game = Game(.glinski)) throws -> Game {
        try moves.reduce(start) { game, move in
            let from = try #require(game.board.cell(named: move.0)), to = try #require(game.board.cell(named: move.1))
            return try game.playing(Move(from: from, to: to)).game
        }
    }

    private func status(_ game: Game, pickedUp name: String? = nil, showsLegalMoves: Bool = true) throws -> BoardStatus {
        var interaction = BoardInteraction()
        if let name {
            let cell = try #require(game.board.cell(named: name))
            interaction.press(cell, in: game, movable: [.white, .black])
            _ = interaction.release(cell)
        }
        return BoardStatus(
            game: game, movable: [.white, .black], interaction: interaction, showsLegalMoves: showsLegalMoves,
            showsLastMove: true)
    }

    private func cell(_ name: String, in game: Game) throws -> Cell {
        try #require(game.board.cell(named: name))
    }

    // MARK: - The move just played

    @Test func aMoveIsSaidWithWhoMadeIt() throws {
        #expect(Game(.glinski).spokenLastMove == nil)
        #expect(try game([("e4", "e5")]).spokenLastMove == "White, Pawn to e5")
        #expect(try game([("e4", "e5"), ("e7", "e6")]).spokenLastMove == "Black, Pawn to e6")
    }

    /// Whatever the move, it names its mover, and says check when there is one.
    @Test func everyMoveOfARandomGameIsSaid() throws {
        for game in randomGame(seed: 7, plies: 200) where game.lastMove != nil {
            let said = try #require(game.spokenLastMove)
            #expect(said.hasPrefix(game.lastMove?.piece.side == .white ? "White, " : "Black, "))
            #expect(said.contains("Check!") == (game.outcome == nil && game.position.isInCheck))
            #expect(said.contains("Checkmate") == (game.lastMove?.isCheckmate == true))
        }
    }

    @Test func thingsAreSaidOneSentenceAfterAnother() {
        #expect(Speech.sentences("Pawn to e6", nil, "", "Your turn") == "Pawn to e6. Your turn")
        #expect(Speech.sentences(nil, "") == "")
    }

    // MARK: - The tiles

    @Test func theTilesAreReadRankByRankFromTheFarSide() {
        let board = Variant.glinski.board
        let white = board.readingOrder(seenFrom: .white)
        #expect(white.count == 91)
        #expect(Set(white).count == 91)
        #expect(white.first.map(board.name(of:)) == "f11")
        #expect(white.last.map(board.name(of:)) == "l1")
        #expect(board.readingOrder(seenFrom: .black) == white.reversed())
        // Black's pawns, one after another.
        let seventh = white.filter { board.rank(of: $0) == 7 }.map(board.name(of:))
        #expect(seventh.prefix(4) == ["b7", "c7", "d7", "e7"])
    }

    @Test func aPieceSaysItsTileItsSideAndItsKind() throws {
        let start = Game(.glinski)
        #expect(BoardAccessibility.label(for: try cell("f5", in: start), in: start) == "f5, White, Pawn")
        #expect(BoardAccessibility.label(for: try cell("f6", in: start), in: start) == "f6")
        #expect(BoardAccessibility.inputLabels(for: try cell("f5", in: start), in: start)
            == ["f5", "Pawn f5", "f5 Pawn"])
        #expect(BoardAccessibility.inputLabels(for: try cell("f6", in: start), in: start) == ["f6"])
    }

    /// Until a piece is picked up only the side to move's own pieces do anything; then its tiles do.
    @Test func onlyTilesATouchDoesSomethingOnAreOffered() throws {
        let start = Game(.glinski)
        let idle = try status(start)
        #expect(start.board.allCells.filter(idle.isActive).count == 18)
        #expect(!idle.isActive(try cell("e7", in: start)), "Black's, on White's turn")
        #expect(idle.words(for: try cell("e5", in: start)) == "")

        let picked = try status(start, pickedUp: "e4")
        #expect(picked.isActive(try cell("e5", in: start)))
        #expect(!picked.isActive(try cell("a1", in: start)))
        #expect(picked.words(for: try cell("e5", in: start)) == "Can move here")
    }

    /// With Show Legal Moves off nobody is told where a piece may go, and any tile might be it.
    @Test func withLegalMovesHiddenNoTileGivesThemAway() throws {
        let start = Game(.glinski)
        let picked = try status(start, pickedUp: "e4", showsLegalMoves: false)
        #expect(picked.targets.isEmpty)
        #expect(picked.words(for: try cell("e5", in: start)) == "")
        #expect(picked.isActive(try cell("e5", in: start)))
        #expect(picked.isActive(try cell("a1", in: start)))
    }

    @Test func theLastMovesTileAndTheKingInCheckAreSaid() throws {
        let moved = try game([("e4", "e5")])
        #expect(try status(moved).words(for: try cell("e5", in: moved)) == "Latest move")
        let checked = try #require((1...20).lazy.flatMap { randomGame(seed: $0, plies: 200) }.first {
            $0.outcome == nil && $0.position.isInCheck
        })
        let king = try #require(checked.position.royalCell(of: checked.sideToMove))
        #expect(try status(checked).words(for: king).contains("Check!"))
    }
}
