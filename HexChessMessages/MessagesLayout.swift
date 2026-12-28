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
    /// The window's whole height, the safe area over and under `size` included.
    let wholeHeight: CGFloat

    let boardSize: CGSize
    /// The board's middle. In the menus it is near or past the window's bottom edge.
    let boardCenter: CGPoint
    let boardAngle: Angle

    /// The title's king: its middle, and the side of the square it is drawn in. Beside the name in
    /// the menus; at a table against someone playing White it is their king, in their bar.
    let kingCenter: CGPoint
    let kingSide: CGFloat
    /// Whether the king stands in the opponent's bar: at a table where they play White. Where the
    /// player here plays White it is not drawn at a table (`showsKing`).
    let kingInBar: Bool
    /// Whether the title's king is drawn. At a table where the player here plays White it fades
    /// out where it stood, and their bar, at the foot of the window, draws its own: carried there,
    /// the logo went the length of the screen (Sawyer, December 2026).
    var showsKing: Bool { arrangement != .table || kingInBar }
    /// The name's middle, and how much smaller than its full size it is drawn.
    let nameCenter: CGPoint
    let nameScale: CGFloat
    /// The menu's buttons and what goes with them, which stand in the middle of this in the
    /// keyboard's place, and at its top at full height.
    let menu: CGRect
    /// In the keyboard's place, the middle of the line that says the other person is to move: in
    /// the middle of the window from side to side, not over the menu's button, and a little over
    /// that button (Sawyer, December 2026).
    let waitingLine: CGPoint
    /// In the keyboard's place, how much higher than its place in the menu whose move it is
    /// stands: half way between the name and the menu's button, however tall the window is.
    let statusRaise: CGFloat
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

    /// Whether a window now `wholeHeight` tall and `width` wide is this one on its way down the
    /// screen, under a finger or being put away: at full height, shorter, and as wide but for what
    /// Messages takes off its sides.
    func isCutShort(by wholeHeight: CGFloat, width: CGFloat) -> Bool {
        arrangement != .menuCompact && wholeHeight < self.wholeHeight - 0.5
            && abs(width - size.width) <= Self.sidesOfMovingWindow
    }

    /// The window at its full height on a screen, less its safe area, and the safe area over and
    /// under that: as Messages has it on an iPhone. Nil for a screen with no room for one.
    static func fullHeightWindow(on screen: CGSize) -> (size: CGSize, top: CGFloat, bottom: CGFloat)? {
        let overTheWindow: CGFloat = 62, top: CGFloat = 20, bottom: CGFloat = 34
        let height = screen.height - overTheWindow - top - bottom
        guard screen.width > 0, height > 0 else { return nil }
        return (CGSize(width: screen.width, height: height), top, bottom)
    }

    /// The most a window is narrower for being moved.
    private static let sidesOfMovingWindow: CGFloat = 32

    /// How far the board leans over in the keyboard's place.
    static let tilt = Angle.degrees(14)

    /// How far across the middle of a tilted board goes, its middle `down` from the top, for its
    /// upper right edge to run just clear of `point`.
    ///
    /// The board is a hexagon standing on a corner, so that edge runs down to the right at 30°,
    /// and the tilt makes it steeper.
    private static func middle(ofBoard width: CGFloat, down: CGFloat, clearOf point: CGPoint) -> CGFloat {
        let out = outOfBoardEdge
        // From the board's middle to that edge, less what the view keeps clear round its tiles,
        // and a gap.
        let reach = width * 0.455 + 10
        return point.x - (reach - (point.y - down) * out.dy) / out.dx
    }

    /// How far right `point` must go to stand `gap` clear of the tiles along the upper right edge
    /// of a tilted board, `width` wide with its middle at `center`; nothing if it does already.
    private static func shift(
        _ point: CGPoint, clearOf board: BoardShape, width: CGFloat, at center: CGPoint, by gap: CGFloat
    ) -> CGFloat {
        let out = outOfBoardEdge
        let reach = BoardView.reach(of: board, width: width, toward: edgeSlope)
        let beyond = (point.x - center.x) * out.dx + (point.y - center.y) * out.dy - reach
        return max(0, gap - beyond) / out.dx
    }

    /// The way straight out of an upright board's upper right edge, clockwise from straight up.
    private static let edgeSlope = Angle.degrees(30)

    /// Straight out of a tilted board's upper right edge: up and to the right.
    private static var outOfBoardEdge: CGVector {
        let slope = edgeSlope + tilt
        return CGVector(dx: sin(slope.radians), dy: -cos(slope.radians))
    }

    /// The row at the top: the gear, and but for the menu at full height the small name.
    static let topBar: CGFloat = 52
    /// How far down the middle of that row is: the gear and the small name are level on it.
    static let rowMiddle: CGFloat = 26.5
    /// In from the leading edge, where a small name that does not stand in the middle starts.
    private static let titleMargin: CGFloat = 16
    static let barHeight: CGFloat = 52
    /// The least between the top row and the opponent's bar: the moves' bar, and a little over
    /// and under it.
    private static let movesRoom = MoveHistoryStrip.height + 8
    /// In from the edges, as what is in a player's bar and in the row of buttons is.
    private static let movesMargin: CGFloat = 16
    /// Between the player's bar and the row under it, and under that row.
    private static let controlsGap: CGFloat = 10
    private static let controlsMargin: CGFloat = 8
    /// At full height, from where the foot of the king would be, unraised (`largeTitleRaise`), to
    /// Start Game, and the room under its top for it and the line or two under it. It stood in the
    /// middle of room kept for a taller menu, which is never there with no game, some 70 points
    /// under the king; then 32 under it, and too close (Sawyer, December 2026).
    private static let largeMenuGap: CGFloat = 66
    private static let largeMenuHeight: CGFloat = 170
    /// At full height, how tall the name and the menu are taken to be in placing them: as they
    /// stood before the menu went lower and its lines further apart, which left them in place
    /// (Sawyer, December 2026).
    private static let titleGroup = MessagesTitle.kingHeight + 152
    /// At full height, how much higher than that the name stands, away from the menu (Sawyer,
    /// December 2026).
    private static let largeTitleRaise: CGFloat = 12
    /// How much higher than with most of it in sight the board rests at full height: as far as
    /// Start Game came up, so that it stays as far under the menu (Sawyer, December 2026).
    private static let largeBoardRaise: CGFloat = 38
    /// In the keyboard's place, a menu's button with the gap and the line under it.
    private static let smallMenuPair = MessagesButtonLabel.Size.regular.height + 9 + MessagesMenuPanel.compactSecondGap
        + MessagesMenuPanel.compactLineHeight
    /// From the middle of the waiting line down to the menu's button.
    private static let waitingLineGap: CGFloat = 27
    /// In the keyboard's place, the least between the board's tiles and the second button under
    /// the menu's, New Game or View Board, at its widest and lowest. The menu goes nearer the
    /// window's edge than the gear only where it must to keep it, on a phone narrower than 390
    /// points: on that one, level with the gear, New Game in English is clear of the nearest tile. In
    /// the column's middle, with more room round its words, it came against the board there
    /// (Sawyer, December 2026); under the right end of the button it is further from it.
    private static let smallSecondButtonGap: CGFloat = 1
    /// How far over the middle of what is under the gear's row the menu stands in the keyboard's
    /// place. It stood in the middle, with too much room over "Your turn" (Sawyer, December 2026).
    /// Half of what the second button grows by comes off this, so that only its foot moves.
    private static let smallMenuRaise: CGFloat = 19
    /// How far up the board comes in the keyboard's place, from running just off the window's
    /// foot; it stays as far from the menu's button, which went up too (Sawyer, December 2026).
    private static let smallBoardRaise: CGFloat = 20
    /// How far right of where its edge runs clear of the menu the board stands in the keyboard's
    /// place (Sawyer, December 2026).
    private static let smallBoardShift: CGFloat = 4
    /// In the keyboard's place, the least between the foot of the small name and the top of whose
    /// move it is, over the menu's button: as it stands on a phone whose keyboard has its row of
    /// suggestions. Without that row the window is 42 points shorter, and the name stood over
    /// "Check!" (December 2026).
    private static let smallStatusGap: CGFloat = 2.5

    /// Where the king and the name go side by side, the king first, drawn `scale` times smaller,
    /// their middles `y` down: in the middle of the window, or in from its leading edge.
    private static func title(
        kingHeight: CGFloat, spacing: CGFloat, scale: CGFloat, y: CGFloat, centred: Bool, width: CGFloat
    ) -> (king: CGPoint, side: CGFloat, name: CGPoint) {
        let side = kingHeight * scale
        let nameWidth = MessagesTitle.nameWidth * scale
        let whole = side + spacing * scale + nameWidth
        let start = centred ? (width - whole) / 2 : titleMargin
        return (CGPoint(x: start + side / 2, y: y), side, CGPoint(x: start + whole - nameWidth / 2, y: y))
    }

    /// Whether the small name stands in the middle of the top row: unless the person's language
    /// makes it long (`MessagesTitle.widestCentered`), or there, with its king, it would come
    /// within reach of the gear.
    private static func centresSmallTitle(in width: CGFloat) -> Bool {
        let scale = MessagesTitle.smallScale
        let whole = (MessagesTitle.smallKingHeight + MessagesTitle.smallSpacing + MessagesTitle.nameWidth) * scale
        let gear = MessagesSettingsButton.margin + MessagesSettingsButton.side
        return MessagesTitle.nameWidth <= MessagesTitle.widestCentered && (width + whole) / 2 <= width - gear
    }

    /// - Parameters:
    ///   - topInset: The safe area over `size`.
    ///   - bottomInset: The safe area under `size`, which the board runs through in the menus.
    ///   - showsCoordinates: Whether room is kept over and under a table's board for the letters.
    ///   - whiteAtFoot: Whether the player here plays White, whose bar, under the board, draws
    ///     its own king; the title's king then fades out. Only at a table.
    init(
        _ arrangement: Arrangement, size: CGSize, topInset: CGFloat, bottomInset: CGFloat, board: BoardShape,
        showsCoordinates: Bool, whiteAtFoot: Bool = false
    ) {
        self.arrangement = arrangement
        self.size = size
        wholeHeight = topInset + size.height + bottomInset
        let width = size.width, height = size.height
        let centresSmallTitle = Self.centresSmallTitle(in: width)
        // Width over height, a little under one.
        let aspect = BoardView.size(of: board, clearOfEdgesIn: CGSize(width: 1000, height: 100_000))
        let ratio = aspect.height > 0 ? aspect.width / aspect.height : 1

        switch arrangement {
        case .menuCompact:
            let boardWidth = min(max(width * 0.98, 360), 480)
            boardSize = CGSize(width: boardWidth, height: boardWidth / ratio)
            boardAngle = Self.tilt
            let title = Self.title(
                kingHeight: MessagesTitle.smallKingHeight, spacing: MessagesTitle.smallSpacing,
                scale: MessagesTitle.smallScale, y: Self.rowMiddle, centred: centresSmallTitle, width: width)
            (kingCenter, kingSide, nameCenter) = title
            kingInBar = false
            nameScale = MessagesTitle.smallScale
            let left = max(width * 0.47, width - MessagesButtonLabel.maxWidth - 16)
            // Over the middle of what is under the gear's row, with the waiting line as far over
            // the button as it is.
            let under = CGRect(x: left, y: Self.topBar + 4, width: width - 16 - left, height: height - Self.topBar - 18)
            let underName = Self.rowMiddle + MessagesTitle.smallHeight / 2
            // On a short window the menu and the board come down together, as far as keeps whose
            // move it is clear of the name, and the board runs further off the window's foot.
            // That line stands over the menu's middle as far as the second button's foot is under
            // it (`compactSecondFoot`), and raised.
            let lowestMenu = underName + Self.smallStatusGap + MessagesMenuPanel.compactStatusRaise
                + MessagesMenuPanel.compactSecondFoot
            let drop = max(0, lowestMenu - (under.midY - Self.smallMenuRaise))
            // On a taller one the menu is that much further under the name, and the words go half
            // of it back up.
            statusRaise = MessagesMenuPanel.compactStatusRaise
                + max(0, under.midY - Self.smallMenuRaise - lowestMenu) / 2
            // Its corner comes up beside the menu, and its edge runs down clear of the button and
            // of the line under it, where the button stood before it moved over.
            let middle = height + bottomInset + boardSize.height * 0.02 - Self.smallBoardRaise + drop
            let across = Self.middle(
                ofBoard: boardWidth, down: middle,
                clearOf: CGPoint(x: left + 14, y: under.midY + 52 - Self.smallBoardRaise + drop))
            boardCenter = CGPoint(
                x: min(max(across, width * 0.08), width * 0.3) + Self.smallBoardShift, y: middle)
            // Its button's point as far in from the window's edge as the gear's symbol: it went
            // past it, and Start Game, which stood further in, now stands where View Board does,
            // which it turns into (Sawyer, December 2026). The board stays where it was, and the
            // menu goes over only as far as the second button, at its widest and lowest, must to
            // stay clear of it.
            let level = under.offsetBy(
                dx: width - MessagesSettingsButton.symbolInset - under.maxX, dy: drop - Self.smallMenuRaise)
            let secondCorner = CGPoint(
                x: level.maxX - MessagesMenuPanel.compactSecondWidest + MessagesButtonLabel.Size.small.height / 4,
                y: level.midY + MessagesMenuPanel.compactSecondFoot)
            menu = level.offsetBy(
                dx: Self.shift(
                    secondCorner, clearOf: board, width: boardWidth, at: boardCenter, by: Self.smallSecondButtonGap),
                dy: 0)
            let overButton = menu.midY - Self.smallMenuPair / 2
            // On a short window it stays clear of the name.
            waitingLine = CGPoint(x: width / 2, y: max(underName + 13, overButton - Self.waitingLineGap))
            opponentBarY = 0
            playerBarY = height
            barWidth = width
            strip = .zero
            controls = .zero

        case .menuExpanded:
            let boardWidth = min(width * 1.2, 640)
            boardSize = CGSize(width: boardWidth, height: boardWidth / ratio)
            let menuWidth = min(width - 48, MessagesButtonLabel.maxWidth)
            // Most of the board is in sight, and a little more.
            let resting = height + bottomInset - boardSize.height * 0.16 - Self.largeBoardRaise
            // The name and the menu are one group, a little over the middle of what is clear over
            // the board's nearest tile, as the app's menu stands on its page.
            let clear = resting - boardSize.height * 0.42
            let groupTop = max(30, (clear - Self.titleGroup) * 0.4)
            let titleTop = max(30, groupTop - Self.largeTitleRaise)
            let title = Self.title(
                kingHeight: MessagesTitle.kingHeight, spacing: MessagesTitle.spacing, scale: 1,
                y: titleTop + MessagesTitle.kingHeight / 2, centred: true, width: width)
            (kingCenter, kingSide, nameCenter) = title
            kingInBar = false
            nameScale = 1
            menu = CGRect(
                x: (width - menuWidth) / 2, y: groupTop + MessagesTitle.kingHeight + Self.largeMenuGap,
                width: menuWidth, height: Self.largeMenuHeight)
            waitingLine = .zero
            statusRaise = 0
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
            // A window with no room for a table is one in the keyboard's place about to grow: the
            // table is laid out as Messages says it will (`willTransition`), a frame before the
            // window is taller. The board is then as wide as the window, as at full height: laid
            // out at no size, it drew that frame's pieces with no tiles under them (Sawyer,
            // December 2026).
            let boardWidth = room > 0 ? min(width, room * ratio, 640) : min(width, 640)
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
            opponentBarY = top + Self.barHeight / 2
            playerBarY = top + beside + boardSize.height + beside - Self.barHeight / 2
            barWidth = boardWidth
            nameScale = MessagesTitle.smallScale
            // The name alone at the top: beside it while the player's bar drew their own king,
            // there were three kings on the screen (Sawyer, December 2026). Against someone
            // playing White its king stands in their bar, where that bar's own would be; where the
            // player here plays White it fades out instead (`showsKing`).
            kingInBar = !whiteAtFoot
            let smallName = MessagesTitle.nameWidth * MessagesTitle.smallScale
            nameCenter = CGPoint(
                x: centresSmallTitle ? width / 2 : Self.titleMargin + smallName / 2, y: Self.rowMiddle)
            kingCenter = CGPoint(
                x: (width - boardWidth) / 2 + MessagesSeatBar.inset + MessagesSeatBar.kingWidth / 2,
                y: opponentBarY - MessagesSeatBar.kingRaise)
            // The logo is the piece's picture, framed alike, so it is drawn at the other king's
            // size.
            kingSide = MessagesSeatBar.kingSide
            menu = .zero
            waitingLine = .zero
            statusRaise = 0
            // Half way between what is drawn: the name ends about 14 points under the row's
            // middle; the opponent's name starts about 5 under the top of its bar.
            let overMoves = Self.rowMiddle + 14
            let underMoves = top + 5
            strip = CGRect(
                x: (width - boardWidth) / 2 + Self.movesMargin,
                y: (overMoves + underMoves - MoveHistoryStrip.height) / 2,
                width: max(0, boardWidth - 2 * Self.movesMargin), height: MoveHistoryStrip.height)
            controls = CGRect(
                x: (width - boardWidth) / 2, y: playerBarY + Self.barHeight / 2 + Self.controlsGap,
                width: boardWidth, height: MoveSteps.height)
        }
    }
}
