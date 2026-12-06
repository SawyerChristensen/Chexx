import XCTest
import HexChessUI

/// The settings sheet, and whether what it changes survives a relaunch.
///
/// Settings are stored through `@AppStorage`, so these also cover the UserDefaults round trip that
/// the refactor will move behind a typed `SettingsStore` — there are 19 raw keys spread across
/// eight files today, and these tests pin the behavior of the three the sheet exposes first.
final class SettingsUITests: HexChessUITestCase {

    @MainActor
    private func openSettings(resetState: Bool = true) -> XCUIApplication {
        let app = launchApp(resetState: resetState)
        require(app.buttons[A11y.Menu.settings], "the settings icon")
        app.buttons[A11y.Menu.settings].tap()
        return app
    }

    @MainActor
    func testSettingsSheetOpensWithItsToggles() {
        let app = openSettings()

        require(app.switches[A11y.Settings.highlightToggle], "the Show Legal Moves toggle")
        XCTAssertTrue(
            app.switches[A11y.Settings.soundEffectsToggle].exists,
            "expected the Sound Effects toggle"
        )
        XCTAssertTrue(
            app.switches[A11y.Settings.backgroundMusicToggle].exists,
            "expected the Background Music toggle"
        )
        // Usable before any online game: turning it on is what asks for permission to notify.
        XCTAssertTrue(
            app.switches[A11y.Settings.turnNotificationToggle].isEnabled,
            "the Online Turn Notification toggle should be usable from the start"
        )
    }

    @MainActor
    func testTogglingShowLegalMovesChangesItsState() {
        let app = openSettings()

        let toggle = app.switches[A11y.Settings.highlightToggle]
        require(toggle, "the Show Legal Moves toggle")

        // Defaults to on, so this is the one setting whose starting value is known.
        XCTAssertEqual(toggle.value as? String, "1", "Show Legal Moves should default to on")

        flip(toggle)
        waitForValueChange(of: toggle, from: "1")
        XCTAssertEqual(toggle.value as? String, "0")
    }

    /// The sheet's close button must put the menu back. (The Mac's old settings sheet once had a
    /// Close button that did nothing at all.)
    @MainActor
    func testTheCloseButtonDismissesTheSettings() {
        let app = openSettings()

        require(app.switches[A11y.Settings.highlightToggle], "the Show Legal Moves toggle")
        require(app.buttons[A11y.Settings.close], "the settings' close button")
        app.buttons[A11y.Settings.close].tap()

        expectation(
            for: NSPredicate(format: "exists == false"),
            evaluatedWith: app.switches[A11y.Settings.highlightToggle])
        waitForExpectations(timeout: HexChessUITestCase.timeout)
        XCTAssertTrue(app.buttons[A11y.Menu.settings].isHittable, "the gear should be back")
    }

    /// A flipped setting must still be flipped after the app restarts.
    @MainActor
    func testAFlippedSettingSurvivesRelaunch() {
        let app = openSettings(resetState: true)

        let toggle = app.switches[A11y.Settings.highlightToggle]
        require(toggle, "the Show Legal Moves toggle")
        let original = toggle.value as? String

        flip(toggle)
        waitForValueChange(of: toggle, from: original)

        // Relaunch without resetting, so the stored setting carries over.
        let relaunched = openSettings(resetState: false)
        let reopened = relaunched.switches[A11y.Settings.highlightToggle]
        require(reopened, "the Show Legal Moves toggle after relaunch")
        XCTAssertNotEqual(
            reopened.value as? String, original,
            "the setting changed before relaunch did not persist"
        )
    }

    /// Choosing a theme marks its swatch at once, and it is still the one chosen after a relaunch.
    /// That the board and the buttons change colour with it is for a person to look at: XCUITest
    /// cannot read a colour.
    @MainActor
    func testAChosenThemeSurvivesRelaunch() {
        let app = openSettings()

        let beige = app.buttons[A11y.Settings.theme("beige")]
        let green = app.buttons[A11y.Settings.theme("green")]
        require(green, "the green theme's swatch")
        XCTAssertTrue(beige.isSelected, "beige should be chosen until another is")
        XCTAssertFalse(green.isSelected)

        green.tap()
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: green)
        waitForExpectations(timeout: HexChessUITestCase.timeout)
        XCTAssertFalse(beige.isSelected, "only one theme is chosen at a time")

        let relaunched = openSettings(resetState: false)
        let reopened = relaunched.buttons[A11y.Settings.theme("green")]
        require(reopened, "the green theme's swatch after relaunch")
        XCTAssertTrue(reopened.isSelected, "the theme chosen before relaunch did not persist")
    }

    @MainActor
    func testTheLearnTabShowsTheRules() {
        let app = launchApp()

        require(app.buttons[A11y.Tab.learn], "the Learn tab")
        app.buttons[A11y.Tab.learn].tap()

        // The rules are a book; its first page being there and the Play tab going is enough to
        // know they showed, without pinning any of their (localized) prose. `LearnUITests` turns
        // its pages.
        require(element(A11y.Learn.page(1), in: app), "the rules' first page")
        XCTAssertFalse(app.buttons[A11y.Menu.singlePlayer].exists, "the Play tab should be gone")
    }

    /// Signed out and offline, the Profile tab should still open rather than hang waiting on
    /// Firebase — which is exactly what `-uiTesting` is for.
    @MainActor
    func testProfileOpensWhileSignedOutAndOffline() {
        let app = launchApp()

        require(app.buttons[A11y.Tab.profile], "the Profile tab")
        app.buttons[A11y.Tab.profile].tap()

        // The Profile tab takes the Play tab's place, so the menu goes away. Waiting for that is a
        // real signal; counting buttons would pass on the menu's own buttons.
        let menuHidden = expectation(description: "the menu is replaced by the Profile tab")
        let poll = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { timer in
            if !app.buttons[A11y.Menu.singlePlayer].isHittable {
                timer.invalidate()
                menuHidden.fulfill()
            }
        }
        let result = XCTWaiter.wait(for: [menuHidden], timeout: HexChessUITestCase.timeout)
        poll.invalidate()
        XCTAssertEqual(result, .completed, "the Profile tab never replaced the menu")
    }
}
