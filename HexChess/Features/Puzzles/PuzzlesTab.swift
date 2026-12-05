import HexChessCore
import HexChessUI
import SwiftUI

/// The Puzzles tab: the day's puzzle, the same for everyone, to solve on the board.
///
/// No title in the top bar, as on the Play and Learn tabs: the tab bar names it, and the streak
/// is all the top bar holds, at the right, beside the settings. Where the system's bars run down
/// the side of the screen (an iPhone Duo) the streak stands over the heading instead, since the
/// column beside the tab rail has no room for it; and on the Mac, whose top bar has no settings.
struct PuzzlesTab: View {
    /// Kept by the home screen, so that leaving the tab and coming back keeps the player's place.
    @Binding var session: PuzzleSession?

    @AppStorage(SettingsKey.highlightEnabled.name) private var highlightEnabled = true
    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar(trailing: {
                if let session, !streakIsOverHeading { streak(session) }
            })
            if let session {
                // Over and under the board, or a column beside it (`BoardPage`). The status and the
                // button keep room for each other under the board, so neither moves the board.
                BoardPage(shape: session.game.board) {
                    board(session)
                } heading: {
                    heading(session)
                } footer: { arrangement in
                    switch arrangement {
                    case .column:
                        status(session)
                            .frame(minHeight: 44)
                        actions(session)
                    case .stacked:
                        underBoard(session)
                    }
                }
            }
        }
        #if canImport(UIKit)
        .readsVerticalBar($hasVerticalBar)
        #endif
        .onAppear(perform: loadToday)
        .task(id: session?.day) {
            // Midnight, with the tab open: the next puzzle, and the streak as it now stands.
            let midnight = PuzzleSession.nextPuzzleTime()
            do {
                try await Task.sleep(for: .seconds(midnight.timeIntervalSinceNow + 1))
            } catch {
                return
            }
            loadToday()
        }
        .onChange(of: session?.isOver) {
            // Today's done: its reminder goes, and tomorrow's speaks of the streak.
            Task { await PuzzleReminders.refresh() }
        }
    }

    /// A new day brings a new puzzle, even with the app left open.
    private func loadToday() {
        guard let today = PuzzleSession.today(), today.day != session?.day else { return }
        session = today
    }

    private func board(_ session: PuzzleSession) -> some View {
        BoardView(
            game: session.game, orientation: session.puzzle.solver,
            movable: session.canMove ? [session.puzzle.solver] : [],
            showsLegalMoves: highlightEnabled, lowMotion: lowMotionEnabled
        ) { move in
            Task { await session.play(move) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Puzzle.board)
    }

    /// The streak stands over the heading, not in the top bar (see `PuzzlesTab`).
    private var streakIsOverHeading: Bool {
        #if os(macOS)
        true
        #else
        hasVerticalBar
        #endif
    }

    private func streak(_ session: PuzzleSession) -> some View {
        StreakBadge(
            count: session.streak.count(on: session.day),
            isLit: session.streak.result(on: session.day) == .solved)
    }

    /// Who is to move and what to find, under the streak where the top bar has no room for it.
    private func heading(_ session: PuzzleSession) -> some View {
        VStack(spacing: 14) {
            if streakIsOverHeading { streak(session) }
            VStack(spacing: 4) {
                Text(session.puzzle.solver == .white ? sideToMove.white : sideToMove.black)
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(session.puzzle.goal == .mate ? goal.mate : goal.material)
                    .font(.system(.body, design: .serif))
            }
        }
        .foregroundStyle(Color.secondary)
        .multilineTextAlignment(.center)
    }

    private let sideToMove: (white: LocalizedStringKey, black: LocalizedStringKey) = (
        "White to move", "Black to move"
    )
    private let goal: (mate: LocalizedStringKey, material: LocalizedStringKey) = (
        "Find the checkmate", "Win material"
    )

    private static let statusHeight: CGFloat = 32
    private static let statusGap: CGFloat = 8

    /// The status over the button. As much room is left under the button as the status takes over
    /// it, so the button sits halfway between the board and the tab bar, and neither moves when
    /// the status or the button changes. Once the puzzle is done, the note in the button's place
    /// may use that room too.
    private func underBoard(_ session: PuzzleSession) -> some View {
        VStack(spacing: Self.statusGap) {
            status(session)
                .frame(height: Self.statusHeight)
            actions(session)
                .frame(
                    height: MenuButtonLabel.height + Self.statusHeight + Self.statusGap,
                    alignment: .top)
        }
    }

    private func status(_ session: PuzzleSession) -> some View {
        statusText(session)
            .font(.system(.title3, design: .serif).weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier(A11y.Puzzle.status)
    }

    @ViewBuilder
    private func statusText(_ session: PuzzleSession) -> some View {
        if session.isSolved {
            Text(session.puzzle.goal == .mate ? solved.mate : solved.material).foregroundStyle(.green)
        } else if session.isRevealed {
            Text("Here's the winning line").foregroundStyle(Color.secondary)
        } else if session.feedback == .wrong {
            Text("Not quite. Try again!").foregroundStyle(.red)
        } else if session.feedback == .right {
            Text("Best move!").foregroundStyle(.green)
        } else {
            Text(verbatim: "")
        }
    }

    private let solved: (mate: LocalizedStringKey, material: LocalizedStringKey) = (
        "Checkmate!", "Brilliant!"
    )

    /// Show the solution while there is one to find; once it is out, when the next puzzle comes.
    ///
    /// The menu's outlined button: giving up is not the thing to do here, so it is not filled.
    @ViewBuilder
    private func actions(_ session: PuzzleSession) -> some View {
        if session.isOver {
            PuzzleFinishedNote(isSolved: session.isSolved, streak: session.streak.count(on: session.day))
        } else {
            Button {
                Task { await session.reveal() }
            } label: {
                MenuButtonLabel("Show solution", size: .regular, style: .outlined)
                    .frame(maxWidth: 240)
            }
            .buttonStyle(.plain)
            .disabled(!session.canMove)
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Puzzle.showSolution)
        }
    }
}
