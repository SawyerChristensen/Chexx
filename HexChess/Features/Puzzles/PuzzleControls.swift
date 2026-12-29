import HexChessUI
import SwiftUI

/// Under the puzzle's board, or in the column beside it: Hint and Next move while there is a move
/// to find, the arrow that takes a move back once one is on the board, and once the last is out,
/// how the day went and when the next puzzle comes (`PuzzleFinishedNote`).
///
/// The arrow is the game's (`GameControls`): it takes back the solver's last move, made by the
/// player or by Next move, and the reply to it, so the player can look at the position again and
/// see why that move was the one, and once the puzzle is over, play it again (Sawyer, December
/// 2026). Until there is a move to take back it is not there, rather than off, and Hint and Next
/// move have the row; it grows out of the row's leading edge as they make room, and goes back
/// into it the same way when the last move is taken back. Hint points to the piece to move: it
/// wiggles where it stands, and nothing moves. Next move makes one of the solver's moves, and the
/// reply follows: a mate in three becomes a mate in two to find, and three presses play it all
/// (in place of a Show Solution that played the whole line at once). It was Show next move,
/// shortened to leave the arrow room. In that order, the least help to the most.
///
/// Under the board they are one row, and once the puzzle is over the note takes Hint and Next
/// move's place beside the arrow, the status moving over it (`PuzzleStatus`). In the column beside
/// the board, which is narrow, the arrow and Hint are over Next move; once it is over, Hint and
/// Next move go, the arrow widens over Hint's place, and the note is under it, where there is room
/// for it (Sawyer, December 2026). The arrow taking the last move back brings them back as they
/// went. The menu's outlined buttons: asking is not the thing to do here, so none is filled, and
/// they are four fifths of the menu's size, as the game-over card's buttons are. They keep a full
/// button's room, so nothing else moves.
struct PuzzleActions: View {
    let session: PuzzleSession
    let arrangement: BoardPageArrangement

    @ReducesMotion private var reducesMotion: Bool
    /// Counts the moves taken back, for the tap each gives.
    @State private var undos = 0

    private static let gap: CGFloat = 12
    private static let columnWidth: CGFloat = 200
    /// The arrow's hexagon: a little wider than tall, as the game's is.
    private static let undoWidth: CGFloat = 68
    /// Under the board, Hint and Next move beside the arrow; without it they share its room, so
    /// the row is as wide either way.
    private static let hintWidth: (besideUndo: CGFloat, alone: CGFloat) = (110, 140)
    private static let nextMoveWidth: (besideUndo: CGFloat, alone: CGFloat) = (170, 220)
    /// The help buttons' size, against the menu's.
    private static let helpScale: CGFloat = 0.8

    /// How far the status moves toward the row's trailing edge to stand over the note beside the
    /// arrow, not over the whole row.
    static let statusShift = undoWidth + gap

    /// Under the board, the status stands over the note beside the arrow, not over the whole row.
    static func statusIsBesideUndo(_ session: PuzzleSession, in arrangement: BoardPageArrangement) -> Bool {
        arrangement == .stacked && session.isOver && session.hasMoveToTakeBack
    }

    var body: some View {
        Group {
            if arrangement == .stacked { row } else { column }
        }
        .animation(animation, value: session.hasMoveToTakeBack)
        .animation(animation, value: session.isOver)
    }

    /// The arrow coming in or going, and the buttons and the note giving way to each other: at
    /// once with less motion.
    private var animation: Animation? {
        reducesMotion ? nil : .smooth(duration: 0.35)
    }

