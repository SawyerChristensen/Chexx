import HexChessCore
import SwiftUI
import Testing
@testable import HexChessUI

/// Where a game goes in the windows Messages gives it (`TableLayout`). An iPhone Duo's are as
/// measured in its simulator, December 2026.
@MainActor
struct TableLayoutTests {
    /// A window by its whole size, as Messages gives it.
    struct Case: CustomTestStringConvertible {
        let testDescription: String
        let size: CGSize
        var insets = EdgeInsets(top: 20, leading: 0, bottom: 34, trailing: 0)
        var columnDepth: CGFloat?
        let screen: CGSize
        let form: TableLayout.Form
        /// The least the board's tiles measure across, and what they did before there was a layout
        /// for an iPhone Duo.
        var atLeast: CGFloat = 0

        var window: TableWindow {
            TableWindow(
                space: CGSize(
                    width: size.width - insets.leading - insets.trailing,
                    height: size.height - insets.top - insets.bottom),
                insets: insets, columnDepth: columnDepth, screenHeight: screen.height)
        }
    }

    nonisolated static let duo = [
        Case(
            testDescription: "closed", size: CGSize(width: 450, height: 670),
            insets: EdgeInsets(top: 20, leading: 0, bottom: 34, trailing: 76), columnDepth: 166,
            screen: CGSize(width: 466, height: 678), form: .tight, atLeast: 340),
        Case(
            testDescription: "closed, on its left side", size: CGSize(width: 662, height: 458),
            insets: EdgeInsets(top: 20, leading: 76, bottom: 34, trailing: 0), columnDepth: 74,
            screen: CGSize(width: 678, height: 466), form: .beside, atLeast: 320),
        Case(
            testDescription: "closed, on its right side", size: CGSize(width: 662, height: 458),
            insets: EdgeInsets(top: 20, leading: 0, bottom: 34, trailing: 76), columnDepth: 74,
            screen: CGSize(width: 678, height: 466), form: .beside, atLeast: 335),
        Case(
            testDescription: "open", size: CGSize(width: 653, height: 661),
            screen: CGSize(width: 951, height: 669), form: .beside, atLeast: 350),
        Case(
            testDescription: "open and upright", size: CGSize(width: 653, height: 869),
            screen: CGSize(width: 669, height: 951), form: .stacked, atLeast: 440),
        Case(
            testDescription: "half folded like a book", size: CGSize(width: 459, height: 661),
            screen: CGSize(width: 951, height: 669), form: .tight, atLeast: 335),
        Case(
            testDescription: "the small window over the conversation", size: CGSize(width: 393, height: 572),
            insets: EdgeInsets(top: 34, leading: 0, bottom: 34, trailing: 0),
            screen: CGSize(width: 951, height: 669), form: .tight, atLeast: 280),
        Case(
            testDescription: "the small window, upright", size: CGSize(width: 393, height: 572),
            insets: EdgeInsets(top: 34, leading: 0, bottom: 34, trailing: 0),
            screen: CGSize(width: 669, height: 951), form: .tight, atLeast: 280),
    ]

