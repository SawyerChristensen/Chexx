import HexChessCore
import SwiftUI

/// Where a game goes in the window Messages gives it at full height: the board, the two players'
/// bars, the moves and the row of buttons. A pure function of the window, so that every window an
/// iPhone, an iPhone Duo and an iPad give can be tested (`TableLayoutTests`).
///
/// The board is as large as the window lets it be. What is round it is never narrower for a small
/// board: as wide as the board alone, on an iPhone Duo "Your turn" was cut to "Your t…".
public struct TableLayout: Equatable {
    public enum Form: Equatable, Sendable {
        /// The name and the gear, the moves in a bar, the opponent, the board, the player, and the
        /// buttons, one under another: an iPhone's, and an iPhone Duo's open and upright.
        case stacked
        /// The same closer together, the moves in the name's place beside the gear: a window short
        /// for its width, where the height is what keeps the board small. An iPhone Duo closed, half
        /// folded like a book, or open with the app come up as a small window over the conversation.
        case tight
        /// The board, and beside it a panel with the players, the moves listed between them, and the
        /// buttons, as the app's own games have on an iPhone Duo: a window wider than tall. An iPhone
        /// Duo open, or closed and held sideways.
        case beside
    }

    /// The row at the window's top, which the table is laid out under.
    public struct TopRow: Equatable, Sendable {
        public let height: CGFloat
        /// How far down its middle is.
        public let middle: CGFloat
        /// The name, as wide as it is drawn.
        public let nameWidth: CGFloat
        /// Whether the name stands in the middle; else it starts at the leading edge.
        public let centersName: Bool
        /// In from the trailing edge, the room the gear takes.
        public let gearRoom: CGFloat

        public init(height: CGFloat, middle: CGFloat, nameWidth: CGFloat, centersName: Bool, gearRoom: CGFloat) {
            self.height = height
            self.middle = middle
            self.nameWidth = nameWidth
            self.centersName = centersName
            self.gearRoom = gearRoom
        }
    }

    public let form: Form
    /// The board's frame, which keeps a tile's radius clear at its sides itself.
    public let board: CGRect
    public let opponentBar: CGRect
    public let playerBar: CGRect
    /// How far in from their edges the bars and the row of buttons keep what is in them.
    public let barInset: CGFloat
    /// The moves: a bar, or beside the board a list.
    public let moves: CGRect
    /// The flag and the step buttons.
    public let controls: CGRect
    /// The middle of the name; nil where the moves have its place, or there is no room for it.
    public let name: CGPoint?

    /// In from the edges, as what is in a player's bar and in the row of buttons is.
    public static let margin: CGFloat = 16
    /// The widest a board gets.
    private static let widestBoard: CGFloat = 640
    /// The least a player's bar and the row of buttons are, in a window that wide.
    private static let leastBar: CGFloat = 360
    /// The panel beside a board, and between the board's frame and it.
    private static let narrowestPanel: CGFloat = 240
    private static let widestPanel: CGFloat = 320
    private static let panelGap: CGFloat = 4

    /// - Parameters:
    ///   - shape: The board.
    ///   - showsCoordinates: Whether room is kept over and under the board for the letters.
    @MainActor
    public init(in window: TableWindow, board shape: BoardShape, showsCoordinates: Bool, topRow: TopRow) {
        let measure = Measure(shape, showsCoordinates: showsCoordinates)
        form = Self.form(for: window)
        switch form {
        case .stacked, .tight:
            let rows = form == .tight ? Rows.tight : Rows.stacked
            (board, opponentBar, playerBar) = Self.stack(rows, in: window, measure: measure, topRow: topRow)
            barInset = Self.margin
            controls = CGRect(
                x: playerBar.minX, y: playerBar.maxY + rows.controlsGap,
                width: playerBar.width, height: MoveSteps.height)
            let clear = window.clear
            if form == .tight {
                let start = opponentBar.minX + Self.margin
                moves = CGRect(
                    x: start, y: topRow.middle - MoveHistoryStrip.height / 2,
                    width: max(0, clear.end - topRow.gearRoom - 8 - start), height: MoveHistoryStrip.height)
                name = nil
            } else {
                // Half way between what is drawn: the name ends about 14 points under the row's
                // middle; the opponent's name starts about 5 under the top of its bar.
                let over = topRow.middle + 14, under = opponentBar.minY + 5
                moves = CGRect(
                    x: opponentBar.minX + Self.margin, y: (over + under - MoveHistoryStrip.height) / 2,
                    width: max(0, opponentBar.width - 2 * Self.margin), height: MoveHistoryStrip.height)
                name = Self.name(in: clear, topRow: topRow)
            }

        case .beside:
            let (board, panel) = Self.pair(in: window, measure: measure, topRow: topRow)
            self.board = board
            let bar = Rows.tight.barHeight, gap: CGFloat = 8
            barInset = 0
            opponentBar = CGRect(x: panel.minX, y: panel.minY, width: panel.width, height: bar)
            playerBar = CGRect(x: panel.minX, y: panel.maxY - bar, width: panel.width, height: bar)
            controls = CGRect(
                x: panel.minX, y: playerBar.minY - gap - MoveSteps.height,
                width: panel.width, height: MoveSteps.height)
            moves = CGRect(
                x: panel.minX, y: opponentBar.maxY + gap, width: panel.width,
                height: max(0, controls.minY - opponentBar.maxY - 2 * gap))
            // Over the board and the panel where they start under the top row; else over the panel,
            // if it fits there beside the gear.
            if board.minY >= topRow.height {
                name = Self.name(in: window.clear, topRow: topRow)
            } else {
                let room = TableWindow.Span(start: panel.minX, end: window.clear.end - topRow.gearRoom)
                name = topRow.nameWidth <= room.width ? CGPoint(x: room.middle, y: topRow.middle) : nil
            }
        }
    }

