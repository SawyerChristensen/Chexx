import HexChessCore
import HexChessUI
import SwiftUI

/// The Puzzles tab: the day's puzzle, the same for everyone, to solve on the board.
struct PuzzlesTab: View {
    /// Kept by the home screen, so that leaving the tab and coming back keeps the player's place.
    @Binding var session: PuzzleSession?

    @AppStorage(SettingsKey.highlightEnabled.name) private var highlightEnabled = true
    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar {
                Text("Puzzles")
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.primary)
            }
            if let session {
                GeometryReader { space in
                    if space.size.width > space.size.height * 1.2 {
                        HStack(spacing: 16) {
                            board(session)
                            VStack(spacing: 16) {
                                heading(session)
                                status(session)
                                actions(session)
                            }
                            .frame(width: min(260, space.size.width * 0.35))
                        }
                        .padding(.horizontal, 12)
                    } else {
                        VStack(spacing: 8) {
                            heading(session)
                            Spacer(minLength: 0)
                            board(session)
                            Spacer(minLength: 0)
                            status(session)
                            actions(session)
                                .padding(.bottom, 12)
                        }
                    }
                }
            }
        }
        .onAppear(perform: loadToday)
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

    private func heading(_ session: PuzzleSession) -> some View {
        VStack(spacing: 4) {
            Text(session.puzzle.solver == .white ? sideToMove.white : sideToMove.black)
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Color.primary)
            Text(session.puzzle.goal == .mate ? goal.mate : goal.material)
                .font(.system(.body, design: .serif))
        }
        .foregroundStyle(Color.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, 8)
    }

    private let sideToMove: (white: LocalizedStringKey, black: LocalizedStringKey) = (
        "White to move", "Black to move"
    )
    private let goal: (mate: LocalizedStringKey, material: LocalizedStringKey) = (
        "Find the checkmate", "Win material"
    )

    private func status(_ session: PuzzleSession) -> some View {
        statusText(session)
            .font(.system(.title3, design: .serif).weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier(A11y.Puzzle.status)
    }

    @ViewBuilder
    private func statusText(_ session: PuzzleSession) -> some View {
        if session.isSolved {
            Text("Solved!").foregroundStyle(.green)
        } else if session.feedback == .wrong {
            Text("Try again").foregroundStyle(.red)
        } else if session.feedback == .right {
            Text("Best move!").foregroundStyle(.green)
        } else {
            Text(verbatim: "")
        }
    }

    /// Show the solution while there is one to find; once it is out, when the next puzzle comes.
    @ViewBuilder
    private func actions(_ session: PuzzleSession) -> some View {
        if session.isOver {
            Text("A new puzzle tomorrow")
                .font(.system(.body, design: .serif))
                .foregroundStyle(Color.secondary)
                .frame(minHeight: 44)
        } else {
            Button {
                Task { await session.reveal() }
            } label: {
                Text("Show solution")
                    .font(.system(.body, design: .serif))
                    .frame(minHeight: 32)
            }
            .buttonStyle(.bordered)
            .disabled(!session.canMove)
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Puzzle.showSolution)
        }
    }
}