    nonisolated static let phones = [
        Case(
            testDescription: "iPhone 17", size: CGSize(width: 402, height: 812),
            screen: CGSize(width: 402, height: 874), form: .stacked),
        Case(
            testDescription: "iPhone 17 Pro Max", size: CGSize(width: 440, height: 894),
            screen: CGSize(width: 440, height: 956), form: .stacked),
        Case(
            testDescription: "iPhone 13 mini", size: CGSize(width: 375, height: 750),
            screen: CGSize(width: 375, height: 812), form: .stacked),
        Case(
            testDescription: "iPhone SE", size: CGSize(width: 375, height: 605),
            insets: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0),
            screen: CGSize(width: 375, height: 667), form: .stacked),
    ]

    private let board = Variant.glinski.board
    private let topRow = TableLayout.TopRow(
        height: 52, middle: 26.5, nameWidth: 112, centersName: true, gearRoom: 69)

    private func layout(_ window: TableWindow) -> TableLayout {
        TableLayout(in: window, board: board, showsCoordinates: true, topRow: topRow)
    }

    /// The board's tiles from side to side: its frame less the tile's radius it keeps clear there.
    private func tiles(_ layout: TableLayout) -> CGFloat {
        layout.board.width - 2 * BoardLayout(board, fitting: layout.board.size).radius
    }

    @Test(arguments: duo + phones)
    func everyWindowHasItsForm(_ place: Case) {
        let table = layout(place.window)
        #expect(table.form == place.form)
        #expect(tiles(table) >= place.atLeast)
    }

    /// Everything is in the window, clear of the camera and the clock, and nothing is over anything
    /// else.
    @Test(arguments: duo + phones)
    func nothingIsOverAnythingElse(_ place: Case) {
        let window = place.window, table = layout(window)
        let letters = BoardView.roomForCoordinates(beside: board, width: table.board.width)
        let parts = [
            table.board.insetBy(dx: 0, dy: -letters), table.opponentBar, table.playerBar, table.moves, table.controls,
        ]
        for (i, part) in parts.enumerated() {
            #expect(part.minY >= -0.5 && part.maxY <= window.size.height + 0.5, "\(i) is off the top or the foot")
            #expect(part.minX >= -0.5 && part.maxX <= window.size.width + 0.5, "\(i) is off a side")
            for (j, other) in parts.enumerated().dropFirst(i + 1) {
                let both = part.intersection(other)
                #expect(both.isNull || both.width < 0.5 || both.height < 0.5, "\(i) is over \(j)")
            }
        }
        for part in parts.dropFirst() where part.minY < window.columnDepth {
            #expect(part.minX >= window.clear.start - 0.5 && part.maxX <= window.clear.end + 0.5)
        }
    }

    /// No tile and no letter is under the camera or the clock.
    @Test(arguments: duo.filter { $0.columnDepth != nil })
    func theBoardLeavesTheClockAlone(_ place: Case) {
        let window = place.window, table = layout(window)
        let drawn = BoardLayout(board, fitting: table.board.size)
        let column = window.insets.leading > 0
            ? CGRect(x: 0, y: 0, width: window.insets.leading, height: window.columnDepth)
            : CGRect(x: window.clear.end, y: 0, width: window.insets.trailing, height: window.columnDepth)
        // A tile, less its two side corners.
        let across = drawn.radius, down = drawn.radius * 1.74
        for cell in board.allCells {
            for side in Side.allCases {
                let center = drawn.center(of: cell, seenFrom: side)
                let x = table.board.minX + center.x, y = table.board.minY + center.y
                let tile = CGRect(x: x - across / 2, y: y - down / 2, width: across, height: down)
                #expect(!tile.intersects(column))
            }
        }
    }

    /// The bars and the buttons are wide enough for their words, however small the board: as wide as
    /// it, they were cut to "Your t…" in the small window.
    @Test(arguments: duo + phones)
    func theBarsHaveRoomForTheirWords(_ place: Case) {
        let table = layout(place.window)
        for part in [table.opponentBar, table.playerBar, table.controls] {
            #expect(part.width - 2 * table.barInset >= 238)
        }
        #expect(table.moves.width >= 238)
        #expect(table.form != .beside || table.moves.height >= 90)
    }

    /// The board stands in the middle of the window, not of what the clock's column leaves.
    @Test func theClosedDuosBoardIsInTheMiddle() {
        let place = Self.duo[0], table = layout(place.window)
        #expect(abs(table.board.midX - place.size.width / 2) < 0.5)
    }

    /// Where an iPhone 17's table was before there was a layout for an iPhone Duo.
    private enum Before {
        static let opponentBarY: CGFloat = 144.749
        static let boardY: CGFloat = 391
        static let playerBarY: CGFloat = 637.251
        static let controlsY: CGFloat = 673.251
        static let movesY: CGFloat = 64.125
    }

    /// On an ordinary phone nothing moved: the board as wide as the window, the bars and the moves
    /// as far across, and down where they were.
    @Test func anOrdinaryPhoneIsAsItWas() {
        let table = layout(Self.phones[0].window)
        #expect(table.board.width == 402 && table.board.midX == 201)
        #expect(table.opponentBar.minX == 0 && table.opponentBar.width == 402 && table.opponentBar.height == 52)
        #expect(table.moves.minX == 16 && table.moves.width == 370)
        #expect(table.name == CGPoint(x: 201, y: 26.5))
        #expect(abs(table.opponentBar.midY - Before.opponentBarY) < 0.01)
        #expect(abs(table.board.midY - Before.boardY) < 0.01)
        #expect(abs(table.playerBar.midY - Before.playerBarY) < 0.01)
        #expect(abs(table.controls.minY - Before.controlsY) < 0.01)
        #expect(abs(table.moves.minY - Before.movesY) < 0.01)
    }

    /// A window in the keyboard's place, a frame before it grows: a board as wide as the window, not
    /// one of no size, and not beside a panel though the window is wider than tall.
    @Test func aWindowAboutToGrowHasAWholeBoard() {
        let window = TableWindow(
            space: CGSize(width: 402, height: 260), insets: EdgeInsets(top: 20, leading: 0, bottom: 34, trailing: 0),
            columnDepth: nil, screenHeight: 874)
        let table = layout(window)
        #expect(table.form == .stacked)
        #expect(table.board.width == 402)
    }

    /// Where the system does not say how far down its column goes, nothing is beside it.
    @Test func anUnknownColumnIsLeftAloneAllTheWayDown() {
        let window = TableWindow(
            space: CGSize(width: 374, height: 616), insets: EdgeInsets(top: 20, leading: 0, bottom: 34, trailing: 76),
            columnDepth: nil, screenHeight: 678)
        let table = layout(window)
        for part in [table.board, table.opponentBar, table.playerBar, table.moves, table.controls] {
            #expect(part.maxX <= 374.5)
        }
    }
}
