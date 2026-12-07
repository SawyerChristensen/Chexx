import HexChessCore
import SwiftUI

/// A Live Activity's board: the game's position as a still picture, turned so that the player on
/// this device is at the bottom, and a king in check on red. `lastMoveArrow` can draw the last
/// move from tile to tile (at this size a lit tile is barely seen); it is off for now.
/// The system draws a Live Activity once per update, so nothing here moves or takes a touch.
public struct LiveGameBoard: View {
    let game: LiveGame

    @Environment(\.appTheme) private var theme

    public init(game: LiveGame) { self.game = game }

    public var body: some View {
        if let rules = game.rules {
            GeometryReader { geometry in
                let layout = BoardLayout(rules.board, fitting: geometry.size)
                drawing(of: rules, in: layout)
                    .frame(width: layout.size.width, height: layout.size.height)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .neverMirrored()
            .accessibilityHidden(true)
        }
    }

    private func drawing(of rules: Variant, in layout: BoardLayout) -> some View {
        let board = rules.board
        let pieceSize = layout.radius * BoardTheme.pieceScale
        return ZStack(alignment: .topLeading) {
            ForEach(theme.tiles.indices, id: \.self) { shade in
                let tiles = board.allCells.filter { board.shade(of: $0) == shade }
                let path = tilesPath(tiles, in: layout)
                // The stroke covers the hairline that smoothing leaves between two tiles.
                path.fill(theme.tiles[shade])
                path.stroke(theme.tiles[shade], lineWidth: 0.5)
            }
            if let check = game.check, check < board.cellCount {
                tilesPath([Cell(index: check)], in: layout).fill(BoardTheme.check.opacity(0.7))
            }
            ForEach(game.pieces(in: rules), id: \.cell) { placed in
                PieceImage(piece: placed.piece, variant: rules)
                    .frame(width: pieceSize, height: pieceSize)
                    .position(layout.center(of: placed.cell, seenFrom: game.side))
            }
            // The last move's arrow, off for now (Sawyer, December 2026): the line beside the
            // board says the move.
            // if let arrow = lastMoveArrow(on: board, in: layout) {
            //     arrow.fill(LiveGameStyle.arrow)
            //     arrow.stroke(.black.opacity(0.35), lineWidth: 0.5)
            // }
        }
    }

    /// From the middle of the tile the last move left to the middle of the one it reached, over
    /// the piece there.
    private func lastMoveArrow(on board: BoardShape, in layout: BoardLayout) -> Path? {
        guard game.lastMove.count == 2, game.lastMove.allSatisfy({ $0 < board.cellCount }) else { return nil }
        let from = layout.center(of: Cell(index: game.lastMove[0]), seenFrom: game.side)
        let to = layout.center(of: Cell(index: game.lastMove[1]), seenFrom: game.side)
        let length = hypot(to.x - from.x, to.y - from.y)
        guard length > 0 else { return nil }
        let along = CGVector(dx: (to.x - from.x) / length, dy: (to.y - from.y) / length)
        func point(_ start: CGPoint, ahead: CGFloat, aside: CGFloat) -> CGPoint {
            CGPoint(x: start.x + along.dx * ahead - along.dy * aside, y: start.y + along.dy * ahead + along.dx * aside)
        }
        let radius = layout.radius
        let shaft = radius * 0.27, head = radius * 0.72, headLength = min(radius * 1.15, length * 0.6)
        let neck = point(to, ahead: -headLength, aside: 0)
        var path = Path()
        path.addLines([
            point(from, ahead: 0, aside: shaft), point(neck, ahead: 0, aside: shaft),
            point(neck, ahead: 0, aside: head), to, point(neck, ahead: 0, aside: -head),
            point(neck, ahead: 0, aside: -shaft), point(from, ahead: 0, aside: -shaft),
        ])
        path.closeSubpath()
        return path
    }

    private func tilesPath(_ tiles: [Cell], in layout: BoardLayout) -> Path {
        var path = Path()
        for tile in tiles {
            path.addPath(Path(hexagon: layout.center(of: tile, seenFrom: game.side), radius: layout.radius))
        }
        return path
    }
}
