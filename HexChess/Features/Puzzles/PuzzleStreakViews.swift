import HexChessUI
import SwiftUI

/// The flame at the top of the Puzzles tab, with the days in a row solved. The flame is always
/// orange; the badge around it glows once today's puzzle is solved, and is grey while it is
/// still to do and the streak is waiting on it.
struct StreakBadge: View {
    let count: Int
    let isLit: Bool

    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "flame.fill")
                .foregroundStyle(Color.orange)
                .symbolEffect(.bounce, value: lowMotionEnabled ? 0 : count)
            Text(count, format: .number)
                .foregroundStyle(Color.primary)
                .contentTransition(.numericText(value: Double(count)))
        }
        .font(.system(size: 20, weight: .bold, design: .serif))
        .monospacedDigit()
        // Room around the flame and the number, so the capsule does not hug them.
        .padding(.horizontal, 20)
        .frame(height: 42)
        .background(isLit ? Color.orange.opacity(0.15) : Color.secondary.opacity(0.12), in: Capsule())
        .animation(lowMotionEnabled ? nil : .snappy, value: count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Puzzle streak: \(count)"))
        .accessibilityIdentifier(A11y.Puzzle.streak)
    }
}

/// Under the board once the day's puzzle is done: the streak it made, when the next puzzle comes,
/// and, until the player has them, an offer of a reminder each morning.
struct PuzzleFinishedNote: View {
    let isSolved: Bool
    /// Days in a row, today's included.
    let streak: Int

    @AppStorage(SettingsKey.dailyPuzzleReminderEnabled.name) private var reminderEnabled = false
    /// The player said no to notifications, here or in the system's Settings: no use offering.
    @State private var notificationsDenied = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // The headline and, under it, when the next puzzle comes: no more, since the status over
        // it has already said how the puzzle went.
        VStack(spacing: 14) {
            headline
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Color.primary)
            if reminderEnabled || notificationsDenied {
                countdown
            } else {
                remindMe
            }
        }
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        // A little more room under the status ("Checkmate!") than the board's footer leaves.
        .padding(.top, 4)
        .onAppear {
            NotificationManager.authorizationStatus { status in
                notificationsDenied = status == .denied
            }
        }
    }

    @ViewBuilder
    private var headline: some View {
        if !isSolved {
            Text("Come back tomorrow for a new puzzle!")
        } else if streak >= 2 {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(Color.orange)
                Text("\(streak)-day streak!")
            }
        } else {
            Text("Your streak starts today!")
        }
    }

    /// Counts down to midnight, when the next puzzle is set.
    private var countdown: some View {
        Text("New puzzle in \(Text(timerInterval: Date.now...PuzzleSession.nextPuzzleTime(), countsDown: true))")
            .font(.system(.callout, design: .serif))
            .monospacedDigit()
            .foregroundStyle(Color.secondary)
    }

    private var remindMe: some View {
        Button(action: turnOnReminders) {
            Label("Remind me when it's ready", systemImage: "bell.fill")
                .font(.system(.callout, design: .serif).weight(.semibold))
                .foregroundStyle(MenuButtonLabel.outlinedText(colorScheme))
                .lineLimit(1)
                .padding(.horizontal, 22)
                .frame(height: 36)
                .background(
                    HexagonEdgeRectangleShape()
                        .stroke(Color.accentColor, lineWidth: 1.5))
                .contentShape(HexagonEdgeRectangleShape())
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Puzzle.remindMe)
    }

    /// Asks for the system's permission first; refused, the offer goes and the countdown shows.
    private func turnOnReminders() {
        NotificationManager.requestAuthorization { granted in
            guard granted else {
                notificationsDenied = true
                return
            }
            reminderEnabled = true
            Task { await PuzzleReminders.refresh() }
        }
    }
}
