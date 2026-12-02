import HexChessCore
import HexChessFormats
import Observation

/// The game on screen in Messages. Shows the last move of the bubble that was opened being played,
/// takes this device's move, and hands the game to `send` for the next bubble.
///
/// Whose turn it is, and what the next bubble says, are `MessageGame`'s to decide, where they are
/// tested. This only sequences them and makes the sounds.
@MainActor
@Observable
final class MessagesGameModel {
    /// The game as the last bubble left it, or as this device's move has left it since.
    private(set) var thread: MessageGame
    /// What the board shows: one move behind `thread` until that move has been shown being played.
    private(set) var shown: Game
    var showsResult = false

    @ObservationIgnored private let send: (MessageGame) -> Void
    @ObservationIgnored let rematch: () -> Void
    @ObservationIgnored private let effects = AudioManager()

    init(_ thread: MessageGame, send: @escaping (MessageGame) -> Void, rematch: @escaping () -> Void) {
        self.thread = thread
        self.send = send
        self.rematch = rematch
        shown = thread.beforeLastMove
    }

    var side: Side { thread.side }

    /// Pieces can be picked up: it is this device's turn, and the board has caught up.
    var canMove: Bool { thread.isMyTurn && !isBehind }

    var isWaitingForOpponent: Bool { thread.game.outcome == nil && !thread.isMyTurn }

    private var isBehind: Bool { shown.records.count != thread.game.records.count }

    /// Plays the last move on the board. Called once the board is on screen, so the move is seen.
    func revealLastMove() {
        guard isBehind else { return }
        shown = thread.game
        effects.playSoundEffect(fileName: "piece_move", fileType: "caf")
        afterMove(byThisDevice: false)
    }

    /// Another bubble was opened, or arrived, while this one was on screen.
    func show(_ newer: MessageGame) {
        guard newer.game.moves != thread.game.moves || newer.side != thread.side else { return }
        let isNextMove = newer.side == side && newer.beforeLastMove.moves == shown.moves
        thread = newer
        showsResult = false
        if isNextMove {
            revealLastMove()
        } else {
            // A different game: shown as it is, since there is no move here to slide.
            shown = newer.game
            afterMove(byThisDevice: false)
        }
    }

    /// A move made on this device's board.
    func play(_ move: Move) {
        guard canMove, let events = thread.play(move) else { return }
        shown = thread.game
        effects.playSoundEffect(fileName: "piece_move", fileType: "caf")
        HapticManager.playImpact(style: .medium)
        send(thread)
        // Only a win made here is counted, so opening the bubble again never counts it twice.
        if events.contains(where: { if case .ended = $0 { true } else { false } }), thread.isWon {
            WinTracker.shared.incrementWins()
            HapticManager.playNotification(type: .success)
        }
        afterMove(byThisDevice: true)
    }

    private func afterMove(byThisDevice: Bool) {
        if shown.outcome != nil {
            // After the piece has landed.
            Task {
                if !byThisDevice { try? await Task.sleep(for: .milliseconds(300)) }
                showsResult = shown.outcome != nil
            }
        } else if shown.position.isInCheck {
            effects.playSoundEffect(fileName: "check", fileType: "caf")
            HapticManager.playNotification(type: .warning)
        }
    }
}
