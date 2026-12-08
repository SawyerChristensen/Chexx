import HexChessCore
import Testing
@testable import HexChessUI

struct BoardInteractionTests {
    let game = Game(.glinski)
    let both: Set<Side> = [.white, .black]

    func cell(_ name: String) -> Cell { game.board.cell(named: name)! }
    func move(_ from: String, _ to: String) -> Move { Move(from: cell(from), to: cell(to)) }

    @Test func dragging() {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        #expect(touch.isHolding)
        #expect(touch.targets == [cell("f6")])
        #expect(touch.release(cell("f6")) == .move(move("f5", "f6")))
        #expect(touch == BoardInteraction())
    }

    @Test func tappingAPieceAndThenATile() {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        #expect(touch.release(cell("f5")) == .nothing)
        #expect(touch.selected == cell("f5"))

        touch.press(cell("f6"), in: game, movable: both)
        #expect(!touch.isHolding, "the piece stays put until the tap ends")
        #expect(touch.release(cell("f6")) == .move(move("f5", "f6")))
    }

    @Test func tappingASelectedPiecePutsItDown() {
        var touch = BoardInteraction()
        for _ in 1...2 {
            touch.press(cell("f5"), in: game, movable: both)
            _ = touch.release(cell("f5"))
        }
        #expect(touch.selected == nil)
    }

    @Test func aSelectedPieceCanStillBeDragged() {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        _ = touch.release(cell("f5"))
        touch.press(cell("f5"), in: game, movable: both)
        #expect(touch.isHolding)
        #expect(touch.release(cell("f6")) == .move(move("f5", "f6")))
    }

    @Test func tappingAnotherOfYourPiecesPicksThatUpInstead() {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        _ = touch.release(cell("f5"))
        touch.press(cell("g4"), in: game, movable: both)
        #expect(touch.release(cell("g4")) == .nothing)
        #expect(touch.selected == cell("g4"))
    }

    @Test(arguments: ["f7", "e4", nil])
    func anIllegalTileIsRefused(name: String?) {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        #expect(touch.release(name.map(cell)) == .refused)
        #expect(touch.selected == nil)
    }

    @Test func pressingOutsideTheBoardPutsThePieceDownQuietly() {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        _ = touch.release(cell("f5"))
        touch.press(nil, in: game, movable: both)
        #expect(touch.release(nil) == .nothing)
        #expect(touch.selected == nil)
    }

    @Test func onlyTheSideToMoveAndOnlyMovableSides() {
        for (name, movable) in [("f7", both), ("f5", [.black]), ("f5", []), ("f6", both)] as [(String, Set<Side>)] {
            var touch = BoardInteraction()
            touch.press(cell(name), in: game, movable: movable)
            #expect(touch == BoardInteraction(), "\(name)")
            #expect(touch.release(cell("f6")) == .nothing)
        }
    }

    @Test func nothingMovesAfterTheGame() throws {
        let game = try #require(randomGame(seed: 3, plies: 2000).last)
        try #require(game.outcome != nil)
        for cell in game.board.allCells {
            var touch = BoardInteraction()
            touch.press(cell, in: game, movable: both)
            #expect(touch.selected == nil)
        }
    }

    @Test func promotionOffersEachPieceAndLightsItsTileOnce() {
        let game = Game(.glinski, from: Position(.glinski, white: "Kg1 Pf10", black: "Kb4"))
        var touch = BoardInteraction()
        touch.press(cell("f10"), in: game, movable: both)
        #expect(touch.targets == [cell("f11")])
        guard case .promotion(let moves) = touch.release(cell("f11")) else {
            Issue.record("expected a choice")
            return
        }
        #expect(moves.map(\.promotion) == [.queen, .rook, .bishop, .knight])
    }

    /// The tiles a pawn would be promoted on, which have a star rather than a dot (`BoardTargets`):
    /// taking on the end of a file promotes too, though a tile whose piece would be taken keeps its
    /// ring.
    @Test func aPawnsPromotionTilesAreKnown() {
        let game = Game(.glinski, from: Position(.glinski, white: "Kg1 Pf10", black: "Kb4 Ng10"))
        var touch = BoardInteraction()
        touch.press(cell("f10"), in: game, movable: both)
        #expect(touch.promotions == [cell("f11"), cell("g10")])
        touch.press(cell("g1"), in: game, movable: both)
        #expect(touch.promotions.isEmpty, "a king is never promoted")
    }

    @Test func aTouchTakenAwayPutsThePieceBack() {
        var touch = BoardInteraction()
        touch.press(cell("f5"), in: game, movable: both)
        touch.cancel()
        #expect(touch == BoardInteraction())
    }
}
