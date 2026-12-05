import HexChessCore
import HexChessUI
import SwiftUI

/// The board, with what the game says over and under it, laid out as the Puzzles tab is
/// (`BoardPage`): over and under the board where the space stands upright, in a column beside it
/// where it is wide. The moves are over the heading, half way up to the top bar (`MoveHistoryStrip`).
///
/// Over the board, as the puzzle's heading is, whose move it is or how the game ended, and online
/// and nearby the opponent over that. Under it, as the puzzle's verdict is, a line that says check,
/// that the CPU or the opponent is thinking, or that it is the player's turn.
struct GameTable: View {
    let controller: GameController
    /// The online game, whose opponent is shown above the board.
    var match: OnlineMatch?
    /// The game with someone nearby, whose name is shown above the board.
    var nearby: NearbyMatch?

    @State private var showsThinking = false
    @AppStorage(SettingsKey.highlightEnabled.name) private var highlightEnabled = true
    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false

    private var game: Game { controller.game }

    /// The other side is played on another device.
    private var isAgainstSomeoneElsewhere: Bool { match != nil || nearby != nil }

    var body: some View {
        BoardPage(shape: game.board, aboveHeight: MoveHistoryStrip.height) {
            board
        } above: {
            MoveHistoryStrip(moves: game.records.map(\.notation))
        } heading: {
            heading
        } footer: { _ in
            // Always its height, so that the board does not move as the line comes and goes.
            status
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
                .frame(height: Self.statusHeight)
                .accessibilityIdentifier(A11y.Game.status)
        }
        // Waits a moment before saying so, since most replies come sooner than that.
        .task(id: controller.isWaitingForOpponent) {
            showsThinking = false
            guard controller.isWaitingForOpponent else { return }
            try? await Task.sleep(for: .milliseconds(300))
            showsThinking = !Task.isCancelled
        }
    }

    private var board: some View {
        BoardView(
            game: game, orientation: controller.orientation, movable: controller.movableSides,
            showsLegalMoves: highlightEnabled, lowMotion: lowMotionEnabled,
            onPickUp: controller.pickedUp, onMove: controller.play
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Game.board)
    }

    // MARK: - Over the board

    private var heading: some View {
        VStack(spacing: 14) {
            opponent
            title
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
    }

    private static let statusHeight: CGFloat = 32

    @ViewBuilder
    private var opponent: some View {
        if let match { OpponentBadge(match: match) }
        if let nearby { NearbyOpponentBadge(match: nearby) }
    }

    /// How the game ended, or whose move it is.
    @ViewBuilder
    private var title: some View {
        if let outcome = game.outcome {
            Text(outcome.resultText(in: game.variant))
        } else if game.sideToMove == .white {
            Text("White to move")
        } else {
            Text("Black to move")
        }
    }

    @ViewBuilder
    private var status: some View {
        if game.outcome != nil {
            Text(verbatim: "")
        } else if game.position.isInCheck {
            Text("Check!")
                .font(.system(.title3, design: .serif).weight(.bold))
                .foregroundStyle(.red)
        } else if nearby?.opponentLeft == true {
            Text("Your opponent left")
                .font(.system(.body, design: .serif))
                .foregroundStyle(Color.secondary)
        } else if showsThinking {
            waiting
        } else if isAgainstSomeoneElsewhere, controller.movableSides.contains(game.sideToMove) {
            Text("Your turn")
                .font(.system(.body, design: .serif).weight(.semibold))
                .foregroundStyle(Color.accentColor)
        } else {
            Text(verbatim: "")
        }
    }

    /// "Thinking" for the CPU, "Waiting for opponent" online and nearby, then one, two and three
    /// dots, over and over. The dots come after the words without moving them.
    private var waiting: some View {
        let text = !isAgainstSomeoneElsewhere
            ? NSLocalizedString("Thinking", comment: "CPU thinking text")
            : NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
        return TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let dots = Int(timeline.date.timeIntervalSinceReferenceDate * 5) % 4
            Text(verbatim: text)
                .overlay(alignment: .trailing) {
                    Text(verbatim: String(repeating: ".", count: dots))
                        .fixedSize()
                        .alignmentGuide(.trailing) { $0[.leading] }
                }
                .font(.system(.body, design: .serif))
                .foregroundStyle(Color.secondary)
        }
    }
}
