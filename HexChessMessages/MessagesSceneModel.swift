import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import Observation

/// What the iMessage app's menu says, beside the board.
enum MessagesMenu: Equatable {
    /// No game on the table: Start Game.
    case start
    /// An invitation made here is in the message field, for the person to send.
    case invitationWaits
    /// A game is on the table and it is this device's move.
    case yourTurn
    /// As `yourTurn`, in check.
    case check
    /// A game is on the table and it is the other person's move.
    case waiting
    /// The game on the table is over: for example "White wins by Checkmate!".
    case over(String)
}

/// The iMessage app's one window, in the keyboard's place and at full height alike: the game on
/// the table if there is one, whether an invitation waits to be sent, and the settings.
/// `MessagesViewController` tells it what Messages says; `MessagesScene` draws it.
@MainActor
@Observable
final class MessagesSceneModel {
    /// What only Messages can do, which `MessagesViewController` does.
    struct Actions {
        /// Puts an invitation in the message field and shows the keyboard's place, where it is.
        var invite: () -> Void
        /// Sends the invitation waiting in the message field, as its Send button would.
        var sendInvitation: () -> Void
        /// Sends the game, just after a move made here.
        var send: (MessageGame) -> Void
        var expand: () -> Void
        /// Returns once Messages has finished moving the window.
        var settled: () async -> Void
    }

    /// Messages shows the window at its full height, not in the keyboard's place.
    private(set) var isExpanded: Bool
    /// The game in the bubble last opened, received or sent. Nil when the app was opened from the
    /// app drawer, and after Start Game.
    private(set) var table: MessagesGameModel?
    /// An invitation made here is in the message field, waiting to be sent.
    private(set) var invitationWaits = false
    /// The settings are over the window, at whatever height it is: in the keyboard's place too,
    /// where the gear grew the window to show them before (Sawyer, December 2026).
    private(set) var showsSettings = false
    let wins: WinCount
    /// The size of the screen the window comes up, from which its own is known before Messages has
    /// given it one (`MessagesLayout.fullHeightWindow`).
    private(set) var screen: CGSize
    /// How far down the window the camera and the clock reach at its side, on an iPhone Duo
    /// (`UIView.statusColumnDepth`).
    private(set) var statusColumnDepth: CGFloat?

    @ObservationIgnored private let actions: Actions
    /// Every game on the table plays on these, which outlive it, so that no player is let go of
    /// mid-sound when the game is (`SoundEffects`).
    @ObservationIgnored private let sounds: SoundEffects
    @ObservationIgnored private let history: MessagesHistory
    /// The board before the first move, for the menu when no game is on the table.
    @ObservationIgnored private let newGame = Game(MessageGame.variant)

    init(isExpanded: Bool, screen: CGSize, wins: WinCount, history: MessagesHistory, sounds: SoundEffects, actions: Actions) {
        self.isExpanded = isExpanded
        self.screen = screen
        self.wins = wins
        self.history = history
        self.sounds = sounds
        self.actions = actions
    }

    // MARK: - What it shows

    var menu: MessagesMenu {
        if invitationWaits { return .invitationWaits }
        guard let table else { return .start }
        let game = table.thread.game
        if let outcome = game.outcome { return .over(outcome.resultText(in: game.variant)) }
        guard table.thread.isMyTurn else { return .waiting }
        return game.position.isInCheck ? .check : .yourTurn
    }

    /// What the board shows: the game on the table, or the pieces set up.
    var boardGame: Game { table?.onBoard ?? newGame }

    /// The last move of the game on the table, in words: "Bishop took pawn on k7".
    var lastMove: String? { table?.thread.game.lastMoveLine }

    /// The side at the bottom of the board. Whoever invites plays Black, so with no game the
    /// board is already seen from Black's side, and Start Game does not turn it round.
    var boardSide: Side { table?.side ?? .black }

    // MARK: - What Messages says

    /// Messages moved the window between the keyboard's place and its full height.
    func windowChanged(isExpanded: Bool) {
        guard isExpanded != self.isExpanded else { return }
        self.isExpanded = isExpanded
        if !isExpanded {
            // In the keyboard's place the board is a picture of the game as it stands.
            table?.show(ply: .max)
        }
    }

    /// The window was laid out: on this screen, which an iPhone Duo changes as it is opened, closed
    /// or turned, and with the system's column this far down its side.
    func windowPlaced(on screen: CGSize, statusColumnDepth: CGFloat?) {
        if screen != self.screen { self.screen = screen }
        if statusColumnDepth != self.statusColumnDepth { self.statusColumnDepth = statusColumnDepth }
    }

    /// A bubble was opened or arrived, or the app was opened from the app drawer (nil).
    func show(_ game: MessageGame?) {
        guard let game else {
            table = nil
            return
        }
        invitationWaits = false
        if let table {
            table.show(game)
        } else {
            table = MessagesGameModel(game, wins: wins, history: history, sounds: sounds, send: actions.send)
        }
    }

    /// The invitation in the message field was sent: its game is on the table, and waits for the
    /// other person's first move.
    func invitationSent(_ game: MessageGame) {
        table = nil
        show(game)
    }

    /// The invitation in the message field was deleted, or never got there.
    func invitationCancelled() {
        invitationWaits = false
    }

    // MARK: - What the person does

    /// Start Game, New Game and Rematch: an invitation, for the person to send. Start Game again,
    /// with the invitation still in the message field, sends it (Sawyer, December 2026).
    func startGame() {
        if invitationWaits {
            actions.sendInvitation()
            return
        }
        table = nil
        invitationWaits = true
        actions.invite()
    }

    /// The board, at the window's full height.
    func openBoard() {
        actions.expand()
    }

    /// From a game being laid out at the window's full height to its last move being played. The
    /// window takes about half of it to come up the screen, or the board to glide to the middle,
    /// and Messages says nothing when a window opened by a tap on a bubble has arrived: played 350
    /// ms in, the move was over before there was a board to see it on (Sawyer, December 2026).
    private static let revealDelay = Duration.milliseconds(900)

    /// Plays the last move of the bubble that was opened, once the board is at the window's full
    /// height and has stopped moving, so that the move is seen. Called as soon as the game is laid
    /// out there.
    func revealLastMove() async {
        guard isExpanded, let table, table.isBehind else { return }
        let seen = ContinuousClock.now + Self.revealDelay
        await actions.settled()
        // Where Messages does say the window has stopped, and later, not on the heels of that.
        let still = ContinuousClock.now + .milliseconds(350)
        do { try await Task.sleep(until: max(seen, still), clock: .continuous) } catch { return }
        guard isExpanded, table === self.table else { return }
        table.revealLastMove()
    }

    func openSettings() {
        showsSettings = true
    }

    func closeSettings() {
        showsSettings = false
    }
}

extension Outcome {
    /// For example "White wins by Checkmate!", by the scoring of `variant`, or "Draw by Stalemate!".
    func resultText(in variant: Variant) -> String {
        let method = NSLocalizedString(methodName, comment: "How a game ended (Checkmate, Fifty-Move Rule)")
        guard let winner = winnerName(in: variant) else {
            // A draw has no winner, so it has a line of its own.
            return String(
                format: NSLocalizedString("Draw by %@!", comment: "Game over message: Draw by {Method}!"), method)
        }
        return String(
            format: NSLocalizedString("%@ wins by %@!", comment: "Game over message: {Winner Color} wins by {Method}!"),
            NSLocalizedString(winner, comment: "Winner color (white/black)"), method)
    }
}