    private static func form(for window: TableWindow) -> Form {
        // A window about to grow out of the keyboard's place: the table is laid out as Messages
        // says it will, a frame before the window is taller, and the window is wider than tall then
        // on every phone.
        if window.wholeHeight < window.screenHeight * 0.55, !window.isSmall { return .stacked }
        if window.clear.width > window.size.height { return .beside }
        // Every other phone's window is taller for its width, the shortest 1.6 times it.
        return window.size.height < 640 && window.wholeHeight < window.size.width * 1.55 ? .tight : .stacked
    }

    private static func name(in clear: TableWindow.Span, topRow: TopRow) -> CGPoint {
        CGPoint(
            x: topRow.centersName ? clear.middle : clear.start + margin + topRow.nameWidth / 2, y: topRow.middle)
    }

    // MARK: - One under another

    /// How tall the rows round a board are.
    private struct Rows {
        /// From the window's top to the opponent's bar, at the least; the first of it, the top row,
        /// is not shared out when there is room to spare.
        let top: CGFloat
        let leastUnderTop: CGFloat
        let barHeight: CGFloat
        /// Between a bar and the board's letters.
        let gap: CGFloat
        /// Between the player's bar and the buttons, and under them.
        let controlsGap: CGFloat
        let foot: CGFloat
        /// Left over at the foot in a window whose height keeps the board small.
        let slack: CGFloat

        static let stacked = Rows(
            top: 52, leastUnderTop: 44, barHeight: 52, gap: 6, controlsGap: 10, foot: 8, slack: 8)
        static let tight = Rows(
            top: 48, leastUnderTop: 0, barHeight: 46, gap: 3, controlsGap: 6, foot: 0, slack: 0)

        @MainActor var footer: CGFloat { controlsGap + MoveSteps.height + foot }
    }

    /// The board and the two bars, the board in the middle of the window where it is clear of what
    /// the system has at its side.
    @MainActor
    private static func stack(
        _ rows: Rows, in window: TableWindow, measure: Measure, topRow: TopRow
    ) -> (board: CGRect, opponent: CGRect, player: CGRect) {
        let around = rows.top + rows.leastUnderTop + 2 * (rows.barHeight + rows.gap) + rows.footer + rows.slack
        let room = max(0, window.size.height - around)

        func place(_ width: CGFloat, in lane: TableWindow.Span) -> (board: CGRect, top: CGFloat) {
            let height = measure.height(of: width)
            let beside = rows.barHeight + rows.gap + measure.letters(beside: width)
            // In the middle of what is under the top row, down to the foot of the screen: under
            // the window is the safe area, which is as empty. And far enough under that row for
            // the moves.
            let spare = max(0, window.size.height - rows.top - height - 2 * beside - rows.footer)
            let top = rows.top + max(rows.leastUnderTop, min(spare, (spare + window.insets.bottom) / 2))
            return (CGRect(x: lane.middle - width / 2, y: top + beside, width: width, height: height), top)
        }
        // A window with no room for a table is one in the keyboard's place about to grow. The board
        // is then as wide as the window, as at full height: laid out at no size, it drew that
        // frame's pieces with no tiles under them (Sawyer, December 2026).
        func widest(in lane: TableWindow.Span) -> CGFloat {
            min(lane.width, room > 0 ? measure.width(within: room) : lane.width, widestBoard)
        }

        var width = widest(in: window.clear)
        var placed = place(width, in: window.clear)
        // Down the window's middle, as wide as leaves the system's column alone, if that is wider or
        // the board is clear of it anyway.
        if window.columnDepth < .infinity {
            for wider in stride(from: widest(in: window.whole), through: width, by: -2) {
                let whole = place(wider, in: window.whole)
                if measure.shift(whole.board, clearOf: window) == 0 {
                    (width, placed) = (wider, whole)
                    break
                }
            }
        }
        let (board, top) = placed
        let lane = window.whole
        func bar(y: CGFloat) -> CGRect {
            let free = window.span(from: y)
            let wide = max(width, min(lane.width, leastBar))
            let start = max(free.start, board.midX - wide / 2), end = min(free.end, board.midX + wide / 2)
            return CGRect(x: start, y: y, width: max(0, end - start), height: rows.barHeight)
        }
        return (
            board, bar(y: top),
            bar(y: board.maxY + measure.letters(beside: width) + rows.gap))
    }

