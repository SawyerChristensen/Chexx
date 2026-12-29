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
    @ReducesMotion private var reducesMotion: Bool
    @AppStorage(.coordinatesEnabled) private var coordinatesEnabled: Bool
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    /// The tab bar's buttons, where they float along the bottom of an iPhone Duo held upright with
    /// room beside them (`readsTabBarSides(_:)`).
    @State private var tabBarPill: CGRect?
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
            // A wrong move taken back, or the arrow's, is told by the status and the arrow.
            lowMotion: lowMotionEnabled, hint: session.hint, speech: .playedMoves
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
                    .accessibilityAddTraits(.isHeader)
                goal(of: session)
                    .font(.phone(.body, design: .serif))
                    .contentTransition(.numericText(countsDown: true))
                    .animation(reducesMotion ? nil : .default, value: session.movesLeft)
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
            PuzzleStatus(
                session: session, isBesideUndo: PuzzleActions.statusIsBesideUndo(session, in: arrangement))
                .frame(minHeight: isUnderBoard ? nil : 44)
                .frame(height: isUnderBoard ? Self.statusHeight : nil)
            PuzzleActions(session: session, arrangement: arrangement)
                .frame(
                    height: isUnderBoard
                        ? MenuButtonLabel.height + (keepsRoomUnder ? Self.statusHeight + Self.statusGap : 0)
                        : nil,
                    alignment: keepsRoomUnder ? .top : .center)
        }
    }
}
