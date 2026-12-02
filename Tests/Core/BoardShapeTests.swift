import HexChessCore
import Testing

@Suite struct BoardShapeTests {
    let board = Variant.glinski.board

    @Test func everyTileHasItsOwnName() {
        #expect(board.cellCount == 91)
        for cell in board.allCells {
            #expect(board.cell(named: board.name(of: cell)) == cell)
        }
        #expect(Set(board.allCells.map(board.name(of:))).count == 91)
    }

    /// Saved games store these numbers.
    @Test(arguments: [("a1", 0), ("a6", 5), ("b1", 6), ("f1", 40), ("f11", 50), ("g10", 60), ("l6", 90)])
    func cellNumbersArePermanent(name: String, index: Int) {
        #expect(board.cell(named: name)?.index == index)
    }

    @Test(arguments: ["", "g", "g0", "g11", "j1", "a7", "m1", "1g", "gg"])
    func namesOffTheBoardAreRefused(name: String) {
        #expect(board.cell(named: name) == nil)
    }

    @Test func neighboursHaveDifferentShades() {
        for cell in board.allCells {
            for step in HexVector.orthogonals {
                guard let next = board.cell(at: board.coordinate(of: cell) + step) else { continue }
                #expect(board.shade(of: cell) != board.shade(of: next))
            }
            for step in HexVector.diagonals {
                guard let next = board.cell(at: board.coordinate(of: cell) + step) else { continue }
                #expect(board.shade(of: cell) == board.shade(of: next))
            }
        }
    }

    @Test(arguments: [("g1", "upRight", "h1"), ("e4", "upRight", "f5"), ("g4", "upLeft", "f5"), ("f5", "downLeft", "e4")])
    func directionsAreTheSameOnBothHalves(from: String, direction: String, to: String) throws {
        let steps = ["upRight": HexVector.upRight, "upLeft": .upLeft, "downLeft": .downLeft]
        let cell = try #require(board.cell(named: from))
        #expect(board.cell(at: board.coordinate(of: cell) + steps[direction]!) == board.cell(named: to))
    }
}
