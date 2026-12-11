import HexChessCore
import HexChessUI
import SwiftUI

/// Lays out a `BoardPage`'s five parts, in this order: what goes above the heading, the heading,
/// the board, the footer and what goes below the footer. The same five views in every
/// arrangement, so that when the space changes from one to another (a Mac window made wider than
/// tall, an iPad turning, an iPhone Duo folding) each glides to its new place instead of being
/// built anew there (`BoardPage`). `above` and `below` are each other's mirror in every
/// arrangement: what is said of one is said of the other, the other way up.
///
/// Wide, the board is at the leading edge, as large as fits with no tile nearer than a tile's
/// radius to an edge of the space, leaving the column room enough, and the column is in the middle
/// of what it leaves: the other four parts one over the other, `spacing` apart, in the middle of
/// it. Partly folded (an iPhone Duo open like a book, or like a laptop), the board has the half
/// before the fold to itself, as large as fits there in the same way, and the column is in the
/// middle of the half after it: down the other page held like a book, under the board held like a
/// laptop. Nothing is on the fold.
///
/// A page that hugs its board (a game) is beside it another way, as a desktop chess app is: a
/// panel beside the board as tall as it. The heading is at the top of the panel, level with the top
/// of the board, the footer at its foot, level with the board's, `below` over the footer, and
/// `above` under the heading fills the room between (`placeInPanel`). Where the room allows a panel
/// a size larger than a phone's (a Mac window, an iPad on its side), the room to spare is shared
/// equally before the board, between the two and after the panel (Sawyer, December 2026: centred
/// together, they looked glued in the middle of the window). Where it does not (an iPhone Duo
/// open, flat or like a book), the board is as large as it was beside the column, and the panel,
/// at the column's sizes, is where the column was, as tall as the board is when the screen is flat
/// (`narrowPanel`; Sawyer, December 2026: in the column, the players' bars stood together in its
/// middle). Partly folded like a laptop, with the
/// column under the board, a game keeps the column.
/// On the Mac, a page that does not hug its board (a puzzle) keeps the column, its room shared so
/// too: its board, at the window's side, looked glued to it (`spread`).
///
/// Upright and flat, the heading is over the board and the footer under it, the board as large as
/// fits between them, with equal gaps between them and the edges of `safe`. `above` and `below`
/// take no room of their own: they sit in the middle of the gap over the heading and of the gap
/// under the footer, which are kept at least `gapOutside` tall for them, so the board stays
/// centred.
///
/// A page that hugs its board (a game) is upright another way: the board is in the middle of the
/// screen, bars and all (Sawyer, December 2026), and the heading and the footer are against it, as
/// chess.com has a game's two players. `above` is a bar across the space, half way between the top
/// bar's buttons and what the heading shows, and `below` half way between what the footer shows and
/// the tab bar (a game's moves, and its step buttons).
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
    /// How large the board is drawn in a room, which the Mac's panel works out again once its bars
    /// are measured (`placeSubviews`).
    private let boardFit: BoardFit

    /// How large a board is drawn in a room, worked out off the main actor: in proportion to the
    /// room's width or its height, whichever leaves it smaller, as `BoardView.size(of:clearOfEdgesIn:)`.
    nonisolated struct BoardFit: Equatable {
        /// The board's size for each point of the room's width, where that is what limits it.
        private let perWidth: CGSize
        /// Over its width for each point of the room's height, where that is what limits it.
        private let widthPerHeight: CGFloat

        @MainActor init(_ shape: BoardShape) {
            let probe: CGFloat = 1000, far = CGFloat.greatestFiniteMagnitude
            let wide = BoardView.size(of: shape, clearOfEdgesIn: CGSize(width: probe, height: far))
            let tall = BoardView.size(of: shape, clearOfEdgesIn: CGSize(width: far, height: probe))
            perWidth = CGSize(width: wide.width / probe, height: wide.height / probe)
            widthPerHeight = tall.width / probe
        }

        func size(in room: CGSize) -> CGSize {
            guard perWidth.width > 0 else { return .zero }
            let width = max(0, min(room.width, room.height * widthPerHeight / perWidth.width))
            return CGSize(width: perWidth.width * width, height: perWidth.height * width)
        }
    }

    /// The page's parts, in the order `BoardPage` gives them.
    private nonisolated struct Parts {
        let above, heading, board, footer, below: LayoutSubview

        init?(_ subviews: Subviews) {
            guard subviews.count == 5 else { return nil }
            above = subviews[0]
            heading = subviews[1]
            board = subviews[2]
            footer = subviews[3]
            below = subviews[4]
        }
    }

    nonisolated struct Beside: Equatable {
        let board: CGRect
        let column: CGRect
        /// The column, or a game's panel, as tall as the board (`BoardPageArrangement.panel`,
        /// `narrowPanel`).
        var arrangement = BoardPageArrangement.column
    }

    /// Between the parts in the column, and the least room between the column and the board or
    /// the space's edges. A part given as several views is a column of them this far apart.
    static let spacing: CGFloat = 16
    /// The column's width, enough for the note under a finished puzzle on one line.
    private static let columnWidth: CGFloat = 260
    /// Upright, the least gap between the board and the heading or the footer.
    private static let gapToBoard: CGFloat = 8
    /// The narrowest and the widest a game's panel a size larger than a phone's gets, and the least
    /// room before the board, between the board's frame and the panel, and after the panel.
    private static let narrowestPanel: CGFloat = 300
    private static let widestPanel: CGFloat = 340
    private static let panelGap: CGFloat = 24
    /// Hugging the board, the least room over a bar across the space (`above` or `below`) and
    /// under it, together.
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
        boardFit = BoardFit(shape)
        self.beside = Self.beside(size: size, safe: safe, fold: band, fit: boardFit, hugsBoard: hugsBoard)
        self.safe = safe
        self.gapOutside = gapOutside
        self.hugsBoard = hugsBoard
        screenMidY = (size.height + bars.bottom - bars.top) / 2
        lettersRoom = BoardView.roomForCoordinates(beside: shape, width: 1000) / 1000
    }

    /// The footer is in the column, under the board, or at the foot of a game's panel.
    var arrangement: BoardPageArrangement { beside?.arrangement ?? .stacked }

    private static func beside(
        size: CGSize, safe: CGRect, fold band: CGRect?, fit: BoardFit, hugsBoard: Bool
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
            board = centered(fit.size(in: before.size), in: before)
            rest = after.intersection(safe)
            // Side by side, a game's panel; under a board held like a laptop, the column.
            if hugsBoard, fold.isVertical { return narrowPanel(beside: board, in: rest, size: size, fit: fit) }
        } else if size.width > size.height * 1.2 {
            #if os(macOS)
            return spread(size: size, safe: safe, fit: fit, isPanel: hugsBoard)
            #else
            // A game's panel a size larger than a phone's where the board, as large as the
            // space's height lets it be, leaves room for it and the gaps round it (an iPad on its
            // side); else the narrow one.
            let tallest = fit.size(in: CGSize(width: .greatestFiniteMagnitude, height: size.height))
            if hugsBoard, size.width - tallest.width - 3 * panelGap >= narrowestPanel {
                return spread(size: size, safe: safe, fit: fit, isPanel: true)
            }
            let room = CGSize(width: size.width - columnWidth - 2 * spacing, height: size.height)
            let boardSize = fit.size(in: room)
            board = CGRect(origin: CGPoint(x: 0, y: (size.height - boardSize.height) / 2), size: boardSize)
            rest = CGRect(x: board.maxX, y: 0, width: size.width - board.maxX, height: size.height)
                .intersection(safe)
            if hugsBoard { return narrowPanel(beside: board, in: rest, size: size, fit: fit) }
            #endif
        } else {
            return nil
        }
        let column = centered(
            CGSize(width: min(columnWidth, rest.width - 2 * spacing), height: rest.height), in: rest)
        return Beside(board: board, column: column)
    }

    /// A game's panel where the room beside the board is narrow: in the middle of the room beside
    /// it, as wide as that leaves, and as tall as the board is when the screen is flat, level with
    /// its top and foot then. Folded like a book, the board has the half before the fold and is
    /// smaller, and the panel keeps its height and only grows wider, into the half after it
    /// (Sawyer, December 2026: level with the board, it shrank as the screen folded).
    private static func narrowPanel(beside board: CGRect, in rest: CGRect, size: CGSize, fit: BoardFit) -> Beside {
        let flat = fit.size(in: CGSize(width: .greatestFiniteMagnitude, height: size.height))
        let width = max(0, min(widestPanel, rest.width - 2 * spacing))
        let top = max((size.height - flat.height) / 2, rest.minY)
        let bottom = min((size.height + flat.height) / 2, rest.maxY)
        let panel = CGRect(x: rest.midX - width / 2, y: top, width: width, height: max(0, bottom - top))
        return Beside(board: board, column: panel, arrangement: .narrowPanel)
    }

    /// The board as large as fits with the narrowest column beside it, and the column: a game's
    /// panel, as tall as the board's frame (from the top of its top tile to the foot of its bottom
    /// one) and as wide as the room left allows, or, on the Mac, the puzzle's column, the window's
    /// height.
    /// What room is left over is shared equally before the board, between the two and after the
    /// column, so that neither is against the window's side.
    ///
    /// The panel is never narrower than its bars `need` (their ideal width): as the window
    /// narrows, the panel's room to spare goes first and then the board shrinks, and a name is cut
    /// short only past half the window (Sawyer, December 2026: the CPU's name was cut short
    /// before the board shrank at all).
    private static func spread(
        size: CGSize, safe: CGRect, fit: BoardFit, isPanel: Bool, need: CGFloat = 0
    ) -> Beside {
        let gaps = 3 * panelGap
        let narrowest = isPanel
            ? min(max(narrowestPanel, need.rounded(.up)), max(narrowestPanel, (size.width - gaps) / 2))
            : columnWidth
        let widest = isPanel ? max(widestPanel, narrowest) : columnWidth
        let boardSize = fit.size(in: CGSize(width: size.width - narrowest - gaps, height: size.height))
        let width = min(widest, max(narrowest, size.width - boardSize.width - gaps))
        let gap = max(0, size.width - boardSize.width - width) / 3
        let board = CGRect(
            x: gap, y: (size.height - boardSize.height) / 2,
            width: boardSize.width, height: boardSize.height)
        let column = isPanel
            ? CGRect(x: board.maxX + gap, y: board.minY, width: width, height: board.height)
            : CGRect(x: board.maxX + gap, y: 0, width: width, height: size.height)
        return Beside(board: board, column: column.intersection(safe), arrangement: isPanel ? .panel : .column)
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
        guard let parts = Parts(subviews) else { return }
        if var beside {
            if beside.arrangement == .panel {
                // As wide as what is in it needs, which only it can say.
                let need = [parts.heading, parts.footer, parts.below]
                    .map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
                beside = Self.spread(
                    size: bounds.size, safe: safe, fit: boardFit, isPanel: true, need: need)
            }
            // From the space's corner, so a fold lines up with the screen's.
            let frame = beside.board.offsetBy(dx: bounds.minX, dy: bounds.minY)
            parts.board.place(at: frame.origin, proposal: ProposedViewSize(frame.size))
            let column = beside.column.offsetBy(dx: bounds.minX, dy: bounds.minY)
            if beside.arrangement.isPanel {
                placeInPanel(parts, column)
            } else {
                placeInColumn([parts.above, parts.heading, parts.footer, parts.below], column)
            }
        } else if hugsBoard {
            placeHugging(parts, in: bounds)
        } else {
            placeStacked(parts, in: bounds)
        }
    }

    /// The board in the middle of the screen, or as near it as what is over and under it leaves;
    /// the heading and the footer against it; `above` half way between the top of the space and
    /// what the heading shows, and `below` half way between what the footer shows and the bottom.
    private func placeHugging(_ parts: Parts, in bounds: CGRect) {
        let area = CGRect(x: bounds.minX, y: bounds.minY + safe.minY, width: bounds.width, height: safe.height)
        let free = ProposedViewSize(width: area.width, height: nil)
        let aboveHeight = parts.above.sizeThatFits(free).height
        let headingHeight = parts.heading.sizeThatFits(free).height
        let footerHeight = parts.footer.sizeThatFits(free).height
        let belowHeight = parts.below.sizeThatFits(free).height
        // Room for the board's files' letters, which are past its frame: under it for White and
        // over it for Black, so both, and the board keeps its place when it turns.
        let gap = max(Self.gapToBoard, area.width * lettersRoom)
        // The least there is over the board, and under it.
        let over = aboveHeight + Self.leastRoundBar + headingHeight + gap
        let under = gap + footerHeight + Self.leastRoundBar + belowHeight
        let boardSize = parts.board.sizeThatFits(ProposedViewSize(
            width: area.width, height: max(0, area.height - over - under)))
        let highest = area.minY + over
        let lowest = max(highest, area.maxY - under - boardSize.height)
        let boardTop = min(max(bounds.minY + screenMidY - boardSize.height / 2, highest), lowest)

        let headingTop = boardTop - gap - headingHeight
        let footerTop = boardTop + boardSize.height + gap
        // What a bar shows is `barInset` inside its frame, so that is what the bars across the
        // space are half way to.
        parts.above.place(
            at: CGPoint(x: area.midX, y: (area.minY + headingTop + Self.barInset) / 2), anchor: .center,
            proposal: ProposedViewSize(width: area.width, height: aboveHeight))
        parts.heading.place(
            at: CGPoint(x: area.midX, y: headingTop), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: headingHeight))
        parts.board.place(
            at: CGPoint(x: area.midX, y: boardTop), anchor: .top, proposal: ProposedViewSize(boardSize))
        parts.footer.place(
            at: CGPoint(x: area.midX, y: footerTop), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: footerHeight))
        parts.below.place(
            at: CGPoint(x: area.midX, y: (footerTop + footerHeight - Self.barInset + area.maxY) / 2),
            anchor: .center, proposal: ProposedViewSize(width: area.width, height: belowHeight))
    }

    /// One over the other, `spacing` apart, in the middle of `column`. A part with no height (no
    /// `above` or `below`) takes no spacing either.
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

    /// The heading at the top of a game's panel and the footer at its foot, `below` over the
    /// footer, and `above` in the room between, `spacing` from each, from the top: as tall as the
    /// room, or as it needs (the moves, which take more of it as they come).
    private func placeInPanel(_ parts: Parts, _ panel: CGRect) {
        let width = ProposedViewSize(width: panel.width, height: nil)
        let headingHeight = parts.heading.sizeThatFits(width).height
        let footerHeight = parts.footer.sizeThatFits(width).height
        let belowHeight = parts.below.sizeThatFits(width).height
        parts.heading.place(
            at: panel.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: panel.width, height: headingHeight))
        parts.footer.place(
            at: CGPoint(x: panel.minX, y: panel.maxY), anchor: .bottomLeading,
            proposal: ProposedViewSize(width: panel.width, height: footerHeight))
        var bottom = panel.maxY - footerHeight - Self.spacing
        parts.below.place(
            at: CGPoint(x: panel.minX, y: bottom), anchor: .bottomLeading,
            proposal: ProposedViewSize(width: panel.width, height: belowHeight))
        if belowHeight > 0 { bottom -= belowHeight + Self.spacing }
        let top = panel.minY + headingHeight + Self.spacing
        parts.above.place(
            at: CGPoint(x: panel.minX, y: top), anchor: .topLeading,
            proposal: ProposedViewSize(width: panel.width, height: max(0, bottom - top)))
    }

    private func placeStacked(_ parts: Parts, in bounds: CGRect) {
        let area = CGRect(x: bounds.minX, y: bounds.minY + safe.minY, width: bounds.width, height: safe.height)
        let free = ProposedViewSize(width: area.width, height: nil)
        let headingHeight = parts.heading.sizeThatFits(free).height
        let footerHeight = parts.footer.sizeThatFits(free).height
        // Room for the board's files' letters, as when hugging it: both sides, so the board keeps
        // its place whichever side is at its foot, and whether or not they are shown.
        let leastInner = max(Self.gapToBoard, area.width * lettersRoom)
        let leastGaps = 2 * gapOutside + 2 * leastInner
        let boardSize = parts.board.sizeThatFits(ProposedViewSize(
            width: area.width, height: max(0, area.height - headingHeight - footerHeight - leastGaps)))
        // Four equal gaps where the outer two can be at least `gapOutside` and the inner two room
        // for the letters; otherwise those are, and the others share what is left.
        let spare = max(0, area.height - headingHeight - boardSize.height - footerHeight)
        let inner = max((spare - 2 * max(spare / 4, gapOutside)) / 2, leastInner)
        let outer = max((spare - 2 * inner) / 2, gapOutside)

        parts.above.place(
            at: CGPoint(x: area.midX, y: area.minY + outer / 2), anchor: .center,
            proposal: ProposedViewSize(width: area.width, height: parts.above.sizeThatFits(free).height))
        var y = area.minY + outer
        parts.heading.place(
            at: CGPoint(x: area.midX, y: y), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: headingHeight))
        y += headingHeight + inner
        parts.board.place(at: CGPoint(x: area.midX, y: y), anchor: .top, proposal: ProposedViewSize(boardSize))
        y += boardSize.height + inner
        parts.footer.place(
            at: CGPoint(x: area.midX, y: y), anchor: .top,
            proposal: ProposedViewSize(width: area.width, height: footerHeight))
        y += footerHeight
        parts.below.place(
            at: CGPoint(x: area.midX, y: y + outer / 2), anchor: .center,
            proposal: ProposedViewSize(width: area.width, height: parts.below.sizeThatFits(free).height))
    }
}
