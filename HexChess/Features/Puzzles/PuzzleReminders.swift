import Foundation
import HexChessCore
import HexChessFormats
import UserNotifications

/// A notification in the morning that the day's puzzle is ready, when the player has turned them on
/// (`SettingsKey.dailyPuzzleReminderEnabled`), and never so many as to annoy (Sawyer, December 2026).
///
/// With a streak, every morning there is one to keep, and once more the morning after a day was
/// missed and it ended, to start another. Without one, a single morning, the day after they were
/// turned on, and then none until a puzzle is solved. Each is written for its own puzzle, whose
/// move it is and what to find. They are planned again whenever the app comes to the front and a
/// puzzle is finished, so a day already done is never announced. Tapping one opens the Puzzles tab
/// (`AppDelegate`).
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
        /// The streak ended the day before: this one, the last, asks for another.
        var streakEnded = false
    }

    /// The hour, on the player's clock, that each day's reminder comes at.
    static let hour = 9
    /// Every reminder's identifier starts with this, so they can be told from other notifications.
    nonisolated static let identifierPrefix = "dailyPuzzle."

    /// The reminders still to come, each at `hour`: none that has passed, and none for a day whose
    /// puzzle is done.
    ///
    /// - Parameter lastPlanned: the last day one was planned for since reminders were turned on, nil
    ///   if none was. It is how a player without a streak is reminded once and not again.
    static func plan(
        from now: Date, calendar: Calendar = .current, puzzles: [DailyPuzzle], streak: PuzzleStreak,
        lastPlanned: Int?
    ) -> [Reminder] {
        guard !puzzles.isEmpty else { return [] }
        let today = DailyPuzzles.day(for: now, in: calendar.timeZone)

        func reminder(on day: Int, streakEnded: Bool = false) -> Reminder? {
            guard streak.result(on: day) == nil,
                  let date = calendar.date(byAdding: .day, value: day - today, to: calendar.startOfDay(for: now)),
                  let time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date),
                  time > now else { return nil }
            let puzzle = puzzles[DailyPuzzles.index(for: time, in: calendar.timeZone, count: puzzles.count)]
            return Reminder(
                day: day, time: time, solver: puzzle.solver, goal: puzzle.goal,
                streak: streak.count(on: day), streakEnded: streakEnded)
        }

        if let lastSolved = streak.lastSolvedDay {
            // The day that would keep the streak, and the one after, by when it has ended unless
            // that puzzle was solved, which plans these again.
            let reminders = [reminder(on: lastSolved + 1), reminder(on: lastSolved + 2, streakEnded: true)]
                .compactMap { $0 }
            if !reminders.isEmpty { return reminders }
        }
        return [reminder(on: lastPlanned ?? today + 1)].compactMap { $0 }
    }

    /// Plans the reminders again, or takes them all away while they are off. Never under
    /// test: no test should leave notifications on a simulator.
    static func refresh(defaults: UserDefaults = .standard, bundle: Bundle = .main) async {
        guard !AppEnvironment.isOffline else { return }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) })
        guard defaults.bool(for: .dailyPuzzleReminderEnabled) else {
            // Turned on again, a player without a streak is reminded once more: they asked.
            defaults.removeObject(for: .dailyPuzzleReminderLastDay)
            return
        }
        let puzzles = await shippedPuzzles(in: bundle)
        let reminders = plan(from: .now, puzzles: puzzles, streak: defaults.puzzleStreak,
                             lastPlanned: defaults.object(forKey: SettingsKey.dailyPuzzleReminderLastDay.name) as? Int)
        if let last = reminders.last { defaults.set(last.day, for: .dailyPuzzleReminderLastDay) }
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
            ? String(localized: "Keep your \(streak)-day streak going!")
            : String(localized: "Your daily puzzle is ready!")
    }

    var body: String {
        if streakEnded { return String(localized: "Solve it to start another streak.") }
        return switch (solver, goal) {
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
