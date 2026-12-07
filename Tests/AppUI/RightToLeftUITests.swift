import XCTest
import HexChessUI

/// Hebrew, as Arabic, lays the app out right to left. A chess board is not mirrored, though the
/// buttons around it are, and what is drawn over the top bar must stand where it is pressed.
final class RightToLeftUITests: HexChessUITestCase {

    private let hebrew = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]

    @MainActor
    func testTheBoardIsNotMirroredAndTheStepButtonsAre() {
        let app = launchApp(extraArguments: hebrew)
        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()
        require(tile("f5", in: app), "the board")

        XCTAssertLessThan(
            tile("e1", in: app).frame.midX, tile("g1", in: app).frame.midX,
            "White's queen is at their left and their king at their right")
        XCTAssertGreaterThan(
            app.buttons[A11y.Game.previousMove].frame.midX, app.buttons[A11y.Game.nextMove].frame.midX,
            "back a move is to the right, as the page reads")

        // A finger picks up the piece under it: were touches mirrored, this would move g4.
        tap("e4", then: "e5", in: app)
        let moves = element(A11y.Game.moveHistory, in: app)
        let played = expectation(for: NSPredicate(format: "value == %@", "e5"), evaluatedWith: moves)
        wait(for: [played], timeout: Self.timeout)
    }

    /// The button in the top bar is clear, and its icon is drawn over the tabs where it is
    /// (`TopCorner`): placed by mirrored coordinates, it landed on the gear at the other side.
    @MainActor
    func testTheWayBackIsDrawnWhereItIsPressed() {
        let app = launchApp(extraArguments: hebrew)
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()
        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        let back = app.buttons[A11y.Menu.back]
        require(back, "the way back")
        XCTAssertGreaterThan(
            back.frame.midX, app.buttons[A11y.Menu.settings].frame.midX, "the way back is at the right")

        // The icon turns in with the page, which XCUITest does not wait for.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "the icon settles")], timeout: 1.5)
        XCTAssertTrue(Self.hasInk(back), "nothing is drawn where the way back is pressed")
    }

    /// Whether anything but one flat colour is on screen where `element` is.
    @MainActor
    private static func hasInk(_ element: XCUIElement) -> Bool {
        guard let image = element.screenshot().image.cgImage,
              let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * image.height)
        return (0..<3).contains { channel in
            let values = stride(from: channel, to: context.bytesPerRow * image.height, by: 4).map { bytes[$0] }
            return Int(values.max() ?? 0) - Int(values.min() ?? 0) > 40
        }
    }
}
