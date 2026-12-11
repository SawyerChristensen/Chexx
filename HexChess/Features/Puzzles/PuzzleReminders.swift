import Foundation
import HexChessCore
import HexChessFormats
import UserNotifications

/// A notification each morning that the day's puzzle is ready, a week ahead, when the player has
/// turned them on (`SettingsKey.dailyPuzzleReminderEnabled`).
///
/// Each is written for its own puzzle, whose move it is and what to find, and for the streak when
/// there is one to keep. They are planned again whenever the app comes to the front and a puzzle
/// is finished, so a day already done is never announced, and a player who stops opening the app
/// stops hearing from it after a week. Tapping one opens the Puzzles tab (`AppDelegate`).
enum PuzzleReminders {
    /// What one reminder says, and when.
    struct Reminder: Equatable {
        /// As `DailyPuzzles.day(for:)` counts them.
        let day: Int
        let time: Date
        let solver: Side
        let goal: DailyPuzzle.Goal
        /// The streak the day's puzzle would add to, or 0 if there is none by then.
        let streak: Int
    }

    /// The hour, on the player's clock, that each day's reminder comes at.
    static let hour = 9
    static let daysAhead = 7
    /// Every reminder's identifier starts with this, so they can be told from other notifications.
    nonisolated static let identifierPrefix = "dailyPuzzle."

    /// The reminders still to come over the next week: each day's at `hour`, but none that has
    /// passed, and none for a day whose puzzle is done.
    static func plan(
        from now: Date, calendar: Calendar = .current, puzzles: [DailyPuzzle], streak: PuzzleStreak
    ) -> [Reminder] {
        guard !puzzles.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)
        return (0..<daysAhead).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today),
                  let time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date),
                  time > now else { return nil }
            let day = DailyPuzzles.day(for: time, in: calendar.timeZone)
            guard streak.result(on: day) == nil else { return nil }
            let index = DailyPuzzles.index(for: time, in: calendar.timeZone, count: puzzles.count)
            return Reminder(
                day: day, time: time, solver: puzzles[index].solver, goal: puzzles[index].goal,
                streak: streak.count(on: day))
        }
    }

    /// Plans the week's reminders again, or takes them all away while they are off. Never under
    /// test: no test should leave notifications on a simulator.
    static func refresh(defaults: UserDefaults = .standard, bundle: Bundle = .main) async {
        guard !AppEnvironment.isOffline else { return }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) })
        guard defaults.bool(for: .dailyPuzzleReminderEnabled) else { return }
        let puzzles = await shippedPuzzles(in: bundle)
        let reminders = plan(from: .now, puzzles: puzzles, streak: defaults.puzzleStreak)
        for reminder in reminders {
            try? await center.add(reminder.request)
        }
    }

    /// The shipped puzzles, read off the main thread: a year of them took 16 ms of it in a launch
    /// trace on an iPhone 17 (December 2026), each time the app came to the front, and at launch
    /// as the launch animation was about to begin.
    @concurrent
    private static func shippedPuzzles(in bundle: Bundle) async -> [DailyPuzzle] {
        PuzzleSession.shipped(in: bundle)
    }
}

extension PuzzleReminders.Reminder {
    var title: String {
        streak >= 2
            ? String(localized: "Keep your \(streak)-day streak going")
            : String(localized: "Your daily puzzle is ready")
    }

    var body: String {
        switch (solver, goal) {
        case (.white, .mate): String(localized: "White to move. Can you find the checkmate?")
        case (.black, .mate): String(localized: "Black to move. Can you find the checkmate?")
        case (.white, .material): String(localized: "White to move. Can you win material?")
        case (.black, .material): String(localized: "Black to move. Can you win material?")
        }
    }

    fileprivate var request: UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = UNNotificationSound(named: UNNotificationSoundName(NotificationManager.Sound.win.rawValue))
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: time)
        return UNNotificationRequest(
            identifier: PuzzleReminders.identifierPrefix + String(day), content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }
}
