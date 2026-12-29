import HexChessCore
import HexChessFormats

/// Who plays each side of a game.
struct Players: Hashable, Sendable {
    enum Player: Hashable, Sendable {
        /// Someone holding this device.
        case person
        case cpu
        /// Someone on another device, online or nearby; or, in a game only looked at, whoever
        /// played it (`ReplayMode`).
        case remote
    }

    var white: Player
    var black: Player

    subscript(side: Side) -> Player { side == .white ? white : black }

    /// The sides someone holding this device plays: only these can be moved on the board, and
    /// only their wins are celebrated.
    var localSides: Set<Side> { Set(Side.allCases.filter { self[$0] == .person }) }
}

/// What the players of a game can do to it from under the board, besides move (`GameControls`).
enum GameAction: Hashable, Sendable {
    /// Take the last move back: where everyone who could object is on this device, or is the CPU.
    /// How far back is the controller's to say (`GameController.undo`).
    case undo
    case resign, offerDraw
}

/// A draw one player has offered and the other has not yet answered.
enum DrawOffer: Equatable, Sendable {
    /// Offered from this device.
    case ours
    /// Offered to this device, to accept or decline.
    case theirs
}

/// A way of playing: who plays each side, where the game is kept, and how a side that nobody here
/// plays chooses its move. Adding a mode is one file beside this one, plus a menu row.
@MainActor
protocol GameMode: AnyObject {
    var players: Players { get }
    /// Where a game in progress is kept between launches. Nil if it is kept elsewhere.
    var saveSlot: SaveSlot? { get }
    /// Who the opponent is, as a saved game records it. Read only when there is a `saveSlot`.
    var savedOpponent: SavedGame.Opponent { get }
    /// Who the opponent is, as the player's history of games records it (`HistoryReaction`). Nil
    /// for a game it does not keep.
    var recordedOpponent: GameRecord.Opponent? { get }

    /// The side at the bottom of the board.
    func orientation(in game: Game) -> Side

    /// The move for the side to move, which nobody here plays. Nil if there is none, or if the
    /// task asking was cancelled. It is played on trust, since an online opponent may be on 1.x,
    /// whose rules differ a little.
    func opponentMove(in game: Game) async -> Move?

    /// It is the turn of someone here. `cell` is the piece they hold, if any.
    func personIsThinking(in game: Game, holding cell: Cell?)

    /// The game is being left or started again. Stops anything still working on it.
    func stop()

    /// The game on the board is over, and the screen still shows it. Stops anything still working
    /// on it, as `stop()` does, unless the mode has more to do before the game is left.
    func gameEnded()

    // MARK: Ending the game away from the board

    /// What this way of playing has under the board, in order: the buttons a game of it shows
    /// from first move to last, whether or not they can be pressed right now.
    var actions: [GameAction] { get }

    /// Someone here may give the game up: where the opponent is on another device, or is the CPU.
    var canResign: Bool { get }
    /// Someone here gives the game up. `ending(after:)` says when that has ended it.
    func resign()

    /// Someone here may offer the opponent a draw now.
    var canOfferDraw: Bool { get }
    /// The draw offered and not yet answered, if there is one.
    var drawOffer: DrawOffer? { get }
    func offerDraw()
    /// Answers the draw offered to this device.
    func answerDraw(accepting: Bool)

    /// How the game ended, once its players have ended it themselves: one resigned, or a draw was
    /// agreed. Waits until then, and until `game` has every move made before that; nil if it never
    /// happens, or the task asking was cancelled.
    func ending(after game: Game) async -> Outcome?
}

extension GameMode {
    var recordedOpponent: GameRecord.Opponent? { nil }

    func opponentMove(in game: Game) async -> Move? { nil }
    func personIsThinking(in game: Game, holding cell: Cell?) {}
    func stop() {}
    func gameEnded() { stop() }

    var actions: [GameAction] { [] }
    var canResign: Bool { false }
    func resign() {}
    var canOfferDraw: Bool { false }
    var drawOffer: DrawOffer? { nil }
    func offerDraw() {}
    func answerDraw(accepting: Bool) {}
    func ending(after game: Game) async -> Outcome? { nil }
}
