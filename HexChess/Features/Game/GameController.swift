import HexChessCore
import Observation

/// Plays a game. Holds it, takes the moves made on the board, asks the mode for the moves nobody
/// here makes, and tells each reaction what happened.
///
/// Knows nothing of sounds, files, achievements or the network: those are reactions. So "where does
/// the check sound happen?" has one answer, `SoundReaction`.
@MainActor
@Observable
final class GameController {
    private(set) var game: Game
    /// A side nobody here plays is choosing its move.
    private(set) var isWaitingForOpponent = false

    let mode: any GameMode
    @ObservationIgnored private let reactions: [any GameReaction]
    @ObservationIgnored private var opponentTask: Task<Void, Never>?

    init(game: Game, mode: any GameMode, reactions: [any GameReaction]) {
        self.game = game
        self.mode = mode
        self.reactions = reactions
    }

    /// The side at the bottom of the board.
    var orientation: Side { mode.orientation(in: game) }

    /// The sides whose pieces can be picked up right now.
    var movableSides: Set<Side> { isWaitingForOpponent ? [] : mode.players.localSides }

    /// Begins play, or carries on with a resumed game. If the side to move is nobody's here, asks
    /// for its move.
    func start() {
        continuePlay()
    }

    /// A move made on the board. Ignored unless someone here is to move.
    func play(_ move: Move) {
        guard !isWaitingForOpponent, mode.players[game.sideToMove] == .person else { return }
        apply(move)
    }

    /// Someone here picked up the piece on `cell`, or put it down (nil).
    func pickedUp(_ cell: Cell?) {
        guard game.outcome == nil, !isWaitingForOpponent,
              mode.players[game.sideToMove] == .person else { return }
        mode.personIsThinking(in: game, holding: cell)
    }

    /// The same players, from the start.
    func rematch() {
        stop()
        game = Game(game.variant)
        continuePlay()
    }

    /// The game is being left. Stops anything still thinking about it.
    func stop() {
        opponentTask?.cancel()
        opponentTask = nil
        isWaitingForOpponent = false
        mode.stop()
    }

    // MARK: - Playing

    /// - Parameter trusted: the opponent's move, which their rules allowed. See `GameMode.opponentMove`.
    private func apply(_ move: Move, trusted: Bool = false) {
        guard let (next, events) = try? (trusted ? game.playing(trusting: move) : game.playing(move)) else {
            return
        }
        game = next
        for event in events {
            for reaction in reactions { reaction.handle(event, in: next) }
        }
        continuePlay()
    }

    private func continuePlay() {
        // The mode may still be thinking about the position before the last move.
        guard game.outcome == nil else { return mode.gameEnded() }
        if mode.players[game.sideToMove] == .person {
            mode.personIsThinking(in: game, holding: nil)
        } else {
            askOpponent()
        }
    }

    private func askOpponent() {
        let asked = game
        let mode = mode
        isWaitingForOpponent = true
        opponentTask = Task { [weak self] in
            // The mode does its thinking somewhere other than here: this task is on the main actor.
            let move = await mode.opponentMove(in: asked)
            guard let self, !Task.isCancelled else { return }
            isWaitingForOpponent = false
            if let move { apply(move, trusted: true) }
        }
    }
}
