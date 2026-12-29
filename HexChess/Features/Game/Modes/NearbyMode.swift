import HexChessCore
import HexChessFormats

/// Someone here against someone on a device nearby, over Bluetooth. The board faces the side played
/// here, and the other side's moves come from that device, through the match.
final class NearbyMode: GameMode {
    let match: NearbyMatch
    let players: Players
    /// Neither device keeps it: a game nearby is played out while the two are together.
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay
    /// By the name their device gave, which ends in their flag.
    var recordedOpponent: GameRecord.Opponent? {
        .nearby(SharedGame.Player(name: match.opponentName), isSharePlay: match.isSharePlay)
    }

    init(match: NearbyMatch) {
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

    /// No draw by agreement nearby: the two can say so across the table, and one resign.
    let actions: [GameAction] = [.resign]
    /// Until the other player has gone, when there is nobody to tell.
    var canResign: Bool { !match.opponentLeft }
    func resign() { match.resign() }

    func ending(after game: Game) async -> Outcome? {
        await match.ending(after: game.moves)
    }
}
