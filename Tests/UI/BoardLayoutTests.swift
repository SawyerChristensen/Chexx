import CoreGraphics
import HexChessCore
import Testing
@testable import HexChessUI

struct BoardLayoutTests {
    let board = Variant.glinski.board
    let layout = BoardLayout(Variant.glinski.board, fitting: CGSize(width: 340, height: 900))

    @Test func fillsTheSpaceWithoutOverflowing() {
        // Eleven files: 17 tile radii wide, and eleven tiles tall.
        #expect(abs(layout.radius - 20) < 0.001)
        #expect(abs(layout.size.width - 340) < 0.001)
        #expect(abs(layout.size.height - 220 * 3.0.squareRoot()) < 0.001)

        let wide = BoardLayout(board, fitting: CGSize(width: 2000, height: 100))
        #expect(abs(wide.size.height - 100) < 0.001)
    }

    @Test func noSpaceIsNotANegativeBoard() {
        #expect(BoardLayout(board, fitting: .zero).radius == 0)
    }

    @Test func everyTileIsFoundAtItsCentreAndNearItsEdges() {
        for cell in board.allCells {
            let center = layout.center(of: cell)
            #expect(layout.cell(at: center) == cell)
            for corner in layout.hexagon(at: cell) {
                let inside = CGPoint(
                    x: center.x + (corner.x - center.x) * 0.99, y: center.y + (corner.y - center.y) * 0.99)
                #expect(layout.cell(at: inside) == cell)
            }
        }
    }

    @Test func farOutsideTheBoardIsNoTile() {
        #expect(layout.cell(at: .zero) == nil)
        #expect(layout.cell(at: CGPoint(x: 170, y: -20)) == nil)
    }

    @Test func neighboursTouch() throws {
        let f6 = try #require(board.cell(named: "f6"))
        let width = layout.radius * 3.0.squareRoot()
        for name in ["f7", "g6", "g5", "f5", "e5", "e6"] {
            let other = layout.center(of: try #require(board.cell(named: name)))
            let center = layout.center(of: f6)
            #expect(abs(hypot(other.x - center.x, other.y - center.y) - width) < 0.001, "\(name)")
        }
    }

    @Test func whiteIsAtTheBottomUnlessTurned() throws {
        let f1 = try #require(board.cell(named: "f1"))
        let f11 = try #require(board.cell(named: "f11"))
        #expect(layout.center(of: f1).y > layout.center(of: f11).y)
        #expect(layout.center(of: f1, seenFrom: .black).y < layout.center(of: f11, seenFrom: .black).y)

        let f6 = try #require(board.cell(named: "f6"))
        let center = layout.center(of: f6)
        let turned = layout.center(of: f6, seenFrom: .black)
        #expect(hypot(center.x - turned.x, center.y - turned.y) < 0.001)
    }
}
