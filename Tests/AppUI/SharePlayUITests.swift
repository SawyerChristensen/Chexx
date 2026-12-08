import XCTest
import HexChessUI

/// SharePlay on a made-up FaceTime call (`PretendCall`), where Ada joins whatever is started: the
/// simulator has no FaceTime.
final class SharePlayUITests: HexChessUITestCase {

    /// Off a call there is no SharePlay; on one it is on the main menu, and one press ends at the
    /// board against whoever joins.
    @MainActor
    func testOnePressOnACallEndsAtTheBoard() {
        var app = launchApp()
        XCTAssertTrue(element(A11y.Menu.singlePlayer, in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertFalse(element(A11y.Menu.sharePlay, in: app).exists)
        app.terminate()

        app = launchApp(extraArguments: ["-uiTestingFaceTimeCall"])
        let sharePlay = element(A11y.Menu.sharePlay, in: app)
        XCTAssertTrue(sharePlay.waitForExistence(timeout: Self.timeout))
        sharePlay.tap()

        XCTAssertTrue(element(A11y.SharePlay.status, in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(element(A11y.Game.board, in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(element(A11y.Online.opponent, in: app).waitForExistence(timeout: Self.timeout))

        // Out of the game, to the main menu, where SharePlay is.
        element(A11y.Game.back, in: app).tap()
        XCTAssertTrue(element(A11y.Menu.sharePlay, in: app).waitForExistence(timeout: Self.timeout))
    }

    /// Opened by FaceTime's Join, the app goes to the friend's game with nothing pressed.
    @MainActor
    func testAFriendsGameOpensByItself() {
        let app = launchApp(extraArguments: ["-uiTestingFaceTimeJoin"])
        XCTAssertTrue(element(A11y.Game.board, in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(element(A11y.Online.opponent, in: app).waitForExistence(timeout: Self.timeout))
    }
}
