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
    /// The game as it stood after the move the player has stepped back to; nil while the board
    /// shows the game as it stands. Kept here, not by the board, which holds no game.
    private(set) var reviewed: Game?

    let mode: any GameMode
    @ObservationIgnored private let reactions: [any GameReaction]
    @ObservationIgnored private var opponentTask: Task<Void, Never>?
    @ObservationIgnored private var endingTask: Task<Void, Never>?

    init(game: Game, mode: any GameMode, reactions: [any GameReaction]) {
        self.game = game
        self.mode = mode
        self.reactions = reactions
    }

    /// The side at the bottom of the board.
    var orientation: Side { mode.orientation(in: game) }

    /// The sides whose pieces can be picked up right now: nobody's, while the board shows an
    /// earlier move, or once the game is over.
    var movableSides: Set<Side> {
        isWaitingForOpponent || reviewed != nil || game.outcome != nil ? [] : mode.players.localSides
    }

    /// What the board shows: the game, or the earlier move the player has stepped back to.
    var shownGame: Game { reviewed ?? game }

    /// How many moves the board shows played.
    var shownPly: Int { shownGame.records.count }

    /// Begins play, or carries on with a resumed game. If the side to move is nobody's here, asks
    /// for its move.
    func start() {
        continuePlay()
    }

    /// A move made on the board. Ignored unless someone here is to move, and while the board
    /// shows an earlier move: what has been played is only looked at.
    func play(_ move: Move) {
        guard reviewed == nil, !isWaitingForOpponent, mode.players[game.sideToMove] == .person else { return }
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
        reviewed = nil
        game = Game(game.variant)
        continuePlay()
    }

    // MARK: - Looking back

    /// Shows the game as it stood after its first `ply` moves, none for the start; the newest
    /// move, or past it, goes back to the game itself. The game goes on meanwhile, and the next
    /// move made in it, by anyone, brings the board back to it.
    func show(ply: Int) {
        let ply = max(0, ply)
        guard ply < game.records.count else { return reviewed = nil }
        guard ply != reviewed?.records.count else { return }
        // Trusted, as the game itself was played: an opponent on 1.x may have made a move 2.0
        // would not.
        reviewed = try? Game(game.variant, trusting: Array(game.moves.prefix(ply)))
    }

    /// One move back, or one on.
    func step(by plies: Int) {
        show(ply: shownPly + plies)
    }

    // MARK: - Taking a move back

    /// How many moves an undo takes back: as far as the last move made by someone here, so that
    /// they are to move again. One in pass and play; against the CPU its reply too, or the
    /// person's move alone while the CPU is still thinking about it. None if nobody here has moved.
    private var undoablePlies: Int {
        guard let last = game.records.lastIndex(where: { mode.players[$0.piece.side] == .person }) else {
            return 0
        }
        return game.records.count - last
    }

    /// Someone here may take a move back: where the mode has it, while the game goes on. Not once
    /// it is over, when its ending has been heard by every reaction and its win counted.
    var canUndo: Bool { game.outcome == nil && mode.actions.contains(.undo) && undoablePlies > 0 }

    /// Takes back the last move made here, and the CPU's reply to it if it has made one; whatever
    /// the CPU was thinking of playing is forgotten.
    func undo() {
        // Trusted, as `show(ply:)` is: a game resumed from 1.x may hold a move 2.0 would not make.
        guard canUndo,
              let earlier = try? Game(game.variant, trusting: Array(game.moves.dropLast(undoablePlies)))
        else { return }
        opponentTask?.cancel()
        opponentTask = nil
        isWaitingForOpponent = false
        game = earlier
        reviewed = nil
        for reaction in reactions { reaction.tookBack(to: earlier) }
        continuePlay()
    }

    // MARK: - Ending the game by hand

    /// Someone here may give the game up: against someone on another device, or the CPU, while
    /// it goes on.
    var canResign: Bool { game.outcome == nil && mode.canResign }

    /// Someone here gives the game up. It ends when the mode says it has (`listenForEnding`):
    /// online, once the server has heard; against the CPU, at once.
    func resign() {
        guard canResign else { return }
        mode.resign()
    }

    /// Someone here may offer the opponent a draw.
    var canOfferDraw: Bool { game.outcome == nil && mode.canOfferDraw }

    /// The draw offered and not yet answered, while the game goes on.
    var drawOffer: DrawOffer? { game.outcome == nil ? mode.drawOffer : nil }

    func offerDraw() {
        guard canOfferDraw else { return }
        mode.offerDraw()
    }

    /// Answers the draw the opponent offered. Accepted, the game ends when the mode says it has.
    func answerDraw(accepting: Bool) {
        guard drawOffer == .theirs else { return }
        mode.answerDraw(accepting: accepting)
    }

    /// The game is being left. Stops anything still thinking about it.
    func stop() {
        opponentTask?.cancel()
        opponentTask = nil
        endingTask?.cancel()
        endingTask = nil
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
        reviewed = nil
        tell(events, of: next)
        continuePlay()
    }

    private func tell(_ events: [GameEvent], of game: Game) {
        for event in events {
            for reaction in reactions { reaction.handle(event, in: game) }
        }
    }

    private func continuePlay() {
        // The mode may still be thinking about the position before the last move.
        guard game.outcome == nil else {
            endingTask?.cancel()
            endingTask = nil
            return mode.gameEnded()
        }
        listenForEnding()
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

    /// Waits for the players to end the game as it stands, away from the board: a resignation, or
    /// a draw agreed. Asked again after every move, so that such an end comes after the moves made
    /// before it.
    private func listenForEnding() {
        endingTask?.cancel()
        let asked = game
        let mode = mode
        endingTask = Task { [weak self] in
            let outcome = await mode.ending(after: asked)
            guard let self, !Task.isCancelled, let outcome else { return }
            endingTask = nil
            end(outcome)
        }
    }

    private func end(_ outcome: Outcome) {
        guard let (ended, events) = game.ended(outcome) else { return }
        opponentTask?.cancel()
        opponentTask = nil
        isWaitingForOpponent = false
        game = ended
        reviewed = nil
        tell(events, of: ended)
        mode.gameEnded()
    }
}
