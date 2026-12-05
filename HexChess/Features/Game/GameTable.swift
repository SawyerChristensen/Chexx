import HexChessCore
import HexChessUI
import SwiftUI

/// The board, the line above it and the moves so far. Beside the board in a wide window, above it
/// in a tall one.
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
        GeometryReader { space in
            if space.size.width > space.size.height * 1.2 {
                HStack(spacing: 16) {
                    board
                    VStack(spacing: 12) {
                        opponent
                        status
                        MoveHistoryStrip(moves: notation, axis: .vertical)
                    }
                    .frame(width: min(200, space.size.width * 0.3))
                }
                .padding(.horizontal, 12)
            } else {
                // The board in the middle of the screen, as 1.x had it, with the moves just above.
                VStack(spacing: 8) {
                    opponent
                    status
                    Spacer(minLength: 0)
                    MoveHistoryStrip(moves: notation)
                    board
                    Spacer(minLength: 0)
                    Color.clear.frame(height: 44 + 30 + 16)
                }
            }
        }
        // Waits a moment before saying so, since most replies come sooner than that.
        .task(id: controller.isWaitingForOpponent) {
            showsThinking = false
            guard controller.isWaitingForOpponent else { return }
            try? await Task.sleep(for: .milliseconds(300))
            showsThinking = !Task.isCancelled
        }
    }

    private var notation: [String] { game.records.map(\.notation) }

    private var board: some View {
        BoardView(
            game: game, orientation: controller.orientation, movable: controller.movableSides,
            showsLegalMoves: highlightEnabled, lowMotion: lowMotionEnabled,
            onPickUp: controller.pickedUp, onMove: controller.play
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Game.board)
    }

    // MARK: - Above the board

    @ViewBuilder
    private var opponent: some View {
        if let match { OpponentBadge(match: match).padding(.horizontal) }
        if let nearby { NearbyOpponentBadge(match: nearby).padding(.horizontal) }
    }

    private var status: some View {
        statusText
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier(A11y.Game.status)
    }

    @ViewBuilder
    private var statusText: some View {
        if let outcome = game.outcome {
            Text(outcome.resultText(in: game.variant))
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(.white)
        } else if game.position.isInCheck {
            Text("Check!")
                .font(.system(.largeTitle, design: .serif).weight(.semibold))
                .foregroundStyle(.red)
                .shadow(color: .red, radius: 5)
        } else if nearby?.opponentLeft == true {
            Text("Your opponent left")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(.white)
        } else if showsThinking {
            waiting
        } else if isAgainstSomeoneElsewhere, controller.movableSides.contains(game.sideToMove) {
            Text("Your turn")
                .font(.system(.title2, design: .serif))
                .foregroundStyle(.white)
        } else {
            Text(verbatim: "")
        }
    }

    /// "Thinking" for the CPU, "Waiting for opponent" online and nearby, then one, two and three
    /// dots, over and over.
    private var waiting: some View {
        let text = !isAgainstSomeoneElsewhere
            ? NSLocalizedString("Thinking", comment: "CPU thinking text")
            : NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
        return TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let dots = Int(timeline.date.timeIntervalSinceReferenceDate * 5) % 4
            Text(text + String(repeating: ".", count: dots))
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(.white)
        }
    }
}
