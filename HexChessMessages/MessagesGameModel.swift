import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import Observation

/// The game on screen in Messages. Shows the last move of the bubble that was opened being played,
/// takes this device's move or its resignation, and hands the game to `send` for the next bubble.
/// It can be stepped back through, as the app's games can: the board then shows an earlier move
/// and takes none, until it is back at the newest.
///
/// Whose turn it is, and what the next bubble says, are `MessageGame`'s to decide, where they are
/// tested. This only sequences them and makes the sounds.
@MainActor
@Observable
final class MessagesGameModel {
    /// The game as the last bubble left it, or as this device's move has left it since.
    private(set) var thread: MessageGame
    /// The game as far as the board has shown it played: one move behind `thread`, or one
    /// resignation, until that has been shown.
    private(set) var shown: Game
    /// `shown` as it stood after the move the person has stepped back to; nil while the board
    /// shows it as it stands.
    private(set) var reviewed: Game?
    var showsResult = false

    @ObservationIgnored private let send: (MessageGame) -> Void
    /// The window's, which outlive this game (`MessagesSceneModel`).
    @ObservationIgnored private let sounds: SoundEffects
    @ObservationIgnored private let wins: WinCount
    /// Where the game is kept as it goes on, for the profile's Game History in the app.
    @ObservationIgnored private let history: MessagesHistory
    /// Where Sound Effects is kept, which the app's settings and this app's both change.
    @ObservationIgnored private let settings: UserDefaults

    init(
        _ thread: MessageGame,
        wins: WinCount,
        history: MessagesHistory,
        sounds: SoundEffects,
        settings: UserDefaults = .appGroup,
        send: @escaping (MessageGame) -> Void
    ) {
        self.thread = thread
        self.wins = wins
        self.history = history
        self.sounds = sounds
        self.settings = settings
        self.send = send
        shown = thread.beforeLastMove
        countWinByResignation()
        history.keep(thread)
    }

    var side: Side { thread.side }

    /// What the board shows.
    var onBoard: Game { reviewed ?? shown }

    /// How many moves the board shows played.
    var shownPly: Int { onBoard.records.count }

    /// Pieces can be picked up: it is this device's turn, the board has caught up, and it shows
    /// the game as it stands, not an earlier move.
    var canMove: Bool { thread.isMyTurn && !isBehind && reviewed == nil }

    /// The flag can be pressed: the game goes on, has a move in it, and the board has caught up.
    var canResign: Bool { thread.canResign && !isBehind }

    /// The last move, or the other person's resignation, is still to be shown.
    var isBehind: Bool {
        shown.records.count != thread.game.records.count || shown.outcome != thread.game.outcome
    }

    /// Plays the last move on the board. Called once the board is on screen, so the move is seen.
    func revealLastMove() {
        guard isBehind else { return }
        // A resignation is no move: the game ends as it stands.
        let moved = shown.records.count != thread.game.records.count
        shown = thread.game
        reviewed = nil
        if moved { play(.move) }
        afterMove(byThisDevice: false)
    }

    /// Another bubble was opened, or arrived, while this one was on screen.
    func show(_ newer: MessageGame) {
        let sameMoves = newer.game.moves == thread.game.moves && newer.side == thread.side
        guard !sameMoves || newer.game.outcome != thread.game.outcome else { return }
        // An older bubble of this game, from before one of its players resigned: Messages goes
        // on naming the bubble that was opened after another has replaced it.
        if sameMoves, newer.game.outcome == nil { return }
        let isNextMove = newer.side == side && newer.beforeLastMove.moves == shown.moves
        thread = newer
        showsResult = false
        countWinByResignation()
        history.keep(newer)
        if isNextMove {
            revealLastMove()
        } else {
            // A different game: shown as it is, since there is no move here to slide.
            shown = newer.game
            reviewed = nil
            afterMove(byThisDevice: false)
        }
    }

    // MARK: - Looking back

    /// Shows the game as it stood after its first `ply` moves, none for the start; the newest
    /// move, or past it, goes back to the game itself. As `GameController.show(ply:)` in the app:
    /// the board takes no move meanwhile, and the next move made or shown brings it back.
    func show(ply: Int) {
        let ply = max(0, ply)
        guard ply < shown.records.count else { return reviewed = nil }
        guard ply != reviewed?.records.count else { return }
        // Trusted, as the game itself was read: a friend on 1.x may have made a move 2.0 would not.
        reviewed = try? Game(shown.variant, trusting: Array(shown.moves.prefix(ply)))
    }

    // MARK: - Playing

    /// A move made on this device's board.
    func play(_ move: Move) {
        guard canMove, let events = thread.play(move) else { return }
        shown = thread.game
        play(.move)
        HapticManager.playImpact(style: .medium)
        send(thread)
        history.keep(thread)
        // Only a win made here is counted, so opening the bubble again never counts it twice.
        if events.contains(where: { if case .ended = $0 { true } else { false } }), thread.isWon {
            wins.addWin()
            HapticManager.playNotification(type: .success)
        }
        afterMove(byThisDevice: true)
    }

    /// The person here gives the game up: the next bubble says so, and the other person has won.
    func resign() {
        guard canResign, thread.resign() != nil else { return }
        shown = thread.game
        reviewed = nil
        HapticManager.playImpact(style: .medium)
        send(thread)
        history.keep(thread)
        afterMove(byThisDevice: true)
    }

    /// The move just made here, or the resignation, was never sent: the person deleted it from the
    /// message field.
    func lastMoveWasNotSent() {
        history.takeBack(thread)
    }

    /// A win the other person hands over by resigning arrives in a bubble, which may be opened
    /// any number of times: it is counted when first seen, once for the game. A win on the board
    /// is counted as its move is made here.
    private func countWinByResignation() {
        guard case .resignation = thread.game.outcome, thread.isWon,
              let game = (try? thread.link.url())?.absoluteString else { return }
        wins.addWin(forGame: game)
    }

    private func afterMove(byThisDevice: Bool) {
        if shown.outcome != nil {
            // After the piece has landed, and after a mate its king, on its side on a red tile
            // (`BoardView`), which the result would cover.
            let isMate = if case .checkmate = shown.outcome { true } else { false }
            Task {
                if isMate {
                    try? await Task.sleep(for: BoardView.checkmateTime)
                } else if !byThisDevice {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                showsResult = shown.outcome != nil
            }
        } else if shown.position.isInCheck {
            play(.check)
            HapticManager.playNotification(type: .warning)
        }
    }

    private func play(_ sound: SoundEffects.Sound) {
        guard settings.isOn(.soundEffectsEnabled) else { return }
        sounds.play(sound)
    }
}
