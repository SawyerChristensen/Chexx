import HexChessCore
import HexChessUI
import SwiftUI

/// Lays out a `BoardPage`'s four parts, in this order: what goes above the heading, the heading,
/// the board and the footer. The same four views in every arrangement, so that when the space
/// changes from one to another (a Mac window made wider than tall, an iPad turning, an iPhone Duo
/// folding) each glides to its new place instead of being built anew there (`BoardPage`).
///
/// Wide, the board is at the leading edge, as large as fits with no tile nearer than a tile's
/// radius to an edge of the space, leaving the column room enough, and the column is in the middle
/// of what it leaves: the other three parts one over the other, `spacing` apart, in the middle of
/// it. Partly folded (an iPhone Duo open like a book, or like a laptop), the board has the half
/// before the fold to itself, as large as fits there in the same way, and the column is in the
/// middle of the half after it: down the other page held like a book, under the board held like a
/// laptop. Nothing is on the fold.
///
/// Upright and flat, the heading is over the board and the footer under it, the board as large as
/// fits between them, with equal gaps between them and the edges of `safe`. What goes above the
/// heading takes no room of its own: it sits in the middle of the gap over the heading, which is
/// kept at least `gapOutside` tall for it, and the gap under the footer as tall again, so the
/// board stays centred.
///
/// A page that hugs its board (a game) is upright another way: the board is in the middle of the
/// screen, bars and all (Sawyer, December 2026), and the heading and the footer are against it, as
/// chess.com has a game's two players. What goes above the heading is a bar across the space, half
/// way between the top bar's buttons and what the heading shows. The footer has all the room from
/// the board down to the bottom of the space, to spread what it holds in (a game's step buttons,
/// half way between the player's bar and the tab bar).
///
/// The space may run on under the screen's edges where nothing is drawn there (`safe` is the part
/// clear of them): the board goes to within a radius of the screen's edge, and everything else
/// keeps clear of it.
nonisolated struct BoardPageLayout: Layout, Equatable {
    /// The board's frame and the column's, in the page's space, where they go side by side or
    /// either side of a fold. Nil where the space stands upright and does not fold.
    let beside: Beside?
    /// The part of the page's space clear of the screen's edges.
    let safe: CGRect
    /// Upright, the least gap over the heading and under the footer.
    let gapOutside: CGFloat
    /// Upright, the heading and the footer are against the board.
    let hugsBoard: Bool
    /// The middle of the whole screen up and down, bars included, in the page's space.
    let screenMidY: CGFloat
    /// How far past the board its files' letters reach, under it or over it, for each point of the
    /// board's width (`BoardView.roomForCoordinates`).
    private let lettersRoom: CGFloat

    nonisolated struct Beside: Equatable {
        let board: CGRect
        let column: CGRect
    }

    /// Between the parts in the column, and the least room between the column and the board or
    /// the space's edges. A part given as several views is a column of them this far apart.
    static let spacing: CGFloat = 16
    /// The column's width, enough for the note under a finished puzzle on one line.
    private static let columnWidth: CGFloat = 260
    /// Upright, the least gap between the board and the heading or the footer.
    private static let gapToBoard: CGFloat = 8
    /// Hugging the board, the least room over the bar across the space and under it, together.
    private static let leastRoundBar: CGFloat = 18
    /// Hugging the board, how far inside its frame what a heading or a footer shows begins: a
    /// `PlayerBar`'s king, and the capsule at its right. What goes half way between such a bar
    /// and one of the system's is placed by what is seen of the bar, not by its frame.
    private static let barInset: CGFloat = 8

    /// `band` is where the screen folds, if it does (`MenuFold.band(in:)`). `bars` is how far the
    /// screen goes on past the space, over it and under it: the system's bars.
    @MainActor init(
        size: CGSize, safe: CGRect, fold band: CGRect?, board shape: BoardShape, gapOutside: CGFloat,
        hugsBoard: Bool = false, bars: EdgeInsets = EdgeInsets()
    ) {
        self.beside = Self.beside(size: size, safe: safe, fold: band, board: shape)
        self.safe = safe
        self.gapOutside = gapOutside
        self.hugsBoard = hugsBoard
        screenMidY = (size.height + bars.bottom - bars.top) / 2
        lettersRoom = BoardView.roomForCoordinates(beside: shape, width: 1000) / 1000
    }

    /// The footer is in the column, or under the board.
    var arrangement: BoardPageArrangement { beside == nil ? .stacked : .column }

    @MainActor private static func beside(
        size: CGSize, safe: CGRect, fold band: CGRect?, board shape: BoardShape
    ) -> Beside? {
        let board: CGRect, rest: CGRect
        if let band, let fold = MenuFold(band: band, in: size) {
            let before: CGRect, after: CGRect
            if fold.isVertical {
                before = CGRect(x: 0, y: 0, width: band.minX, height: size.height)
                after = CGRect(x: band.maxX, y: 0, width: size.width - band.maxX, height: size.height)
            } else {
                before = CGRect(x: 0, y: 0, width: size.width, height: band.minY)
                after = CGRect(x: 0, y: band.maxY, width: size.width, height: size.height - band.maxY)
            }
            board = centered(BoardView.size(of: shape, clearOfEdgesIn: before.size), in: before)
            rest = after.intersection(safe)
        } else if size.width > size.height * 1.2 {
            let room = CGSize(width: size.width - columnWidth - 2 * spacing, height: size.height)
            let boardSize = BoardView.size(of: shape, clearOfEdgesIn: room)
            board = CGRect(origin: CGPoint(x: 0, y: (size.height - boardSize.height) / 2), size: boardSize)
            rest = CGRect(x: board.maxX, y: 0, width: size.width - board.maxX, height: size.height)
                .intersection(safe)
        } else {
            return nil
        }
        let column = centered(
            CGSize(width: min(columnWidth, rest.width - 2 * spacing), height: rest.height), in: rest)
        return Beside(board: board, column: column)
    }

    private static func centered(_ size: CGSize, in rect: CGRect) -> CGRect {
        let size = CGSize(width: max(0, size.width), height: max(0, size.height))
        return CGRect(
            x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
            width: size.width, height: size.height)
    }

    // MARK: - Layout

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let above = subviews[0], heading = subviews[1], board = subviews[2], footer = subviews[3]
        if let beside {
            // From the space's corner, so a fold lines up with the screen's.
            let frame = beside.board.offsetBy(dx: bounds.minX, dy: bounds.minY)
            board.place(at: frame.origin, proposal: ProposedViewSize(frame.size))
            placeInColumn(
                [above, heading, footer], beside.column.offsetBy(dx: bounds.minX, dy: bounds.minY))
        } else if hugsBoard {
            placeHugging(above: above, heading: heading, board: board, footer: footer, in: bounds)
        } else {
            placeStacked(above: above, heading: heading, board: board, footer: footer, in: bounds)
        }
    }

    /// The board in the middle of the screen, or as near it as what is over and under it leaves;
    /// the heading and the footer against it; `above` half way between the top of the space and
    /// what the heading shows; the footer given the room down to the bottom of the space.
    private func placeHugging(
        above: LayoutSubview, heading: LayoutSubview, board: LayoutSubview, footer: LayoutSubview,
        in bounds: CGRect
    ) {
        let area = CGRect(x: bounds.minX, y: bounds.minY + safe.minY, width: bounds.width, height: safe.height)
        let free = ProposedViewSize(width: area.width, height: nil)
        let barHeight = above.sizeThatFits(free).height
        let headingHeight = heading.sizeThatFits(free).height
        // The least the footer takes: it may be given more.
        let footerHeight = footer.sizeThatFits(free).height
        // Room for the board's files' letters, which are past its frame: under it for White and
        // over it for Black, so both, and the board keeps its place when it turns.
        let gap = max(Self.gapToBoard, area.width * lettersRoom)
        // The least there is over the board, and under it.
        let over = barHeight + Self.leastRoundBar + headingHeight + gap
        let under = gap + footerHeight + Self.gapToBoard
        let boardSize = board.sizeThatFits(ProposedViewSize(
            width: area.width, height: max(0, area.height - over - under)))
        let highest = area.minY + over
        let lowest = max(highest, area.maxY - under - boardSize.height)
        let boardTop = min(max(bounds.minY + screenMidY - boardSize.height / 2, highest), lowest)

        let headingTop = boardTop - gap - headingHeight
        above.place(
            at: CGPoint(x: area.midX, y: (area.minY + headingTop + Self.barInset - barHeight) / 2),
            anchor: .top, proposal: ProposedViewSize(width: area.width, height: barHeight))
        heading.place(
            at: CGPoint(x: area.midX, y: headingTop), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: headingHeight))
        board.place(at: CGPoint(x: area.midX, y: boardTop), anchor: .top, proposal: ProposedViewSize(boardSize))
        // Short of the bottom by as much as the footer's own bar is inside its frame, so that
        // what the footer puts in the middle of its spare room has as much to see over it as
        // under it.
        let footerTop = boardTop + boardSize.height + gap
        footer.place(
            at: CGPoint(x: area.midX, y: footerTop), anchor: .top,
            proposal: ProposedViewSize(
                width: area.width, height: max(footerHeight, area.maxY - footerTop - Self.barInset)))
    }

    /// One over the other, `spacing` apart, in the middle of `column`. A part with no height (no
    /// `above`) takes no spacing either.
    private func placeInColumn(_ parts: [LayoutSubview], _ column: CGRect) {
        let width = ProposedViewSize(width: column.width, height: nil)
        let heights = parts.map { $0.sizeThatFits(width).height }
        let shown = heights.filter { $0 > 0 }.count
        var y = column.midY - (heights.reduce(0, +) + CGFloat(max(shown - 1, 0)) * Self.spacing) / 2
        for (part, height) in zip(parts, heights) {
            part.place(
                at: CGPoint(x: column.midX, y: y), anchor: .top,
                proposal: ProposedViewSize(width: column.width, height: height))
            if height > 0 { y += height + Self.spacing }
        }
    }

    private func placeStacked(
        above: LayoutSubview, heading: LayoutSubview, board: LayoutSubview, footer: LayoutSubview,
        in bounds: CGRect
    ) {
        let area = CGRect(x: bounds.minX, y: bounds.minY + safe.minY, width: bounds.width, height: safe.height)
        let free = ProposedViewSize(width: area.width, height: nil)
        let headingHeight = heading.sizeThatFits(free).height
        let footerHeight = footer.sizeThatFits(free).height
        // Room for the board's files' letters, as when hugging it: both sides, so the board keeps
        // its place whichever side is at its foot, and whether or not they are shown.
        let leastInner = max(Self.gapToBoard, area.width * lettersRoom)
        let leastGaps = 2 * gapOutside + 2 * leastInner
        let boardSize = board.sizeThatFits(ProposedViewSize(
            width: area.width, height: max(0, area.height - headingHeight - footerHeight - leastGaps)))
        // Four equal gaps where the outer two can be at least `gapOutside` and the inner two room
        // for the letters; otherwise those are, and the others share what is left.
        let spare = max(0, area.height - headingHeight - boardSize.height - footerHeight)
        let inner = max((spare - 2 * max(spare / 4, gapOutside)) / 2, leastInner)
        let outer = max((spare - 2 * inner) / 2, gapOutside)

        let aboveHeight = above.sizeThatFits(free).height
        above.place(
            at: CGPoint(x: area.midX, y: area.minY + outer / 2), anchor: .center,
            proposal: ProposedViewSize(width: area.width, height: aboveHeight))
        var y = area.minY + outer
        heading.place(
            at: CGPoint(x: area.midX, y: y), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: headingHeight))
        y += headingHeight + inner
        board.place(at: CGPoint(x: area.midX, y: y), anchor: .top, proposal: ProposedViewSize(boardSize))
        y += boardSize.height + inner
        footer.place(
            at: CGPoint(x: area.midX, y: y), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: footerHeight))
    }
}
