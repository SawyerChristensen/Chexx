import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// The week of morning reminders: one a day at nine, none that has passed or whose puzzle is done,
/// each about its own day's puzzle, and the streak named only on a day it is still going.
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

    private func plan(at now: Date, _ streak: PuzzleStreak = PuzzleStreak()) -> [PuzzleReminders.Reminder] {
        PuzzleReminders.plan(from: now, calendar: calendar, puzzles: puzzles, streak: streak)
    }

    private func day(of date: Date) -> Int {
        DailyPuzzles.day(for: date, in: calendar.timeZone)
    }

    func testOneEachMorningForAWeek() throws {
        let now = try time(4, 8)
        let reminders = plan(at: now)
        XCTAssertEqual(reminders.count, 7)
        XCTAssertEqual(reminders.first?.time, try time(4, 9), "this morning's, still to come")
        XCTAssertEqual(reminders.last?.time, try time(10, 9))
        XCTAssertEqual(reminders.map(\.day), Array(day(of: now)..<day(of: now) + 7))
        for reminder in reminders {
            let puzzle = puzzles[DailyPuzzles.index(for: reminder.time, in: calendar.timeZone, count: puzzles.count)]
            XCTAssertEqual(reminder.solver, puzzle.solver)
            XCTAssertEqual(reminder.goal, puzzle.goal)
        }
    }

    func testNoneForAMorningThatHasPassed() throws {
        let reminders = plan(at: try time(4, 10))
        XCTAssertEqual(reminders.first?.time, try time(5, 9))
        XCTAssertEqual(reminders.count, 6)
    }

    func testNoneForADayAlreadyDone() throws {
        let now = try time(4, 7)
        var streak = PuzzleStreak()
        streak.reveal(on: day(of: now))
        XCTAssertEqual(plan(at: now, streak).first?.time, try time(5, 9))
    }

    /// Solved today: tomorrow's reminder is about keeping the streak, and the days after, when it
    /// will have ended if tomorrow's is missed, are not.
    func testTomorrowsNamesTheStreak() throws {
        let now = try time(4, 20)
        let today = day(of: now)
        var streak = PuzzleStreak()
        for day in today - 2...today { streak.solve(on: day) }

        let reminders = plan(at: now, streak)
        XCTAssertEqual(reminders.map(\.streak), [3, 0, 0, 0, 0, 0])
        XCTAssertEqual(reminders[0].title, "Keep your 3-day streak going")
        XCTAssertEqual(reminders[1].title, "Your daily puzzle is ready")
    }

    /// Solved yesterday and not yet today: this morning's is about the streak.
    func testThisMorningsNamesYesterdaysStreak() throws {
        let now = try time(4, 7)
        var streak = PuzzleStreak()
        streak.solve(on: day(of: now) - 2)
        streak.solve(on: day(of: now) - 1)
        XCTAssertEqual(plan(at: now, streak).prefix(2).map(\.streak), [2, 0])
    }

    func testTheTextSaysWhoseMoveAndWhatToFind() throws {
        let reminder = PuzzleReminders.Reminder(day: 0, time: .now, solver: .black, goal: .mate, streak: 0)
        XCTAssertEqual(reminder.body, "Black to move. Can you find the checkmate?")
        let other = PuzzleReminders.Reminder(day: 0, time: .now, solver: .white, goal: .material, streak: 1)
        XCTAssertEqual(other.body, "White to move. Can you win material?")
        XCTAssertEqual(other.title, "Your daily puzzle is ready", "one day is not a streak to keep yet")
    }

    func testNoneWithoutPuzzles() throws {
        XCTAssertEqual(PuzzleReminders.plan(from: try time(4, 8), calendar: calendar, puzzles: [], streak: PuzzleStreak()), [])
    }
}
