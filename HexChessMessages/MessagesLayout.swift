import HexChessCore
import HexChessUI
import SwiftUI

/// Where everything in the iMessage app's window goes. One board is drawn in all three
/// arrangements, so going from one to another is the board gliding and what is round it fading.
struct MessagesLayout: Equatable {
    enum Arrangement: Equatable {
        /// In the keyboard's place: the board large and tilted, running off the bottom left
        /// corner, the menu at the right.
        case menuCompact
        /// At full height with no game: the name over the menu, the board running off the bottom.
        case menuExpanded
        /// At full height with a game: the name and the gear at the top, as in the keyboard's
        /// place, the moves in a bar under them, the board in the middle, a player's bar over and
        /// under it, and under the player's the flag and the step buttons.
        case table
    }

    let arrangement: Arrangement
    /// The window less its safe area, which everything but the board keeps inside.
    let size: CGSize

    let boardSize: CGSize
    /// The board's middle. In the menus it is near or past the window's bottom edge.
    let boardCenter: CGPoint
    let boardAngle: Angle

    /// How far down the name starts.
    let titleTop: CGFloat
    /// The menu's buttons and what goes with them, which stand in the middle of this.
    let menu: CGRect
    /// In the keyboard's place, the middle of the line that says the other person is to move: in
    /// the middle of the window from side to side, not over the menu's button, and a little over
    /// that button (Sawyer, December 2026).
    let waitingLine: CGPoint
    /// The middles of the two players' bars, the opponent's and the player's own. Only at a table.
    let opponentBarY: CGFloat
    let playerBarY: CGFloat
    /// As wide as the board.
    let barWidth: CGFloat
    /// The game's moves, under the name and the gear: half way between their row and the
    /// opponent's bar, and in from the edges as far as the bars are (Sawyer, December 2026). Only
    /// at a table.
    let strip: CGRect
    /// The row under the player's bar: the flag and the step buttons. Only at a table.
    let controls: CGRect

    /// How far the board leans over in the keyboard's place.
    static let tilt = Angle.degrees(14)

    /// How far across the middle of a tilted board goes, its middle `down` from the top, for its
    /// upper right edge to run just clear of `point`.
    ///
    /// The board is a hexagon standing on a corner, so that edge runs down to the right at 30°,
    /// and the tilt makes it steeper.
    private static func middle(ofBoard width: CGFloat, down: CGFloat, clearOf point: CGPoint) -> CGFloat {
        let slope = Angle.degrees(30) + tilt
        // Straight out of that edge: up and to the right.
        let out = CGVector(dx: sin(slope.radians), dy: -cos(slope.radians))
        // From the board's middle to that edge, less what the view keeps clear round its tiles,
        // and a gap.
        let reach = width * 0.455 + 10
        return point.x - (reach - (point.y - down) * out.dy) / out.dx
    }

    /// The row at the top: the gear, and but for the menu at full height the small name.
    static let topBar: CGFloat = 52
    /// How far down the middle of that row is: the gear and the small name are level on it.
    static let rowMiddle: CGFloat = 26.5
    /// Where the small name starts, for its middle to be the row's.
    private static let smallTitleTop = rowMiddle - MessagesTitle.smallHeight / 2
    static let barHeight: CGFloat = 52
    /// The least between the top row and the opponent's bar: the moves' bar, and a little over
    /// and under it.
    private static let movesRoom = MoveHistoryStrip.height + 8
    /// In from the edges, as what is in a player's bar and in the row of buttons is.
    private static let movesMargin: CGFloat = 16
    /// Between the player's bar and the row under it, and under that row.
    private static let controlsGap: CGFloat = 10
    private static let controlsMargin: CGFloat = 8
    /// At full height, the name down to the foot of the tallest menu.
    private static let menuGroup: CGFloat = 230
    /// In the keyboard's place, a menu's button with the gap and the line under it.
    private static let smallMenuPair = MessagesButtonLabel.Size.regular.height + 9 + 30
    /// From the middle of the waiting line down to the menu's button.
    private static let waitingLineGap: CGFloat = 27

