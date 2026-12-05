import XCTest
import HexChessUI

/// The Learn tab: the rules as a book. Where the screen stands upright (a phone, an iPad held
/// upright) its pages scroll in one column (`ScrollReader`); on an iPad on its side two facing
/// pages are turned a leaf at a time (`CurlReader`), as Books turns them.
final class LearnUITests: HexChessUITestCase {

    /// Upright, the rules scroll: there are no turn buttons, a swipe up moves on, and the table of
    /// contents scrolls straight to a page and back.
    @MainActor
    func testUprightThePagesScroll() {
        let app = openLearn()
        expectOnScreen(1, in: app)
        XCTAssertFalse(isOffered(app.buttons[A11y.Learn.previousPage]), "a column that scrolls is not turned")
        XCTAssertFalse(isOffered(app.buttons[A11y.Learn.nextPage]), "a column that scrolls is not turned")

        var swipes = 0
        while isOnScreen(1, in: app) && swipes < 4 {
            app.windows.firstMatch.swipeUp()
            swipes += 1
        }
        XCTAssertFalse(isOnScreen(1, in: app), "swiping up should scroll page 1 away")

        turnWithContents(to: 9, in: app)
        expectOnScreen(9, in: app)
        turnWithContents(to: 1, in: app)
        expectOnScreen(1, in: app)
        XCTAssertFalse(isOnScreen(9, in: app), "page 9 should have scrolled away")
    }

    /// On its side, an iPad shows two facing pages and turns a leaf at a time: by a swipe, a tap
    /// near either side, the buttons at the foot of the book, and the table of contents. Turned
    /// upright again, it scrolls from the page it was on. A phone stays upright.
    @MainActor
    func testOnItsSideAnIPadTurnsThePages() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "only an iPad is held on its side")
        let app = openLearn()
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }

        expectOnScreen(1, in: app)
        expectOnScreen(2, in: app)
        XCTAssertFalse(isOffered(app.buttons[A11y.Learn.previousPage]), "there is no way back from the first pages")

        element(A11y.Learn.page(2), in: app).swipeLeft()
        expectOnScreen(3, in: app)
        expectOnScreen(4, in: app)
        XCTAssertFalse(isOnScreen(1, in: app), "pages 1 and 2 should have turned away")

        tapSide(trailing: true, in: app)
        expectOnScreen(5, in: app)

        tapSide(trailing: false, in: app)
        expectOnScreen(3, in: app)

        require(app.buttons[A11y.Learn.nextPage], "the way on")
        app.buttons[A11y.Learn.nextPage].tap()
        expectOnScreen(5, in: app)
        require(app.buttons[A11y.Learn.previousPage], "the way back")
        app.buttons[A11y.Learn.previousPage].tap()
        expectOnScreen(3, in: app)

        turnWithContents(to: 9, in: app)
        expectOnScreen(9, in: app)
        XCTAssertFalse(isOnScreen(3, in: app), "page 3 should have turned away")
        XCTAssertFalse(isOffered(app.buttons[A11y.Learn.nextPage]), "there is no way on from the last page")

        turnWithContents(to: 8, in: app)
        expectOnScreen(8, in: app)
        app.buttons[A11y.Learn.previousPage].tap()
        expectOnScreen(5, in: app)
        XCUIDevice.shared.orientation = .portrait
        expectOnScreen(5, in: app)
        XCTAssertFalse(isOffered(app.buttons[A11y.Learn.nextPage]), "upright, the pages scroll again")
    }

    // MARK: - Helpers

    @MainActor
    private func openLearn() -> XCUIApplication {
        let app = launchApp()
        // An iPad's tab bar has the Learn tab's button twice; the one to press is on screen.
        let tabs = app.buttons.matching(identifier: A11y.Tab.learn)
        require(tabs.firstMatch, "the Learn tab")
        (tabs.allElementsBoundByIndex.first { $0.isHittable } ?? tabs.firstMatch).tap()
        require(element(A11y.Learn.page(1), in: app), "the first page")
        return app
    }

    /// Only the lines outside "2. Piece Movement" (pages 1, 8 and 9) can be found: the system menu
    /// drops the identifiers of the lines in a section.
    @MainActor
    private func turnWithContents(to number: Int, in app: XCUIApplication) {
        let contents = app.buttons[A11y.Learn.contents]
        let entry = app.buttons[A11y.Learn.entry(number)]
        require(contents, "the table of contents")
        // A tap while a leaf is still settling from the last turn can go unheard; a reader taps again.
        for _ in 0..<3 where !entry.exists {
            contents.tap()
            _ = entry.waitForExistence(timeout: 5)
        }
        require(entry, "page \(number)'s line in the table of contents")
        entry.tap()
    }

    /// A tap near the trailing or leading side of the screen, halfway down.
    @MainActor
    private func tapSide(trailing: Bool, in app: XCUIApplication) {
        app.windows.firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: trailing ? 0.9 : 0.1, dy: 0.5))
            .tap()
    }

    /// Whether page `number` is being read: on screen where a tap reaches it. A page scrolled away
    /// or turned over may still be found by these tests, so being found is not enough.
    @MainActor
    private func isOnScreen(_ number: Int, in app: XCUIApplication) -> Bool {
        let page = element(A11y.Learn.page(number), in: app)
        return page.exists && page.isHittable
    }

    /// Whether a turn button is there to press: at either end of the book it is hidden and does
    /// nothing, though these tests may still find it, and where the pages scroll there is none.
    @MainActor
    private func isOffered(_ button: XCUIElement) -> Bool {
        button.exists && button.isEnabled && button.isHittable
    }

    /// Waits for page `number` to come on screen, as a turn or a scroll settles.
    @MainActor
    private func expectOnScreen(_ number: Int, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(10)
        while !isOnScreen(number, in: app) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertTrue(isOnScreen(number, in: app), "expected page \(number) on screen", file: file, line: line)
    }
}
