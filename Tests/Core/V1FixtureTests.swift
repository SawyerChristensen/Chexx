import HexChessCore
import HexChessTestSupport
import Testing

/// 200 games played and recorded by 1.x. These rules must tell the same story about each.
@Suite struct V1FixtureTests {
    let glinski = Variant.glinski

    @Test func thereAreEnoughGamesToMeanSomething() {
        #expect(Fixtures.v1Games.count == 200)
    }

    @Test(arguments: Fixtures.v1Games.indices)
    func agreesWith1x(index: Int) throws {
        let v1 = Fixtures.v1Games[index]
        let game = try Game(glinski, trusting: v1.moves)

        let letters = game.position.pieces.reduce(into: [Character](repeating: ".", count: 91)) { board, placed in
            let letter = glinski.pieces.first { $0.id == placed.piece.kind }!.letter
            board[placed.cell.index] = placed.piece.side == .white ? letter : Character(letter.lowercased())
        }
        #expect(String(letters) == v1.board)
        #expect((game.sideToMove == .white) == (v1.sideToMove == "white"))
        #expect(quietPliesBy1x(game) == v1.halfmoveClock)
        #expect(Side.allCases.map(game.tally.promotions(by:)) == v1.promotions)
        #expect(Side.allCases.map(game.tally.timesInCheck) == v1.timesInCheck)
        #expect(game.tally.visited.count == v1.visitedTiles)
        #expect(game.records.map(\.notation) == v1.notation)
        #expect(description(of: game) == v1.status)
    }

    /// 1.x forgot that promoting is a pawn move, so it did not restart the 50-move count.
    private func quietPliesBy1x(_ game: Game) -> Int {
        game.records.reversed().prefix { record in
            record.captured == nil && (record.piece.kind != .pawn || record.move.promotion != nil)
        }.count
    }

    private func description(of game: Game) -> String {
        switch game.outcome {
        case nil: game.position.isInCheck ? "check" : "ongoing"
        case .checkmate: "checkmate"
        case .stalemate: "stalemate"
        case .repetition: "threefold"
        case .quietMoveLimit: "fiftyMove"
        // 1.x has neither, and no game played on the board alone ends so.
        case .resignation, .agreement: "endedByThePlayers"
        }
    }
}