    /// - Parameters:
    ///   - bottomInset: The safe area under `size`, which the board runs through in the menus.
    ///   - showsCoordinates: Whether room is kept over and under a table's board for the letters.
    init(
        _ arrangement: Arrangement, size: CGSize, bottomInset: CGFloat, board: BoardShape,
        showsCoordinates: Bool
    ) {
        self.arrangement = arrangement
        self.size = size
        let width = size.width, height = size.height
        // Width over height, a little under one.
        let aspect = BoardView.size(of: board, clearOfEdgesIn: CGSize(width: 1000, height: 100_000))
        let ratio = aspect.height > 0 ? aspect.width / aspect.height : 1

        switch arrangement {
        case .menuCompact:
            let boardWidth = min(max(width * 0.98, 360), 480)
            boardSize = CGSize(width: boardWidth, height: boardWidth / ratio)
            boardAngle = Self.tilt
            titleTop = Self.smallTitleTop
            let left = max(width * 0.47, width - MessagesButtonLabel.maxWidth - 16)
            // Just over the middle of what is under the gear's row. It was 12 points higher,
            // with the waiting line as far over the button as it is (Sawyer, December 2026).
            menu = CGRect(x: left, y: Self.topBar + 4, width: width - 16 - left, height: height - Self.topBar - 18)
            let underName = Self.rowMiddle + MessagesTitle.smallHeight / 2
            let overButton = menu.midY - Self.smallMenuPair / 2
            // On a short window it stays clear of the name.
            waitingLine = CGPoint(x: width / 2, y: max(underName + 13, overButton - Self.waitingLineGap))
            // Its corner comes up beside the menu, and its edge runs down clear of the button and
            // of the line under it.
            let middle = height + bottomInset + boardSize.height * 0.02
            let across = Self.middle(
                ofBoard: boardWidth, down: middle, clearOf: CGPoint(x: menu.minX + 14, y: menu.midY + 52))
            boardCenter = CGPoint(x: min(max(across, width * 0.08), width * 0.3), y: middle)
            opponentBarY = 0
            playerBarY = height
            barWidth = width
            strip = .zero
            controls = .zero

        case .menuExpanded:
            let boardWidth = min(width * 1.2, 640)
            boardSize = CGSize(width: boardWidth, height: boardWidth / ratio)
            let menuWidth = min(width - 48, MessagesButtonLabel.maxWidth)
            // Most of the board is in sight.
            let resting = height + bottomInset - boardSize.height * 0.16
            // The name and the menu are one group, a little over the middle of what is clear over
            // the board's nearest tile, as the app's menu stands on its page.
            let clear = resting - boardSize.height * 0.42
            titleTop = max(30, (clear - Self.menuGroup) * 0.4)
            menu = CGRect(x: (width - menuWidth) / 2, y: titleTop + 82, width: menuWidth, height: 170)
            waitingLine = .zero
            // And it keeps clear of the menu on a short window.
            boardCenter = CGPoint(x: width / 2, y: max(resting, menu.maxY + 20 + boardSize.height / 2))
            boardAngle = .zero
            opponentBarY = 0
            playerBarY = height
            barWidth = width
            strip = .zero
            controls = .zero

        case .table:
            let footer = Self.controlsGap + MoveSteps.height + Self.controlsMargin
            let gap: CGFloat = 6
            func letters(beside boardWidth: CGFloat) -> CGFloat {
                showsCoordinates ? BoardView.roomForCoordinates(beside: board, width: boardWidth) : 0
            }
            // What is over and under the board, at its widest.
            let around = 2 * (Self.barHeight + gap + letters(beside: width)) + footer
            let room = max(0, height - Self.topBar - Self.movesRoom - around - 8)
            let boardWidth = max(0, min(width, room * ratio, 640))
            boardSize = CGSize(width: boardWidth, height: boardWidth / ratio)
            let beside = Self.barHeight + gap + letters(beside: boardWidth)
            let group = boardSize.height + 2 * beside + footer
            // In the middle of what is under the top row, down to the foot of the screen: under
            // the window is the safe area, which is as empty. And far enough under that row for
            // the moves.
            let spare = max(0, height - Self.topBar - group)
            let top = Self.topBar + max(Self.movesRoom, min(spare, (spare + bottomInset) / 2))
            boardCenter = CGPoint(x: width / 2, y: top + beside + boardSize.height / 2)
            boardAngle = .zero
            titleTop = Self.smallTitleTop
            opponentBarY = top + Self.barHeight / 2
            playerBarY = top + beside + boardSize.height + beside - Self.barHeight / 2
            barWidth = boardWidth
            menu = .zero
            waitingLine = .zero
            // The king ends a little over the foot of its row and the opponent's name starts
            // as far under the top of its bar, so half way between the two is half way between
            // what is drawn.
            strip = CGRect(
                x: (width - boardWidth) / 2 + Self.movesMargin,
                y: (Self.topBar + top - MoveHistoryStrip.height) / 2,
                width: max(0, boardWidth - 2 * Self.movesMargin), height: MoveHistoryStrip.height)
            controls = CGRect(
                x: (width - boardWidth) / 2, y: playerBarY + Self.barHeight / 2 + Self.controlsGap,
                width: boardWidth, height: MoveSteps.height)
        }
    }
}
