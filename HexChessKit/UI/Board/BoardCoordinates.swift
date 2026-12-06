import HexChessCore
import SwiftUI

/// The files' letters and the ranks' numbers, small, round the board's edge, as diagrams of
/// hexagonal chess print them: a file's letter outside the tile at its foot, a rank's number
/// outside its first tile. Outside the tiles, in the room the board's own shape leaves, because a
/// piece covers all of a hexagon but its two pointed corners.
///
/// They belong to the board's rim, as if printed on it: White sees the letters under the board and
/// the numbers up its left side, and Black, for whom the board is turned half way round, sees the
/// letters over it and the numbers down its right side. (Kept under and to the left for Black too,
/// the numbers of the far ranks and the letters would share one edge.) So they are drawn on the
/// board that turns (`BoardView.turnedBoard`) and go round with it, each kept upright all the way
/// as a piece is. A letter is past the board's own frame, by up to `overflow` radii, which
/// whatever holds the board leaves clear above and below it.
struct BoardCoordinates: View {
    let board: BoardShape
    let layout: BoardLayout
    /// How far the board is turned, so the labels can stay upright.
    let turn: Angle
    let reducesMotion: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    /// How far past the board's frame, above or below, the labels are drawn, in tile radii.
    static let overflow: CGFloat = 0.6

    var body: some View {
        ZStack {
            ForEach(Self.labels(on: board), id: \.text) { label in
                let center = layout.center(of: label.cell)
                Text(verbatim: label.text)
                    .fixedSize()
                    .rotationEffect(-turn)
                    // Keeps pace with the board, as a piece does.
                    .animation(reducesMotion ? nil : BoardTheme.turn, value: turn)
                    .position(
                        x: center.x + label.offset.x * layout.radius,
                        y: center.y + label.offset.y * layout.radius)
            }
        }
        .font(.system(size: layout.radius * 0.42, weight: .semibold, design: .serif))
        .foregroundStyle(theme.coordinates(in: colorScheme))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    struct Label: Equatable {
        let cell: Cell
        let text: String
        /// From the tile's centre to the label's, in tile radii, as White sees the board.
        let offset: CGPoint
    }

    /// Each file's letter outside the tile at its foot, and each rank's number outside its tile in
    /// the earliest file, placed as White sees the board.
    static func labels(on board: BoardShape) -> [Label] {
        var feet: [Int: Cell] = [:]
        var first: [Int: Cell] = [:]
        for cell in board.allCells {
            let file = board.file(of: cell), rank = board.rank(of: cell)
            if feet[file].map({ rank < board.rank(of: $0) }) ?? true { feet[file] = cell }
            if first[rank].map({ file < board.file(of: $0) }) ?? true { first[rank] = cell }
        }
        // A tile's neighbour up and to the left, and down and to the left.
        func hasNeighbour(_ cell: Cell, q: Int, r: Int) -> Bool {
            let tile = board.coordinate(of: cell)
            return board.cell(at: HexCoordinate(q: tile.q + q, r: tile.r + r)) != nil
        }
        let letters = feet.sorted { $0.key < $1.key }.map {
            // Under the tile's flat foot.
            Label(cell: $0.value, text: String(board.files[$0.key]), offset: CGPoint(x: 0, y: 1.16))
        }
        let numbers = first.sorted { $0.key < $1.key }.map { rank, cell in
            let above = hasNeighbour(cell, q: -1, r: 1), below = hasNeighbour(cell, q: -1, r: 0)
            // Beside the tile's pointed corner where the board's edge runs straight down past it;
            // otherwise beside whichever of its two left edges is the board's.
            let offset = !above && !below ? CGPoint(x: -1.32, y: 0)
                : !above ? CGPoint(x: -1.06, y: -0.6) : CGPoint(x: -1.06, y: 0.6)
            return Label(cell: cell, text: String(rank), offset: offset)
        }
        return letters + numbers
    }
}
