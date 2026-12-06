import CoreGraphics
import HexChessCore
import Testing
@testable import HexChessUI

/// The letters and numbers round the board's rim.
@MainActor struct BoardCoordinatesTests {
    let board = Game(.glinski).board

    func cell(_ name: String) -> Cell { board.cell(named: name)! }

    @Test func everyFileHasItsLetterAtItsFootAndEveryRankItsNumberAtItsFirstTile() {
        let labels = BoardCoordinates.labels(on: board)
        let letters = labels.prefix(11), numbers = labels.suffix(11)

        #expect(labels.count == 22)
        #expect(letters.map(\.text) == "abcdefghikl".map { String($0) })
        #expect(letters.map(\.cell) == "abcdefghikl".map { cell("\($0)1") })
        #expect(numbers.map(\.text) == (1...11).map { String($0) })
        #expect(numbers.map(\.cell)
            == ["a1", "a2", "a3", "a4", "a5", "a6", "b7", "c8", "d9", "e10", "f11"].map(cell))
    }

    /// A piece covers its tile, so a label on one would be hidden: each is outside every tile.
    @Test func everyLabelIsOffTheTiles() {
        let layout = BoardLayout(board, fitting: CGSize(width: 400, height: 1000))
        for label in BoardCoordinates.labels(on: board) {
            let tile = layout.center(of: label.cell)
            let place = CGPoint(
                x: tile.x + label.offset.x * layout.radius, y: tile.y + label.offset.y * layout.radius)
            let nearest = board.allCells
                .map { layout.center(of: $0) }
                .map { hypot($0.x - place.x, $0.y - place.y) }
                .min() ?? 0
            #expect(nearest > layout.radius, "\(label.text) is on a tile")
            // And no further past the board's frame than what holds the board leaves clear.
            #expect(place.y < layout.size.height + layout.radius * BoardCoordinates.overflow)
        }
    }
}
