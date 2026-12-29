import HexChessCore
import HexChessFormats

/// Someone here against someone on another device. The board faces the side played here, and the
/// other side's moves come from the server, through the match.
final class OnlineMode: GameMode {
    let match: OnlineMatch
    let players: Players
    /// The server keeps the game, not this device.
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay
    /// By their name, and a friend by their id too, for their photo; not a stranger from Random
    /// Match, whose photo is not shown (`GameSeat.playerID`).
    var recordedOpponent: GameRecord.Opponent? {
        let name = match.opponentName.map { Country.name($0.name, withFlagOf: $0.country) }
        return .online(
            SharedGame.Player(name: name, id: match.isRandomMatch ? nil : match.opponentID),
            code: match.code, isRandomMatch: match.isRandomMatch)
    }

    init(match: OnlineMatch) {
        self.match = match
        players = match.side == .white
            ? Players(white: .person, black: .remote) : Players(white: .remote, black: .person)
    }

    func orientation(in game: Game) -> Side { match.side }

    func opponentMove(in game: Game) async -> Move? {
        await match.move(after: game.moves)
    }

    func stop() {
        match.leave()
    }

    /// Nothing to stop: the match still sends the last move and the end seen here, and hears
    /// the server's end and ratings, which the game-over window shows. It leaves with the screen.
    func gameEnded() {}

    // MARK: Resigning, and agreeing a draw: the server's to settle, through the match

    let actions: [GameAction] = [.resign, .offerDraw]
    var canResign: Bool { match.isBeingPlayed && !match.isResigning }
    func resign() { match.resign() }

    var canOfferDraw: Bool { match.canOfferDraw }
    var drawOffer: DrawOffer? { match.drawOffer }
    func offerDraw() { match.offerDraw() }
    func answerDraw(accepting: Bool) { match.answerDraw(accepting: accepting) }

    func ending(after game: Game) async -> Outcome? {
        await match.ending(after: game.moves)
    }
}
