import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// The Puzzles tab: the day's puzzle, the same for everyone, to solve on the board.
///
/// No title in the top bar, as on the Play and Learn tabs: the tab bar names it, and the streak
/// is all the top bar holds, at the left, where the Play tab has its trophy and the Learn tab its
/// contents, so that changing tabs turns one into the other (`TopCorner`). On an iPhone Duo the
/// streak stands over the heading instead, in the middle, however it is held (Sawyer, December
/// 2026): where its bars run down the side the column beside the tab rail has no room for it, and
/// held upright, where its buttons are beside the tab bar, the streak would stand alone at the top
/// of a tall screen. So too on the Mac, whose top bar is the way back alone.
struct PuzzlesTab: View {
    /// Kept by the home screen, so that leaving the tab and coming back keeps the player's place.
    @Binding var session: PuzzleSession?

    @AppStorage(.highlightEnabled) private var highlightEnabled: Bool
    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool
    @AppStorage(.coordinatesEnabled) private var coordinatesEnabled: Bool
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    /// The tab bar's buttons, where they float along the bottom of an iPhone Duo held upright with
    /// room beside them (`readsTabBarSides(_:)`).
    @State private var tabBarPill: CGRect?
    /// Counts the moves taken back, for the tap each gives.
    @State private var undos = 0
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
        .readsTabBarSides($tabBarPill)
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
        .onChange(of: streakIsOverHeading, initial: true) {
            // Over the heading (an iPhone Duo): nothing drawn at the top left, even should the bar
            // report the streak it held a moment before (`TopCorner.leavesEmpty`).
            topCorner?.leavesEmpty(.puzzles, streakIsOverHeading)
        }
    }

    /// A new day brings a new puzzle, even with the app left open.
    private func loadToday() {
        guard let today = PuzzleSession.today(
                achievements: services.achievements, reviews: services.reviews, sounds: services.sounds),
              today.day != session?.day
        else { return }
        session = today
    }

    private func board(_ session: PuzzleSession) -> some View {
        BoardView(
            game: session.game, orientation: session.puzzle.solver,
            movable: session.canMove ? [session.puzzle.solver] : [],
            showsLegalMoves: highlightEnabled, showsCoordinates: coordinatesEnabled,
            lowMotion: lowMotionEnabled, hint: session.hint
        ) { move in
            Task { await session.play(move) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Puzzle.board)
    }

    /// The streak stands over the heading, not in the top bar (see `PuzzlesTab`): on an iPhone
    /// Duo, whose bars run down the side or whose tab bar has room beside it, and on the Mac.
    private var streakIsOverHeading: Bool {
        #if os(macOS)
        true
        #else
        hasVerticalBar || tabBarPill != nil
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
                    .font(.phone(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(Color.primary)
                goal(of: session)
                    .font(.phone(.body, design: .serif))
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
    /// room too. Where the bars run down the side (an iPhone Duo closed) there is no tab bar under
    /// it: the room goes, and the page's margins from the screen's edges are even instead
    /// (`BoardPage`), the note reaching a little into them (Sawyer, December 2026: the streak all
    /// but touched the top of the screen, with room to spare under the buttons).
    private func footer(_ session: PuzzleSession, in arrangement: BoardPageArrangement) -> some View {
        let isUnderBoard = arrangement == .stacked
        let keepsRoomUnder = isUnderBoard && !hasVerticalBar
        return VStack(spacing: isUnderBoard ? Self.statusGap : BoardPageLayout.spacing) {
            status(session)
                .frame(minHeight: isUnderBoard ? nil : 44)
                .frame(height: isUnderBoard ? Self.statusHeight : nil)
            actions(session, in: arrangement)
                .frame(
                    height: isUnderBoard
                        ? MenuButtonLabel.height + (keepsRoomUnder ? Self.statusHeight + Self.statusGap : 0)
                        : nil,
                    alignment: keepsRoomUnder ? .top : .center)
        }
    }

    private func status(_ session: PuzzleSession) -> some View {
        statusText(session)
            .font(.phone(.title3, design: .serif, weight: .semibold))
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

    /// Hint and Next move while there is a move to find, and once one is on the board the arrow
    /// that takes it back; once the last is out, when the next puzzle comes.
    ///
    /// The arrow is the game's (`GameControls`): it takes back the solver's last move, made by the
    /// player or by Next move, and the reply to it, so the player can look at the position again
    /// and see why that move was the one (Sawyer, December 2026). Until there is a move to take
    /// back it is not there, rather than off, and Hint and Next move have the row; it grows out of
    /// the row's leading edge as they make room, and goes back into it the same way when the last
    /// move is taken back (Sawyer, December 2026). Hint points to the piece to move: it wiggles
    /// where it stands, and nothing moves. Next move makes one of the solver's moves, and the reply
    /// follows: a mate in three becomes a mate in two to find, and three presses play it all (in
    /// place of a Show Solution that played the whole line at once). It was Show next move,
    /// shortened to leave the arrow room. In that order, the least help to the most: in one row
    /// under the board, and in the column beside it, which is narrow, the arrow and Hint over Next
    /// move. The menu's outlined buttons: asking is not the thing to do here, so none is filled,
    /// and they are four fifths of the menu's size, as the game-over card's buttons are. They keep
    /// a full button's room, so nothing else moves.
    @ViewBuilder
    private func actions(_ session: PuzzleSession, in arrangement: BoardPageArrangement) -> some View {
        let showsUndo = session.hasMoveToTakeBack
        if session.isOver {
            PuzzleFinishedNote(isSolved: session.isSolved, streak: session.streak.count(on: session.day))
        } else if arrangement == .stacked {
            // The row is as wide with the arrow as without it: Hint and Next move give up its room.
            HStack(spacing: Self.buttonGap) {
                if showsUndo { undoButton(session) }
                hintButton(session, width: showsUndo ? 110 : 140)
                nextMoveButton(session, width: showsUndo ? 170 : 220)
            }
            .padding(.horizontal, BoardPageLayout.spacing)
            .disabled(!session.canMove)
            .animation(undoAnimation, value: showsUndo)
        } else {
            VStack(spacing: Self.buttonGap) {
                HStack(spacing: Self.buttonGap) {
                    if showsUndo { undoButton(session) }
                    hintButton(session, width: .infinity)
                }
                .frame(maxWidth: Self.columnButtonWidth)
                nextMoveButton(session, width: Self.columnButtonWidth)
            }
            .disabled(!session.canMove)
            .animation(undoAnimation, value: showsUndo)
        }
    }

    /// The arrow coming in or going, and Hint and Next move making room or taking it back: at
    /// once under Low Motion.
    private var undoAnimation: Animation? {
        lowMotionEnabled ? nil : .smooth(duration: 0.3)
    }

    private static let buttonGap: CGFloat = 12
    private static let columnButtonWidth: CGFloat = 200
    /// The arrow's hexagon: a little wider than tall, as the game's is.
    private static let undoWidth: CGFloat = 68
    /// The help buttons' size, against the menu's.
    private static let helpScale: CGFloat = 0.8

    private func undoButton(_ session: PuzzleSession) -> some View {
        Button {
            session.undo()
            undos += 1
        } label: {
            // The words' size, and never dimmed: off only while a reply is on its way, as Hint and
            // Next move are, and none of them looks it (`PuzzleButtonPress`).
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: MenuButtonLabel.Size.regular.fontSize * Self.helpScale, weight: .bold))
                .menuButtonFace(.outlined)
                .frame(width: Self.undoWidth)
                .environment(\.menuScale, Self.helpScale)
        }
        .buttonStyle(PuzzleButtonPress())
        .crossPlatformHoverEffect()
        .disabled(!session.canUndo)
        .sensoryFeedback(.impact(weight: .light), trigger: undos)
        .accessibilityLabel(Text("Undo"))
        .accessibilityIdentifier(A11y.Puzzle.undo)
        .frame(height: MenuButtonLabel.height)
        // Out of the row's leading edge, and back into it.
        .transition(.scale(scale: 0.4, anchor: .leading).combined(with: .opacity))
    }

    private func hintButton(_ session: PuzzleSession, width: CGFloat) -> some View {
        helpButton("Hint", width: width, id: A11y.Puzzle.hint) {
            session.showHint()
        }
    }

    private func nextMoveButton(_ session: PuzzleSession, width: CGFloat) -> some View {
        helpButton("Next move", width: width, id: A11y.Puzzle.nextMove) {
            Task { await session.showNextMove() }
        }
    }

    private func helpButton(
        _ title: LocalizedStringKey, width: CGFloat, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            MenuButtonLabel(title, size: .regular, style: .outlined)
                .frame(maxWidth: width)
                .environment(\.menuScale, Self.helpScale)
        }
        .buttonStyle(PuzzleButtonPress())
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(id)
        .frame(height: MenuButtonLabel.height)
    }
}

/// The puzzle's buttons: pressed in a little, as the menu's are, and the same whether on or off.
/// Not the plain style, which fades a button that is off: the row is off while a reply is on its
/// way, and faded out and back in at every move (Sawyer, December 2026). Like the plain style, it
/// draws no bezel round them on the Mac.
private struct PuzzleButtonPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