    // MARK: - Side by side

    /// The board, as large as leaves the panel its least width, and the panel, level with its top
    /// and its foot. What room is left over is shared equally before the board, between the two and
    /// after the panel, as the app does.
    @MainActor
    private static func pair(in window: TableWindow, measure: Measure, topRow: TopRow) -> (CGRect, CGRect) {
        let height = window.size.height
        let beside = panelGap + margin

        func place(_ width: CGFloat, at x: CGFloat) -> CGRect {
            let tall = measure.height(of: width), letters = measure.letters(beside: width)
            // Under the top row where it fits there, and there in the middle, as an upright board is;
            // else in the middle of the window.
            let spare = height - topRow.height - tall - 2 * letters
            let y = spare >= 0
                ? topRow.height + min(spare, (spare + window.insets.bottom) / 2) + letters : (height - tall) / 2
            return CGRect(x: x, y: y, width: width, height: tall)
        }

        let tallest = min(measure.width(within: height), widestBoard)
        // Every width down to the one clear of the system's column, and at each the board only as far
        // over as it must be to leave that alone.
        var lane = window.clear
        var width = max(0, min(tallest, lane.width - narrowestPanel - beside))
        var shift: CGFloat = 0
        if window.columnDepth < .infinity {
            let whole = window.whole
            for wider in stride(from: min(tallest, whole.width - narrowestPanel - beside), through: width, by: -2) {
                let over = measure.shift(place(wider, at: whole.start), clearOf: window)
                if over <= whole.width - wider - narrowestPanel - beside {
                    (lane, width, shift) = (whole, wider, over)
                    break
                }
            }
        }
        let left = lane.width - shift - width - beside
        let panelWidth = max(0, min(widestPanel, left))
        let gap = (left - panelWidth) / 3
        let board = place(width, at: lane.start + shift + gap)
        // Under the gear, and under the system's column where the panel is beside that.
        let top = max(board.minY, topRow.height + 2, lane == window.whole && window.columnDepth < .infinity
            && board.maxX + panelGap + gap + panelWidth > window.clear.end ? window.columnDepth : 0)
        let foot = min(height, max(board.maxY, top + leastPanelHeight))
        return (
            board,
            CGRect(x: board.maxX + panelGap + gap, y: top, width: panelWidth, height: max(0, foot - top)))
    }

    /// The two bars, the row of buttons and a few moves.
    private static let leastPanelHeight: CGFloat = 260
}

/// What a board of a shape takes, at any width.
private struct Measure {
    let shape: BoardShape
    /// Height over width.
    private let aspect: CGFloat
    /// The room the letters take over the board, and under it, for each point of its width.
    private let lettersPerWidth: CGFloat

    @MainActor
    init(_ shape: BoardShape, showsCoordinates: Bool) {
        self.shape = shape
        let size = BoardView.size(of: shape, clearOfEdgesIn: CGSize(width: 1000, height: 100_000))
        aspect = size.width > 0 ? size.height / size.width : 1
        lettersPerWidth = showsCoordinates ? BoardView.roomForCoordinates(beside: shape, width: 1000) / 1000 : 0
    }

    func height(of width: CGFloat) -> CGFloat { width * aspect }
    func letters(beside width: CGFloat) -> CGFloat { width * lettersPerWidth }

    /// The widest board that is no taller than `height` with its own letters over and under it. The
    /// letters of a board as wide as the window were kept room for whatever the board came to, which
    /// left the height of a row empty on an iPhone Duo.
    func width(within height: CGFloat) -> CGFloat { height / (aspect + 2 * lettersPerWidth) }

    /// How far across toward the middle of the window `board` must go to leave alone what the system
    /// has at the window's side; nothing if it does already.
    ///
    /// The board is a hexagon standing on a corner, so its upper edges run down to its sides at 30°,
    /// and the camera and the clock are beside it in the window's corner.
    @MainActor
    func shift(_ board: CGRect, clearOf window: TableWindow) -> CGFloat {
        let slope = Angle.degrees(30)
        let reach = BoardView.reach(of: shape, width: board.width, toward: slope)
        let gap = letters(beside: board.width) + 2
        func shift(from side: CGFloat, inset: CGFloat) -> CGFloat {
            guard inset > 0, side > 0, board.minY < window.columnDepth else { return 0 }
            let beyond = (board.width / 2 - side) * sin(slope.radians)
                + (board.midY - window.columnDepth) * cos(slope.radians) - reach
            return max(0, gap - beyond) / sin(slope.radians)
        }
        // How far each side of the board is into that side's inset.
        return max(
            shift(from: window.clear.start - board.minX, inset: window.insets.leading),
            shift(from: board.maxX - window.clear.end, inset: window.insets.trailing))
    }
}
