import HexChessUI
import SwiftUI

/// The flame at the top of the Puzzles tab, with the days in a row solved. The flame is always
/// orange; the badge around it glows once today's puzzle is solved, and is grey while it is
/// still to do and the streak is waiting on it.
///
/// Along the top on iPhone and iPad the badge is drawn over the tabs (`TopCornerStreak`), from its
/// look here, and this one is clear.
struct StreakBadge: View {
    let count: Int
    let isLit: Bool
    /// Drawn clear, where the badge is drawn over the tabs in its place (`TopCorner`): kept for
    /// VoiceOver and to say where it is.
    var isClear = false

    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool

    static let symbol = "flame.fill"
    static let flameColor = Color.orange
    static let fontSize: CGFloat = 20
    static let font = Font.system(size: fontSize, weight: .bold, design: .serif)
    static let spacing: CGFloat = 7
    /// Room either side of the flame and the number, so the capsule does not hug them.
    static let sidePadding: CGFloat = 20
    static let height: CGFloat = 42

    /// The capsule's colour: glowing once today's puzzle is solved, grey before.
    static func tint(isLit: Bool) -> Color {
        isLit ? Color.orange.opacity(0.15) : Color.secondary.opacity(0.12)
    }

    /// The days in a row, uncoloured.
    static func number(_ count: Int) -> some View {
        Text(count, format: .number)
            .font(font)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(count)))
    }

    var body: some View {
        HStack(spacing: Self.spacing) {
            Image(systemName: Self.symbol)
                .font(Self.font)
                .foregroundStyle(isClear ? Color.clear : Self.flameColor)
                .symbolEffect(.bounce, value: lowMotionEnabled ? 0 : count)
            Self.number(count)
                .foregroundStyle(isClear ? Color.clear : Color.primary)
        }
        .padding(.horizontal, Self.sidePadding)
        .frame(height: Self.height)
        .background(isClear ? Color.clear : Self.tint(isLit: isLit), in: Capsule())
        .animation(lowMotionEnabled ? nil : .snappy, value: count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Puzzle streak: \(count)"))
        .accessibilityIdentifier(A11y.Puzzle.streak)
    }
}

/// The streak at the top left of the Puzzles tab, where the trophy and the contents are on the Play
/// and Learn tabs: along the top on iPhone and iPad, drawn over the tabs in its place, so that
/// changing tabs turns one into the other (`TopCorner`).
struct TopCornerStreak: View {
    let count: Int
    let isLit: Bool

    var body: some View {
        TopCornerItem(
            tab: .puzzles, symbol: StreakBadge.symbol, streak: TopCorner.Streak(count: count, isLit: isLit),
            isButtonLabel: false
        ) { isClear in
            StreakBadge(count: count, isLit: isLit, isClear: isClear)
                // The flame as the bar draws its items' symbols, said here so that the bar also
                // sizes the badge for it: otherwise the flame runs into the count.
                .imageScale(.large)
        }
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
    @Environment(\.appTheme) private var theme

    var body: some View {
        // The headline and, under it, when the next puzzle comes: no more, since the status over
        // it has already said how the puzzle went.
        VStack(spacing: 14) {
            headline
                .font(.phone(.title3, design: .serif, weight: .semibold))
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
            .font(.phone(.callout, design: .serif))
            .monospacedDigit()
            .foregroundStyle(Color.secondary)
    }

    private var remindMe: some View {
        Button(action: turnOnReminders) {
            Label("Remind me when it's ready", systemImage: "bell.fill")
                .font(.phone(.callout, design: .serif, weight: .semibold))
                .foregroundStyle(theme.words(in: colorScheme))
                .lineLimit(1)
                .padding(.horizontal, 22)
                .frame(height: 36)
                .background(
                    HexagonEdgeRectangleShape()
                        .stroke(theme.accent, lineWidth: 1.5))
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
