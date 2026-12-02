import HexChessCore
import SwiftUI

/// Two players on one board and nothing else: for previews, UI tests and trying the board on a
/// device. Not part of the game.
public struct BoardPlayground: View {
    /// Every game so far, the last being the one on the board.
    @State private var games: [Game]
    @State private var orientation = Side.white
    @State private var turnsBoard = false
    @State private var meter = DragMeter()

    public init(_ game: Game = Game(.glinski)) {
        _games = State(initialValue: [game])
    }

    /// White is one move from promoting.
    public static var promoting: BoardPlayground {
        BoardPlayground(Game(.glinski, from: Position(.glinski, white: "Kg1 Pf10", black: "Kb4")))
    }

    private var game: Game { games[games.count - 1] }

    public var body: some View {
        VStack(spacing: 16) {
            Text(game.records.map(\.notation).joined(separator: " "))
                .font(.system(.callout, design: .serif))
                .lineLimit(1)
                .truncationMode(.head)
                .frame(height: 24)
                .accessibilityIdentifier("playground.moves")
            BoardView(game: game, orientation: orientation) { move in
                guard let next = try? game.playing(move).game else { return }
                games.append(next)
                if turnsBoard { orientation = next.sideToMove }
            }
            .environment(\.dragMeter, meter)
            controls
            readings
        }
        .foregroundStyle(.white)
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.15))
    }

    private var controls: some View {
        HStack(spacing: 20) {
            Button("Undo") { games.removeLast() }
                .disabled(games.count == 1)
                .accessibilityIdentifier("playground.undo")
            Button("Turn") { orientation = orientation.opponent }
                .accessibilityIdentifier("playground.turn")
            Button("New") { games.removeSubrange(1...) }
                .accessibilityIdentifier("playground.new")
            Toggle("Turn each move", isOn: $turnsBoard).fixedSize()
        }
    }

    private var readings: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Text("""
                \(meter.updatesPerSecond, specifier: "%.0f") updates a second while dragging, \
                longest gap \(meter.longestGap * 1000, specifier: "%.0f") ms, \
                \(MemoryUse.megabytes, specifier: "%.0f") MB
                """)
                .font(.footnote.monospacedDigit())
                .opacity(0.7)
        }
    }
}

#Preview("Game") { BoardPlayground() }
#Preview("Promotion") { BoardPlayground.promoting }
