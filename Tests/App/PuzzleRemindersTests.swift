import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// The morning reminders, at nine: every day of a streak, once more the day after it ended, and once
/// for a player without one; none that has passed or whose puzzle is done.
@MainActor
final class PuzzleRemindersTests: XCTestCase {
    private var calendar = Calendar(identifier: .gregorian)
    private var puzzles: [DailyPuzzle] = []

    override func setUpWithError() throws {
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Amsterdam"))
        puzzles = PuzzleSession.shipped()
        XCTAssertFalse(puzzles.isEmpty)
    }

    private func time(_ day: Int, _ hour: Int) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)))
    }

    private func plan(at now: Date, _ streak: PuzzleStreak = PuzzleStreak(), lastPlanned: Int? = nil) -> [PuzzleReminders.Reminder] {
        PuzzleReminders.plan(from: now, calendar: calendar, puzzles: puzzles, streak: streak, lastPlanned: lastPlanned)
    }

    private func day(of date: Date) -> Int {
        DailyPuzzles.day(for: date, in: calendar.timeZone)
    }

    /// Never a streak: the day after, and then never again, however often the app is opened.
    func testWithoutAStreakOnceTheDayAfter() throws {
        let now = try time(4, 8)
        let reminders = plan(at: now)
        XCTAssertEqual(reminders.map(\.time), [try time(5, 9)])
        let reminder = try XCTUnwrap(reminders.first)
        XCTAssertEqual(reminder.day, day(of: now) + 1)
        XCTAssertFalse(reminder.streakEnded, "there was no streak to end")
        let puzzle = puzzles[DailyPuzzles.index(for: reminder.time, in: calendar.timeZone, count: puzzles.count)]
        XCTAssertEqual(reminder.solver, puzzle.solver)
        XCTAssertEqual(reminder.goal, puzzle.goal)

        XCTAssertEqual(plan(at: try time(5, 8), lastPlanned: reminder.day), reminders, "still to come: the same one")
        XCTAssertEqual(plan(at: try time(5, 10), lastPlanned: reminder.day), [])
        XCTAssertEqual(plan(at: try time(20, 8), lastPlanned: reminder.day), [])
    }

    func testNoneForADayAlreadyDone() throws {
        let now = try time(4, 7)
        var streak = PuzzleStreak()
        streak.reveal(on: day(of: now))
        XCTAssertEqual(plan(at: now, streak, lastPlanned: day(of: now)), [])
    }

    /// Solved today: tomorrow's is about keeping the streak, and the day after's, if tomorrow's
    /// puzzle is missed, about starting another. Then no more.
    func testAStreakToKeepThenAnotherToStart() throws {
        let now = try time(4, 20)
        let today = day(of: now)
        var streak = PuzzleStreak()
        for day in today - 2...today { streak.solve(on: day) }

        let reminders = plan(at: now, streak)
        XCTAssertEqual(reminders.map(\.time), [try time(5, 9), try time(6, 9)])
        XCTAssertEqual(reminders.map(\.streak), [3, 0])
        XCTAssertEqual(reminders.map(\.streakEnded), [false, true])
        XCTAssertEqual(reminders[0].title, "Keep your 3-day streak going!")
        XCTAssertEqual(reminders[1].title, "Your daily puzzle is ready!")
        XCTAssertEqual(reminders[1].body, "Solve it to start another streak.")

        XCTAssertEqual(plan(at: try time(5, 10), streak, lastPlanned: today + 2), [reminders[1]])
        XCTAssertEqual(plan(at: try time(6, 10), streak, lastPlanned: today + 2), [])
        XCTAssertEqual(plan(at: try time(15, 8), streak, lastPlanned: today + 2), [])
    }

    /// Solved yesterday and not yet today: this morning's is about the streak.
    func testThisMorningsNamesYesterdaysStreak() throws {
        let now = try time(4, 7)
        var streak = PuzzleStreak()
        streak.solve(on: day(of: now) - 2)
        streak.solve(on: day(of: now) - 1)
        let reminders = plan(at: now, streak)
        XCTAssertEqual(reminders.map(\.time), [try time(4, 9), try time(5, 9)])
        XCTAssertEqual(reminders.map(\.streak), [2, 0])
    }

    /// Shown today's answer, which ends the streak at once: tomorrow's asks for another.
    func testAStreakEndedByBeingShownTheAnswer() throws {
        let now = try time(4, 12)
        var streak = PuzzleStreak()
        streak.solve(on: day(of: now) - 1)
        streak.reveal(on: day(of: now))
        let reminders = plan(at: now, streak)
        XCTAssertEqual(reminders.map(\.time), [try time(5, 9)])
        XCTAssertEqual(reminders.map(\.streakEnded), [true])
    }

    /// Reminded for the last time, then a puzzle solved: there is a streak to keep again.
    func testSolvingAgainBringsThemBack() throws {
        let now = try time(20, 12)
        var streak = PuzzleStreak()
        streak.solve(on: day(of: now) - 10)
        XCTAssertEqual(plan(at: now, streak, lastPlanned: day(of: now) - 8), [])
        streak.solve(on: day(of: now))
        XCTAssertEqual(plan(at: now, streak, lastPlanned: day(of: now) - 8).map(\.time), [try time(21, 9), try time(22, 9)])
    }

    /// Turned on long after a streak ended (so none planned since): once, as for anyone without one.
    func testTurnedOnLongAfterAStreak() throws {
        let now = try time(20, 12)
        var streak = PuzzleStreak()
        streak.solve(on: day(of: now) - 10)
        let reminders = plan(at: now, streak)
        XCTAssertEqual(reminders.map(\.time), [try time(21, 9)])
        XCTAssertEqual(reminders.map(\.streakEnded), [false])
    }

    func testTheTextSaysWhoseMoveAndWhatToFind() throws {
        let reminder = PuzzleReminders.Reminder(day: 0, time: .now, solver: .black, goal: .mate, streak: 0)
        XCTAssertEqual(reminder.body, "Black to move. Can you find the checkmate?")
        let other = PuzzleReminders.Reminder(day: 0, time: .now, solver: .white, goal: .material, streak: 1)
        XCTAssertEqual(other.body, "White to move. Can you win material?")
        XCTAssertEqual(other.title, "Your daily puzzle is ready!", "one day is not a streak to keep yet")
    }

    func testNoneWithoutPuzzles() throws {
        XCTAssertEqual(PuzzleReminders.plan(from: try time(4, 8), calendar: calendar, puzzles: [], streak: PuzzleStreak(), lastPlanned: nil), [])
    }
}
