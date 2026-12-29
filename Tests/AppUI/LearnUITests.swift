import XCTest
import HexChessUI

/// The Learn tab: the rules as a book. Where the screen stands upright (a phone, an iPad held
/// upright) its pages scroll in one column (`ScrollReader`); on an iPad on its side two facing
/// pages are turned a leaf at a time (`CurlReader`), as Books turns them.
final class LearnUITests: HexChessUITestCase {

    /// Upright, the rules scroll: there are no turn buttons, a swipe up moves on, and the table of
    /// contents jumps straight to a page and back.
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

    /// A piece's page has a board with the piece alone on it, every tile it may go to lit
    /// (`LessonBoard`): a tap on one sends it there, and the tiles it may go to from there light up.
    @MainActor
    func testAPieceGoesToTheLitTileTapped() {
        let app = openLearn()
        // Page 2 is the rook's, standing on f6 with the file lit above and below it.
        let page = element(A11y.Learn.page(2), in: app)
        let f9 = page.buttons[A11y.Board.tile("f9")]
        var swipes = 0
        while !(f9.exists && f9.isHittable) && swipes < 6 {
            app.windows.firstMatch.swipeUp(velocity: .slow)
            swipes += 1
        }
        require(f9, "f9, lit above the rook")
        XCTAssertFalse(page.buttons[A11y.Board.tile("f6")].exists, "the rook's own tile is not lit")

        f9.tap()
        require(page.buttons[A11y.Board.tile("f6")], "f6, lit below the rook once it is on f9")
        XCTAssertFalse(page.buttons[A11y.Board.tile("f9")].exists, "the rook's new tile is not lit")
    }

    /// The piece is picked up as a game's is: a tap lifts it, a second puts it down, and picked up,
    /// a tap on one of its tiles sends it there.
    @MainActor
    func testATapPicksThePieceUpAsInAGame() {
        let app = openLearn()
        let page = element(A11y.Learn.page(2), in: app)
        let rook = page.otherElements[A11y.Board.tile("f6")]
        let f9 = page.buttons[A11y.Board.tile("f9")]
        var swipes = 0
        while !(f9.exists && f9.isHittable) && swipes < 6 {
            app.windows.firstMatch.swipeUp(velocity: .slow)
            swipes += 1
        }
        require(rook, "the rook, on f6")
        XCTAssertFalse(rook.isSelected, "not picked up until touched")

        rook.tap()
        XCTAssertTrue(rook.isSelected, "picked up")
        rook.tap()
        XCTAssertFalse(rook.isSelected, "put down by a second tap")

        rook.tap()
        XCTAssertTrue(rook.isSelected)
        f9.tap()
        let moved = page.otherElements[A11y.Board.tile("f9")]
        require(moved, "the rook, on f9")
        XCTAssertFalse(moved.isSelected, "put down once it has gone")
    }

    /// The pawn's page has two pawns, one a step from the end of its file: sent there, it asks what
    /// it becomes, and is that piece. On an iPad on its side, the leaf turned away and back, it is a
    /// pawn a step from the end again.
    @MainActor
    func testAPromotedPawnStartsAgainOnceItsPageIsTurnedAway() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "only an iPad is held on its side")
        let app = openLearn()
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        expectOnScreen(1, in: app)

        // Pages 7 and 8 face each other: the pawn's, and part 3.
        turnWithContents(to: 8, in: app)
        expectOnScreen(7, in: app)
        let end = element(A11y.Learn.page(7), in: app).buttons[A11y.Board.tile("d9")]
        require(end, "d9, lit over the pawn a step from the end of its file")
        end.tap()
        let queen = element(A11y.Board.promotion("queen"), in: app)
        require(queen, "the question of what the pawn becomes")
        queen.tap()
        XCTAssertTrue(queen.waitForNonExistence(timeout: 5), "answered, the question goes")
        require(element(A11y.Learn.page(7), in: app).buttons[A11y.Board.tile("f6")], "the other pawn's tiles, lit again")
        XCTAssertFalse(element(A11y.Learn.page(7), in: app).buttons[A11y.Board.tile("d9")].exists, "a queen on d9, which goes nowhere")

        app.buttons[A11y.Learn.previousPage].tap()
        expectOnScreen(5, in: app)
        app.buttons[A11y.Learn.nextPage].tap()
        expectOnScreen(7, in: app)
        require(element(A11y.Learn.page(7), in: app).buttons[A11y.Board.tile("d9")], "d9 lit again, over a pawn")
    }

    /// Part 3's board is a game the reader plays both sides of (`PracticeBoard`): White moves, then
    /// Black, on a board that never turns, White's side staying at the foot; and a swipe that
    /// starts on an empty tile still scrolls the page.
    @MainActor
    func testPartThreeIsAGameForBothSidesThatNeverTurns() {
        let app = openLearn()
        turnWithContents(to: 8, in: app)
        let page = element(A11y.Learn.page(8), in: app)
        // Of any kind: only a tile a touch does something on is a button (`BoardAccessibility`).
        func tile(_ name: String) -> XCUIElement {
            page.descendants(matching: .any)[A11y.Board.tile(name)]
        }
        var swipes = 0
        while !(tile("e7").exists && tile("e7").isHittable && tile("e4").isHittable) && swipes < 6 {
            // Over the text, above the board, which takes a touch itself.
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
            swipes += 1
        }
        require(tile("e4"), "White's pawn on e4")
        let whiteFoot = tile("e4").frame.midY
        XCTAssertGreaterThan(whiteFoot, tile("e7").frame.midY, "White's side at the foot")

        tile("e4").tap()
        XCTAssertTrue(tile("e4").isSelected, "White, to move, picks up a pawn")
        tile("e5").tap()
        XCTAssertFalse(tile("e4").isSelected, "the pawn has gone to e5")

        tile("e7").tap()
        XCTAssertTrue(tile("e7").isSelected, "Black, to move next, picks up a pawn on the same board")
        tile("e6").tap()
        XCTAssertGreaterThan(tile("e5").frame.midY, tile("e6").frame.midY, "the board has not turned for Black")

        tile("f5").tap()
        XCTAssertTrue(tile("f5").isSelected, "Black has moved: White is to move again")
        XCTAssertEqual(tile("e4").frame.midY, whiteFoot, accuracy: 1, "the board never turns")

        // Put down, the board takes a touch only on the pieces that may move: a swipe that starts
        // on an empty tile scrolls the column, back towards the pages before.
        tile("f5").tap()
        XCTAssertFalse(tile("f5").isSelected, "put down by a second tap")
        // A swipe, as the other tests scroll: a synthesized press and drag never moved the column
        // here, though a finger's does.
        tile("f6").swipeDown(velocity: .slow)
        XCTAssertGreaterThan(tile("e4").frame.midY, whiteFoot + 20, "a swipe from an empty tile scrolls the page")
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

    /// A tap near the trailing or leading side of the screen, a quarter of the way down: on the
    /// text, above a piece's board, whose lit tiles take a tap themselves (`LessonBoard`).
    @MainActor
    private func tapSide(trailing: Bool, in app: XCUIApplication) {
        app.windows.firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: trailing ? 0.9 : 0.1, dy: 0.25))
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
