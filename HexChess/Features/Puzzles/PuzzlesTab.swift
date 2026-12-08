import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// The Puzzles tab: the day's puzzle, the same for everyone, to solve on the board.
///
/// No title in the top bar, as on the Play and Learn tabs: the tab bar names it, and the streak
/// is all the top bar holds, at the left, where the Play tab has its trophy and the Learn tab its
/// contents, so that changing tabs turns one into the other (`TopCorner`). Where the system's bars
/// run down the side of the screen (an iPhone Duo) the streak stands over the heading instead,
/// since the column beside the tab rail has no room for it; and on the Mac, whose top bar is the
/// way back alone.
struct PuzzlesTab: View {
    /// Kept by the home screen, so that leaving the tab and coming back keeps the player's place.
    @Binding var session: PuzzleSession?

    @AppStorage(.highlightEnabled) private var highlightEnabled: Bool
    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    @Environment(\.topCorner) private var topCorner
    @Environment(\.gameServices) private var services

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar(leading: {
                if let session, !streakIsOverHeading {
                    TopCornerStreak(count: streakCount(session), isLit: streakIsLit(session))
                }
            })
            if let session {
                // Over and under the board, or a column beside it (`BoardPage`). The status and the
                // button keep room for each other under the board, so neither moves the board.
                BoardPage(shape: session.game.board) {
                    board(session)
                } heading: {
                    heading(session)
                } footer: { arrangement in
                    footer(session, in: arrangement)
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
        .onChange(of: session != nil && !streakIsOverHeading) { _, isInTopBar in
            // Over the heading now (an iPhone Duo folding): nothing drawn at the top left either.
            if !isInTopBar { topCorner?.record(nil, on: .puzzles) }
        }
    }

    /// A new day brings a new puzzle, even with the app left open.
    private func loadToday() {
        guard let today = PuzzleSession.today(achievements: services.achievements, reviews: services.reviews),
              today.day != session?.day
        else { return }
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

    private func streakCount(_ session: PuzzleSession) -> Int {
        session.streak.count(on: session.day)
    }

    /// Today's puzzle is solved: the streak's badge glows.
    private func streakIsLit(_ session: PuzzleSession) -> Bool {
        session.streak.result(on: session.day) == .solved
    }

    /// Who is to move and what to find, under the streak where the top bar has no room for it.
    private func heading(_ session: PuzzleSession) -> some View {
        VStack(spacing: 14) {
            if streakIsOverHeading {
                StreakBadge(count: streakCount(session), isLit: streakIsLit(session))
            }
            VStack(spacing: 4) {
                Text(session.puzzle.solver == .white ? sideToMove.white : sideToMove.black)
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .foregroundStyle(Color.primary)
                goal(of: session)
                    .font(.system(.body, design: .serif))
                    .contentTransition(.numericText(countsDown: true))
                    .animation(lowMotionEnabled ? nil : .default, value: session.movesLeft)
                    .accessibilityIdentifier(A11y.Puzzle.goal)
            }
        }
        .foregroundStyle(Color.secondary)
        .multilineTextAlignment(.center)
    }

    private let sideToMove: (white: LocalizedStringKey, black: LocalizedStringKey) = (
        "White to move", "Black to move"
    )

    /// What to find. A mate says in how many moves, as a chess problem does: a slower mate is not
    /// the answer, and the player should know it. The moves are those still to make, so a mate in
    /// three reads "Mate in 2" once its first move is made, by the player or for them; a puzzle
    /// that is over is named by its whole length again.
    private func goal(of session: PuzzleSession) -> Text {
        let moves = session.isOver ? session.puzzle.solverMoves : session.movesLeft
        return switch session.puzzle.goal {
        case .mate where moves > 1: Text("Mate in \(moves)")
        case .mate: Text("Find the checkmate")
        case .material: Text("Win material")
        }
    }

    private static let statusHeight: CGFloat = 32
    private static let statusGap: CGFloat = 8

    /// The status over the button, the same two views under the board and in the column beside it,
    /// so that they glide from one to the other.
    ///
    /// Under the board, as much room is left under the button as the status takes over it, so the
    /// button sits halfway between the board and the tab bar, and neither moves when the status or
    /// the button changes. Once the puzzle is done, the note in the button's place may use that
    /// room too.
    private func footer(_ session: PuzzleSession, in arrangement: BoardPageArrangement) -> some View {
        let isUnderBoard = arrangement == .stacked
        return VStack(spacing: isUnderBoard ? Self.statusGap : BoardPageLayout.spacing) {
            status(session)
                .frame(minHeight: isUnderBoard ? nil : 44)
                .frame(height: isUnderBoard ? Self.statusHeight : nil)
            actions(session)
                .frame(
                    height: isUnderBoard ? MenuButtonLabel.height + Self.statusHeight + Self.statusGap : nil,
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

    /// Show the next move while there is one to find; once the last is out, when the next puzzle
    /// comes.
    ///
    /// Each press makes one of the solver's moves, and the reply follows: a mate in three becomes
    /// a mate in two to find, and three presses play it all (Sawyer, December 2026, in place of a
    /// Show Solution that played the whole line at once). The menu's outlined button: asking is
    /// not the thing to do here, so it is not filled, and it is four fifths of the menu's size, as
    /// the game-over card's buttons are. It keeps a full button's room, so nothing else moves.
    @ViewBuilder
    private func actions(_ session: PuzzleSession) -> some View {
        if session.isOver {
            PuzzleFinishedNote(isSolved: session.isSolved, streak: session.streak.count(on: session.day))
        } else {
            Button {
                Task { await session.showNextMove() }
            } label: {
                MenuButtonLabel("Show next move", size: .regular, style: .outlined)
                    .frame(maxWidth: 200)
                    .environment(\.menuScale, 0.8)
            }
            .buttonStyle(.plain)
            .disabled(!session.canMove)
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Puzzle.showNextMove)
            .frame(height: MenuButtonLabel.height)
        }
    }
}
