import Foundation
import XCTest
@testable import HexChess

/// Days in a row the daily puzzle was solved: one more each day it is, nothing after a day missed
/// or a solution shown, and a day counted once however often its puzzle is opened.
@MainActor
final class PuzzleStreakTests: XCTestCase {
    private func solved(_ days: Int...) -> PuzzleStreak {
        var streak = PuzzleStreak()
        for day in days { streak.solve(on: day) }
        return streak
    }

    func testEachDaySolvedInARowAddsOne() {
        let streak = solved(1, 2, 3)
        XCTAssertEqual(streak.count(on: 3), 3)
        XCTAssertEqual(streak.result(on: 3), .solved)
    }

    /// The next day, the streak is still there until that day's puzzle is solved or missed.
    func testTheStreakWaitsADayForTheNextPuzzle() {
        let streak = solved(1, 2, 3)
        XCTAssertEqual(streak.count(on: 4), 3)
        XCTAssertNil(streak.result(on: 4))
        XCTAssertEqual(streak.count(on: 5), 0, "day 4 was missed")
    }

    func testAMissedDayStartsItAgain() {
        XCTAssertEqual(solved(1, 2, 4).count(on: 4), 1)
    }

    func testShowingTheSolutionEndsIt() {
        var streak = solved(1, 2)
        streak.reveal(on: 3)
        XCTAssertEqual(streak.count(on: 3), 0)
        XCTAssertEqual(streak.result(on: 3), .revealed)
        streak.solve(on: 4)
        XCTAssertEqual(streak.count(on: 4), 1)
    }

    func testADayCountsOnce() {
        var streak = solved(1, 1)
        XCTAssertEqual(streak.count(on: 1), 1)
        streak.reveal(on: 1)
        XCTAssertEqual(streak.result(on: 1), .solved, "solved first, so solved")
        XCTAssertEqual(streak.count(on: 1), 1)

        streak.reveal(on: 2)
        streak.solve(on: 2)
        XCTAssertEqual(streak.result(on: 2), .revealed, "seen first, so seen")
        XCTAssertEqual(streak.count(on: 2), 0)
    }

    /// A Debug build forgets today's puzzle at launch: to do again, and solving it again leaves the
    /// streak where solving it the first time did.
    func testForgettingADayPutsItsPuzzleBack() {
        var streak = solved(1, 2, 3)
        streak.forget(3)
        XCTAssertNil(streak.result(on: 3))
        XCTAssertEqual(streak.count(on: 3), 2, "the streak as it was before day 3")
        streak.solve(on: 3)
        XCTAssertEqual(streak, solved(1, 2, 3))

        var first = solved(5)
        first.forget(5)
        XCTAssertEqual(first.count(on: 5), 0)
        XCTAssertNil(first.result(on: 5))

        var shown = solved(1, 2)
        shown.reveal(on: 3)
        shown.forget(3)
        XCTAssertNil(shown.result(on: 3))
        XCTAssertEqual(shown.count(on: 3), 0, "a solution shown ended the streak for good")

        var untouched = solved(1, 2)
        untouched.forget(3)
        XCTAssertEqual(untouched, solved(1, 2), "a day still to do is left alone")
    }

    func testANewPlayerHasNone() {
        XCTAssertEqual(PuzzleStreak().count(on: 100), 0)
        XCTAssertNil(PuzzleStreak().result(on: 100))
    }

    func testItIsKeptInUserDefaults() throws {
        let suite = "PuzzleStreakTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.removePersistentDomain(forName: suite)
        XCTAssertEqual(defaults.puzzleStreak, PuzzleStreak())

        defaults.puzzleStreak = solved(7, 8)
        XCTAssertEqual(defaults.puzzleStreak, solved(7, 8))
        XCTAssertEqual(defaults.puzzleStreak.count(on: 9), 2)
    }
}
