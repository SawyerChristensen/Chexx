import HexChessCore
import HexChessUI
import SwiftUI

/// Where a `BoardPage` puts the board, and the column of everything else (the heading and what
/// goes with it), where they go side by side or either side of a fold. Where the space stands
/// upright and nothing folds there is none: the heading goes over the board and the rest under it
/// (`BoardPage`).
///
/// Wide, the board is at the leading edge, as large as fits with no tile nearer than a tile's
/// radius to an edge of the space, leaving the column room enough, and the column is in the middle
/// of what it leaves. Partly folded (an iPhone Duo open like a book, or like a laptop), the board
/// has the half before the fold to itself, as large as fits there in the same way, and the column
/// is in the middle of the half after it: down the other page held like a book, under the board
/// held like a laptop. Nothing is on the fold.
///
/// The space may run on under the screen's edges where nothing is drawn there (`safe` is the part
/// clear of them): the board goes to within a radius of the screen's edge, and the column keeps
/// clear of it.
struct BoardPageLayout: Equatable {
    /// The board's frame, at the size it is drawn, in the page's space.
    let board: CGRect
    /// The column's frame, in the page's space.
    let column: CGRect

    /// The column's width, enough for the note under a finished puzzle on one line, and the least
    /// room between it and the board or the space's edges.
    private static let columnWidth: CGFloat = 260
    private static let gap: CGFloat = 16

    /// Nil where the space of `size` stands upright and does not fold. `band` is where its screen
    /// folds, if it does (`MenuFold.band(in:)`).
    init?(size: CGSize, safe: CGRect, fold band: CGRect?, board shape: BoardShape) {
        if let band, let fold = MenuFold(band: band, in: size) {
            let before: CGRect, after: CGRect
            if fold.isVertical {
                before = CGRect(x: 0, y: 0, width: band.minX, height: size.height)
                after = CGRect(x: band.maxX, y: 0, width: size.width - band.maxX, height: size.height)
            } else {
                before = CGRect(x: 0, y: 0, width: size.width, height: band.minY)
                after = CGRect(x: 0, y: band.maxY, width: size.width, height: size.height - band.maxY)
            }
            board = Self.centered(BoardView.size(of: shape, clearOfEdgesIn: before.size), in: before)
            let rest = after.intersection(safe)
            column = Self.centered(
                CGSize(width: min(Self.columnWidth, rest.width - 2 * Self.gap), height: rest.height),
                in: rest)
        } else if size.width > size.height * 1.2 {
            let room = CGSize(width: size.width - Self.columnWidth - 2 * Self.gap, height: size.height)
            let boardSize = BoardView.size(of: shape, clearOfEdgesIn: room)
            board = CGRect(origin: CGPoint(x: 0, y: (size.height - boardSize.height) / 2), size: boardSize)
            let rest = CGRect(x: board.maxX, y: 0, width: size.width - board.maxX, height: size.height)
                .intersection(safe)
            column = Self.centered(
                CGSize(width: min(Self.columnWidth, rest.width - 2 * Self.gap), height: rest.height),
                in: rest)
        } else {
            return nil
        }
    }

    private static func centered(_ size: CGSize, in rect: CGRect) -> CGRect {
        let size = CGSize(width: max(0, size.width), height: max(0, size.height))
        return CGRect(
            x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
            width: size.width, height: size.height)
    }
}

extension View {
    /// Puts this at `frame`, in the space of the stack it is in.
    func placed(at frame: CGRect) -> some View {
        self.frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
    }
}
