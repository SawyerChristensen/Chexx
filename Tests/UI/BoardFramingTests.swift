import CoreGraphics
import HexChessCore
import HexChessTestSupport
import SwiftUI
import Testing
@testable import HexChessUI

/// Where a bubble's close-up puts the board (`BoardFraming`).
struct BoardFramingTests {
    let board = Variant.glinski.board
    /// A bubble's picture: wider than tall.
    let frame = CGSize(width: 280, height: 170)

    private func cell(_ name: String) -> Cell { board.cell(named: Substring(name))! }

    private func framing(_ names: [String], seenFrom side: Side = .white) -> BoardFraming {
        BoardFraming(
            board, seenFrom: side, showing: names.map(cell), keeping: names.last.map(cell), in: frame)
    }

    /// Whether a tile's middle is in the frame, with most of the tile.
    private func shows(_ name: String, _ framing: BoardFraming, seenFrom side: Side = .white) -> Bool {
        let point = framing.center(of: cell(name), on: board, seenFrom: side)
        let radius = BoardLayout(board, fitting: framing.boardSize).radius
        return CGRect(origin: .zero, size: frame).insetBy(dx: radius * 0.8, dy: radius * 0.8).contains(point)
    }

    /// How many tiles, one over the other, fill the frame's height.
    private func tilesDown(_ framing: BoardFraming) -> CGFloat {
        frame.height / (BoardLayout(board, fitting: framing.boardSize).radius * CGFloat(3).squareRoot())
    }

    @Test func aShortMoveIsShownWholeAndNoCloserThanTheClosest() {
        // A pawn's step in the middle of the board.
        let step = framing(["f5", "f6"])
        #expect(shows("f5", step) && shows("f6", step))
        #expect(abs(tilesDown(step) - BoardFraming.closest) < 0.001)
    }

    @Test func aMoveAcrossAFewTilesIsShownWhole() {
        for side in [Side.white, .black] {
            let move = framing(["e4", "g6"], seenFrom: side)
            #expect(shows("e4", move, seenFrom: side) && shows("g6", move, seenFrom: side))
            #expect(tilesDown(move) >= BoardFraming.closest - 0.001)
            #expect(tilesDown(move) <= BoardFraming.farthest + 0.001)
        }
    }

    @Test func aMoveTooLongToShowKeepsWhereItEnded() {
        // The length of the board, up the middle file.
        let long = framing(["f1", "f11"])
        #expect(shows("f11", long))
        #expect(!shows("f1", long))
        #expect(abs(tilesDown(long) - BoardFraming.farthest) < 0.001)

        let back = framing(["f11", "f1"])
        #expect(shows("f1", back) && !shows("f11", back))
    }

    @Test func theFrameStaysOnTheBoard() {
        // A corner, and a tile on each edge: no more of the frame is off the board than must be.
        for names in [["a1", "a2"], ["l1", "l2"], ["f1", "f2"], ["f10", "f11"], ["a5", "a6"]] {
            for side in [Side.white, .black] {
                let edge = framing(names, seenFrom: side)
                #expect(edge.origin.x <= 0.001 && edge.origin.x + edge.boardSize.width >= frame.width - 0.001)
                #expect(edge.origin.y <= 0.001 && edge.origin.y + edge.boardSize.height >= frame.height - 0.001)
                #expect(names.allSatisfy { shows($0, edge, seenFrom: side) })
            }
        }
    }

    @Test func anArmyAtTheFootStandsClearOfItByTheRoomAsked() {
        for side in [Side.white, .black] {
            let army = Game(.glinski).placedPieces.filter { $0.piece.side == side }.map(\.cell)
            func foot(_ room: CGFloat) -> CGFloat {
                let framing = BoardFraming(board, seenFrom: side, showing: army, keeping: nil, footRoom: room, in: frame)
                return framing.origin.y + framing.boardSize.height
            }
            #expect(abs(foot(0) - frame.height) < 0.001)
            #expect(abs(foot(8) - (frame.height - 8)) < 0.001)
        }
    }

    @Test func blackSeesTheSameMoveFromTheOtherSide() {
        let white = framing(["b3", "c4"], seenFrom: .white)
        let black = framing(["b3", "c4"], seenFrom: .black)
        let seenByWhite = white.center(of: cell("c4"), on: board, seenFrom: .white)
        let seenByBlack = black.center(of: cell("c4"), on: board, seenFrom: .black)
        // Left and right, up and down, change places.
        #expect(abs(seenByWhite.x - (frame.width - seenByBlack.x)) < 0.001)
        #expect(abs(seenByWhite.y - (frame.height - seenByBlack.y)) < 0.001)
    }

    /// In Arabic and Hebrew too, the picture is of the tiles the move was on: placed from the
    /// right there, the board showed the other side's tiles.
    @MainActor
    @Test func aRightToLeftLanguageSeesTheSamePicture() throws {
        // A pawn's step near White's left: framed from the right, the picture is of other tiles.
        let game = try Game(.glinski).playing(Variant.glinski.move("b1 b2")).game
        func picture(_ direction: LayoutDirection) throws -> [UInt8] {
            let renderer = ImageRenderer(
                content: BoardCloseUp(game: game, side: .white)
                    .frame(width: frame.width, height: frame.height)
                    .environment(\.layoutDirection, direction))
            let image = try #require(renderer.cgImage)
            var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = try #require(CGContext(
                data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return pixels
        }
        let leftToRight = try picture(.leftToRight)
        #expect(Set(leftToRight).count > 2, "something is drawn")
        #expect(try picture(.rightToLeft) == leftToRight)
    }

    @Test func withNothingToShowTheWholeBoardFits() {
        let whole = BoardFraming(board, seenFrom: .white, showing: [], keeping: nil, in: frame)
        #expect(whole.boardSize.height <= frame.height + 0.001)
        #expect(whole.boardSize.width <= frame.width + 0.001)
        #expect(abs(whole.origin.x + whole.boardSize.width / 2 - frame.width / 2) < 0.001)
    }
}