    private var row: some View {
        let showsUndo = session.hasMoveToTakeBack
        return HStack(alignment: .top, spacing: Self.gap) {
            if showsUndo { undoButton(width: Self.undoWidth) }
            if session.isOver {
                note
                    .frame(maxWidth: Self.hintWidth.besideUndo + Self.gap + Self.nextMoveWidth.besideUndo)
                    .transition(.opacity)
            } else {
                hintButton(width: showsUndo ? Self.hintWidth.besideUndo : Self.hintWidth.alone)
                    .transition(.opacity)
                nextMoveButton(width: showsUndo ? Self.nextMoveWidth.besideUndo : Self.nextMoveWidth.alone)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, BoardPageLayout.spacing)
    }

    private var column: some View {
        let isOver = session.isOver
        return VStack(spacing: Self.gap) {
            HStack(spacing: Self.gap) {
                if session.hasMoveToTakeBack {
                    undoButton(width: isOver ? Self.columnWidth : Self.undoWidth)
                }
                if !isOver {
                    hintButton(width: .infinity)
                        // Into the row's trailing edge as the arrow widens over its place.
                        .transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))
                }
            }
            .frame(maxWidth: Self.columnWidth)
            if isOver {
                note.transition(.opacity)
            } else {
                nextMoveButton(width: Self.columnWidth)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
    }

    /// How the day went, which playing the puzzle again does not change.
    private var note: some View {
        PuzzleFinishedNote(
            isSolved: session.dayResult == .solved, streak: session.streak.count(on: session.day))
    }

    private func undoButton(width: CGFloat) -> some View {
        Button {
            session.undo()
            undos += 1
            Speech.say(session.puzzle.solver == .white
                ? String(localized: "White to move") : String(localized: "Black to move"))
        } label: {
            // The words' size, and never dimmed: off only while a reply is on its way, as Hint and
            // Next move are, and none of them looks it (`PuzzleButtonPress`).
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: MenuButtonLabel.Size.regular.fontSize * Self.helpScale, weight: .bold))
                .menuButtonFace(.outlined)
                .frame(width: width)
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

    private func hintButton(width: CGFloat) -> some View {
        helpButton("Hint", width: width, id: A11y.Puzzle.hint) {
            session.showHint()
        }
    }

    private func nextMoveButton(width: CGFloat) -> some View {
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
        .disabled(!session.canMove)
        .accessibilityIdentifier(id)
        .frame(height: MenuButtonLabel.height)
    }
}

/// The line over the buttons: how the player's last move went, or how the puzzle ended. One line
/// of text whose words change, so that one turns into the next ("Best move!" into "Checkmate!")
/// rather than one view swapped for another; under the board, once the puzzle is over, it moves
/// over the note beside the arrow as it turns (Sawyer, December 2026).
struct PuzzleStatus: View {
    let session: PuzzleSession
    /// Over the note beside the arrow, not over the whole row (`PuzzleActions`).
    let isBesideUndo: Bool

    @ReducesMotion private var reducesMotion: Bool

    private enum Line: Equatable {
        case none, right, wrong, solved

        /// What VoiceOver says as the line changes: after the move, which the board says.
        var spoken: String {
            switch self {
            case .none, .solved: ""
            case .right: String(localized: "Best move!")
            case .wrong: String(localized: "Not quite. Try again!")
            }
        }
    }

    var body: some View {
        let line = line
        words(line)
            .foregroundStyle(color(line))
            .contentTransition(.interpolate)
            .font(.phone(.title3, design: .serif, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity)
            .padding(.leading, isBesideUndo ? PuzzleActions.statusShift : 0)
            .animation(reducesMotion ? nil : .smooth(duration: 0.35), value: line)
            .animation(reducesMotion ? nil : .smooth(duration: 0.35), value: isBesideUndo)
            .accessibilityIdentifier(A11y.Puzzle.status)
            .onChange(of: line) { Speech.say(line.spoken, .queued) }
    }

    /// A puzzle over is "Checkmate!", whether the player made the mate or was shown it (Sawyer,
    /// December 2026, in place of "Here's the winning line"); how the day went is the note's.
    private var line: Line {
        if session.isOver { return .solved }
        return switch session.feedback {
        case .wrong: .wrong
        case .right: .right
        case nil: .none
        }
    }

    private func words(_ line: Line) -> Text {
        switch line {
        // A `Text` each: a ternary of two literals would be a `String`, shown untranslated.
        case .solved: session.puzzle.goal == .mate ? Text("Checkmate!") : Text("Brilliant!")
        case .wrong: Text("Not quite. Try again!")
        case .right: Text("Best move!")
        case .none: Text(verbatim: "")
        }
    }

    private func color(_ line: Line) -> Color {
        switch line {
        case .solved, .right, .none: .green
        case .wrong: .red
        }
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
