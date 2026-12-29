import HexChessCore
import SwiftUI

/// A part of a game's board, close up: the tile the last move left and the tile it reached, with
/// what is round them, filling whatever frame it is given. An iMessage bubble's picture, which is
/// too small for the whole board to say anything. Before the first move it shows the army of the
/// side looking.
///
/// A still picture that takes no touches. With `replaysLastMove`, the piece is shown where it
/// came from and slides to where it went a moment after the picture appears, as it does on the
/// board in a game.
public struct BoardCloseUp: View {
    private let game: Game
    /// The game one move back, for the replay.
    private let before: Game
    private let side: Side
    private let replaysLastMove: Bool
    private let lowMotion: Bool

    @State private var hasPlayed = false

    /// Before the first move, the page left under the board: the army is at its foot, which stood
    /// on an invitation's caption (Sawyer, December 2026).
    static let armyFootRoom: CGFloat = 8

    /// How long the board stands as it was before the last move is played. Messages makes a bubble
    /// before it is on screen, so part of this passes unseen (Sawyer, December 2026: after half a
    /// second the move started too soon, and a second and a half was longer than needed).
    static let replayDelay: Duration = .seconds(1)

    /// - Parameters:
    ///   - side: The side at the bottom: whoever is looking.
    ///   - replaysLastMove: Whether the last move is played a moment after this appears.
    ///   - lowMotion: As well as the system's own setting.
    public init(game: Game, side: Side, replaysLastMove: Bool = false, lowMotion: Bool = false) {
        self.game = game
        self.side = side
        self.replaysLastMove = replaysLastMove && game.lastMove != nil
        self.lowMotion = lowMotion
        // Every move in it was already played once to make `game`.
        before = (try? Game(game.variant, trusting: Array(game.moves.dropLast()))) ?? game
    }

    public var body: some View {
        GeometryReader { space in
            // Framed on the move as it ends, so the picture keeps still while the piece slides.
            let framing = BoardFraming(
                game.board, seenFrom: side, showing: focus, keeping: game.lastMove?.move.to,
                footRoom: game.lastMove == nil ? Self.armyFootRoom : 0, in: space.size)
            BoardView(
                game: replaysLastMove && !hasPlayed ? before : game, orientation: side, movable: [],
                showsLegalMoves: false, lowMotion: lowMotion, speech: .nothing, onMove: { _ in }
            )
            .frame(width: framing.boardSize.width, height: framing.boardSize.height)
            .position(
                x: framing.origin.x + framing.boardSize.width / 2,
                y: framing.origin.y + framing.boardSize.height / 2)
        }
        // The framing is measured from the left, as the board is drawn: in Arabic and Hebrew
        // `position` measured it from the right, and the picture showed another part of the board.
        .neverMirrored()
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard replaysLastMove, !hasPlayed else { return }
            do { try await Task.sleep(for: Self.replayDelay) } catch { return }
            hasPlayed = true
        }
    }

    /// The tiles the picture must show: the last move's two, or before it the army of `side`.
    private var focus: [Cell] {
        if let move = game.lastMove?.move { return [move.from, move.to] }
        return game.placedPieces.filter { $0.piece.side == side }.map(\.cell)
    }
}

/// Where a whole board is put so that some of its tiles fill a frame: drawn at `boardSize`, its
/// top left corner at `origin` from the frame's. Most of the board is then outside the frame.
///
/// As close as shows every tile asked for with room round it, but never so close that a tile and
/// its neighbours are all there is, and never so far that the pieces are too small to tell apart.
/// Tiles too far apart for that are not all shown: `primary` is, with as much of the way to the
/// others as fits. And the frame is kept on the board, so that a move at its edge does not fill
/// half the picture with nothing.
struct BoardFraming: Equatable {
    let boardSize: CGSize
    let origin: CGPoint

    /// How many tiles, one over the other, fill the frame's height at the closest and the farthest.
    static let closest: CGFloat = 3.4
    static let farthest: CGFloat = 5.6
    /// Kept clear round the middle of a tile that is shown, in tile radii: the tile, and half of
    /// the next.
    static let room: CGFloat = 1.6

    /// - Parameter footRoom: How far under the board's foot the frame goes, in points, when it is
    ///   held to the board there.
    init(
        _ board: BoardShape, seenFrom side: Side, showing cells: [Cell], keeping primary: Cell?,
        footRoom: CGFloat = 0, in frame: CGSize
    ) {
        // The board a thousand points wide, to measure on.
        let unit = BoardLayout(board, fitting: CGSize(width: 1000, height: CGFloat.greatestFiniteMagnitude))
        guard frame.width > 0, frame.height > 0, unit.radius > 0, !cells.isEmpty else {
            // Nothing to look at: the whole board, in the middle.
            let whole = BoardLayout(board, fitting: frame).size
            boardSize = whole
            origin = CGPoint(x: (frame.width - whole.width) / 2, y: (frame.height - whole.height) / 2)
            return
        }

        let points = cells.map { unit.center(of: $0, seenFrom: side) }
        let room = Self.room * unit.radius
        let left = points.map(\.x).min()! - room, right = points.map(\.x).max()! + room
        let top = points.map(\.y).min()! - room, bottom = points.map(\.y).max()! + room

        let tileHeight = unit.radius * CGFloat(3).squareRoot()
        let closest = frame.height / (Self.closest * tileHeight)
        let farthest = frame.height / (Self.farthest * tileHeight)
        let fitting = min(frame.width / (right - left), frame.height / (bottom - top))
        let scale = min(closest, max(farthest, fitting))

        // Half of what the frame shows, measured on the unit board.
        let halfWidth = frame.width / scale / 2, halfHeight = frame.height / scale / 2
        var middle = CGPoint(x: (left + right) / 2, y: (top + bottom) / 2)
        if let primary {
            let kept = unit.center(of: primary, seenFrom: side)
            let acrossSlack = max(0, halfWidth - room), downSlack = max(0, halfHeight - room)
            middle.x = min(max(middle.x, kept.x - acrossSlack), kept.x + acrossSlack)
            middle.y = min(max(middle.y, kept.y - downSlack), kept.y + downSlack)
        }
        // On the board, but for `footRoom` under it: a frame wider or taller than the board has it
        // in the middle.
        middle.x = unit.size.width <= 2 * halfWidth
            ? unit.size.width / 2 : min(max(middle.x, halfWidth), unit.size.width - halfWidth)
        middle.y = unit.size.height <= 2 * halfHeight
            ? unit.size.height / 2
            : min(max(middle.y, halfHeight), unit.size.height + footRoom / scale - halfHeight)

        boardSize = CGSize(width: unit.size.width * scale, height: unit.size.height * scale)
        origin = CGPoint(x: frame.width / 2 - middle.x * scale, y: frame.height / 2 - middle.y * scale)
    }

    /// Where the middle of a tile is in the frame.
    func center(of cell: Cell, on board: BoardShape, seenFrom side: Side) -> CGPoint {
        let drawn = BoardLayout(board, fitting: boardSize).center(of: cell, seenFrom: side)
        return CGPoint(x: origin.x + drawn.x, y: origin.y + drawn.y)
    }
}
