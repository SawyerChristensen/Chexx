import XCTest
import HexChessUI
import HexChessKit

/// Shared setup for the UI tests.
///
/// Every test drives the real app, launched with `-uiTesting`, which puts it in an offline mode:
/// Firebase is never configured, Game Center sign-in is skipped, push registration is skipped, and
/// saved games are written to a subfolder of Documents instead of alongside a real player's saves.
/// See `AppEnvironment` in the app target.
///
/// Without that mode these tests would need a network, would raise a notification permission
/// prompt on first launch, would leave a real anonymous Firebase account behind, and would
/// overwrite whatever game the person using the simulator had in progress.
class HexChessUITestCase: XCTestCase {

    /// Generous, because a cold launch of this app builds the whole SpriteKit board.
    static let timeout: TimeInterval = 30

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches the app in offline test mode.
    ///
    /// - Parameters:
    ///   - resetState: clears saved games and the app's own UserDefaults keys first. Pass `false`
    ///     to inherit the previous launch's state, which is how persistence is tested.
    ///   - extraArguments: further `AppEnvironment.LaunchArgument` raw values.
    @MainActor
    @discardableResult
    func launchApp(resetState: Bool = true, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        if resetState {
            app.launchArguments.append("-uiTestingResetSavedGames")
        }
        app.launchArguments.append(contentsOf: extraArguments)
        app.launch()
        return app
    }

    /// Finds an element by identifier regardless of the element type SwiftUI gave it.
    ///
    /// What an identified view surfaces as is not reliably guessable: the SpriteKit board comes
    /// through as `.other`, while the move-history strip is a `ScrollView`. Matching on identifier
    /// alone keeps these tests from encoding SwiftUI's choices, which is not behavior worth
    /// pinning.
    @MainActor
    func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// A tile of the SwiftUI board, such as "f5".
    @MainActor
    func tile(_ name: String, in app: XCUIApplication) -> XCUIElement {
        element(A11y.Board.tile(name), in: app)
    }

    /// Picks up the piece on one tile and puts it down on another.
    @MainActor
    func tap(_ from: String, then to: String, in app: XCUIApplication) {
        tile(from, in: app).tap()
        tile(to, in: app).tap()
    }

    /// Flips a SwiftUI `Toggle`.
    ///
    /// `element.tap()` taps the centre of the element's frame, and a `Toggle` carrying an
    /// accessibility identifier spans its label *and* its switch — so the centre lands on the
    /// label, and tapping a SwiftUI Toggle's label does not flip it. The switch sits at the
    /// trailing edge, so tap there instead.
    @MainActor
    func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    /// Waits until `element` reports a different value than `original`, so a toggle assertion
    /// does not race the SwiftUI update.
    @MainActor
    func waitForValueChange(
        of element: XCUIElement,
        from original: String?,
        timeout: TimeInterval = HexChessUITestCase.timeout,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let changed = expectation(description: "value of \(element) changed")
        let poll = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { timer in
            if element.value as? String != original {
                timer.invalidate()
                changed.fulfill()
            }
        }
        let result = XCTWaiter.wait(for: [changed], timeout: timeout)
        poll.invalidate()
        XCTAssertEqual(
            result, .completed,
            "value stayed \(original ?? "nil") for \(Int(timeout))s",
            file: file, line: line
        )
    }

    /// Waits for an element, failing the test with a useful message instead of a bare timeout.
    @MainActor
    func require(
        _ element: XCUIElement,
        _ description: String,
        timeout: TimeInterval = HexChessUITestCase.timeout,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForExistence(timeout: timeout),
            "expected \(description) to appear within \(Int(timeout))s",
            file: file, line: line
        )
    }
}
