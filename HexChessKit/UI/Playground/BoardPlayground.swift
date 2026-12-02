import Foundation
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

    // The playground is a tool for developers, so its words are English only. `verbatim` keeps
    // them out of the string catalog, where they would wait for translators.

    private var controls: some View {
        HStack(spacing: 20) {
            Button { games.removeLast() } label: { Text(verbatim: "Undo") }
                .disabled(games.count == 1)
                .accessibilityIdentifier("playground.undo")
            Button { orientation = orientation.opponent } label: { Text(verbatim: "Turn") }
                .accessibilityIdentifier("playground.turn")
            Button { games.removeSubrange(1...) } label: { Text(verbatim: "New") }
                .accessibilityIdentifier("playground.new")
            Toggle(isOn: $turnsBoard) { Text(verbatim: "Turn each move") }.fixedSize()
        }
    }

    private var readings: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Text(verbatim: """
                \(whole(meter.updatesPerSecond)) updates a second while dragging, \
                longest gap \(whole(meter.longestGap * 1000)) ms, \(whole(MemoryUse.megabytes)) MB
                """)
                .font(.footnote.monospacedDigit())
                .opacity(0.7)
        }
    }

    private func whole(_ number: Double) -> String { String(format: "%.0f", number) }
}

// MARK: - Opening it from a launch argument

extension BoardPlayground {
    /// Launching with `-boardTrial game` or `-boardTrial promoting` opens the playground in place of
    /// the menu. The HexChess Board Trial scheme passes it, and so do the UI tests. An argument in
    /// that form lands in `UserDefaults`' argument domain, which is never saved.
    public static let launchKey = "boardTrial"

    /// The playground the launch arguments ask for, or `nil` for a normal launch.
    public static func requested(by defaults: UserDefaults = .standard) -> BoardPlayground? {
        switch defaults.string(forKey: launchKey) {
        case "game": BoardPlayground()
        case "promoting": .promoting
        default: nil
        }
    }
}

#Preview("Game") { BoardPlayground() }
#Preview("Promotion") { BoardPlayground.promoting }
