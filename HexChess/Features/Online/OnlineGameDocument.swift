import HexChessCore
import HexChessFormats

/// An online game as the server keeps it: the document `games/{code}`.
///
/// 1.x reads and writes the same document, and so do the Cloud Functions in `Backend/`, so every
/// field name and value here is permanent (plan, section 3). `fields` gives back what 1.x writes.
struct OnlineGameDocument: Equatable, Sendable {
    /// One of the two players. The first plays Black: whoever made the code, or whoever the
    /// matchmaking function found first. The second plays White.
    struct Seat: Equatable, Sendable {
        let playerID: String
        let side: Side
        /// The rating the player came in with. The change at the end is worked out from these, so
        /// it does not matter what either rating has become since.
        let elo: Int
    }

    var first: Seat
    var second: Seat?
    var moves: [Move]
    /// `waiting` until the second player joins, then `in-progress`. 1.x never changes it again.
    var status: String
    /// Made by the matchmaking function, between strangers.
    var isRandomMatch: Bool
    /// One player has seen the game end; the second to see it deletes the document.
    var readyToDelete: Bool

    static let waiting = "waiting"
    static let inProgress = "in-progress"

    /// A new game, waiting for someone to join with its code.
    init(creator playerID: String, elo: Int) {
        first = Seat(playerID: playerID, side: .black, elo: elo)
        second = nil
        moves = []
        status = Self.waiting
        isRandomMatch = false
        readyToDelete = false
    }

    /// Nil if the fields are not a game: no first player, or moves that cannot be read, such as a
    /// variant this version does not have.
    init?(fields: [String: Any]) {
        guard let firstID = fields["player1Id"] as? String,
              let moves = try? OnlineMoves.moves(from: fields["hexPgn"] as? [Int] ?? []) else { return nil }
        // 1.x's defaults for a field that is missing.
        first = Seat(
            playerID: firstID, side: Self.side(fields["player1Color"]) ?? .black,
            elo: fields["player1Elo"] as? Int ?? 1000)
        second = (fields["player2Id"] as? String).map {
            Seat(playerID: $0, side: Self.side(fields["player2Color"]) ?? .white,
                 elo: fields["player2Elo"] as? Int ?? 1000)
        }
        self.moves = moves
        status = fields["status"] as? String ?? ""
        isRandomMatch = fields["isRandomMatch"] as? Bool ?? false
        readyToDelete = fields["readyToDelete"] as? Bool ?? false
    }

    /// The seat of `playerID`, nil if they are not playing.
    func seat(of playerID: String) -> Seat? {
        if first.playerID == playerID { return first }
        if second?.playerID == playerID { return second }
        return nil
    }

    /// The other player, nil while nobody has joined.
    func opponent(of playerID: String) -> Seat? {
        if first.playerID == playerID { return second }
        if second?.playerID == playerID { return first }
        return nil
    }

    // MARK: - What is written, as 1.x writes it

    /// A new game. `lastUpdated`, the server's clock, is added by whatever writes it.
    var fields: [String: Any] {
        var fields: [String: Any] = [
            "player1Id": first.playerID,
            "player1Color": Self.name(of: first.side),
            "player1Elo": first.elo,
            "hexPgn": (try? Self.hexPgn(moves)) ?? [],
            "status": status,
        ]
        if let second { fields.merge(Self.joinFields(second)) { $1 } }
        if isRandomMatch { fields["isRandomMatch"] = true }
        if readyToDelete { fields["readyToDelete"] = true }
        return fields
    }

    /// What joining a game changes.
    static func joinFields(_ seat: Seat) -> [String: Any] {
        ["player2Id": seat.playerID, "player2Color": name(of: seat.side), "player2Elo": seat.elo,
         "status": inProgress]
    }

    /// The field `hexPgn`: every move so far, in 1.x's bytes. Empty before the first move, as 1.x
    /// writes a new game. Throws for a move 1.x's bytes cannot hold, which no Gliński game has.
    static func hexPgn(_ moves: [Move]) throws -> [Int] {
        moves.isEmpty ? [] : try OnlineMoves.field(for: moves)
    }

    private static func name(of side: Side) -> String { side == .white ? "white" : "black" }

    private static func side(_ field: Any?) -> Side? {
        switch field as? String {
        case "white": .white
        case "black": .black
        default: nil
        }
    }
}
