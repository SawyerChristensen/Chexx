import Foundation
import HexChessCore

/// An online game as the server keeps it (`GET /v1/games/<code>`; `docs/CLOUDFLARE_PLAN.md` §4).
///
/// Whoever made the code sits as Black and whoever joins as White, who moves first, as in 1.x;
/// Random Match seats the first to come as Black.
struct OnlineGame: Equatable, Sendable {
    let code: String
    var status: Status
    var black: Seat
    /// Nil until someone joins.
    var white: Seat?
    var moves: [Move]
    /// Nil until the game is over.
    var end: End?
    /// Whether the result counted for the ratings: false against a guest, past the day's limit
    /// for the same two players, or when the end was in dispute. Nil until the server knows.
    var rated: Bool?
    /// Each side's rating before and after, for a rated game once it is over.
    var ratings: Ratings?
    /// Made by Random Match, between strangers, whose photos are not shown.
    var isRandomMatch: Bool

    enum Status: String, Sendable {
        case waiting, playing, over
    }

    /// One of the two players, as the game began.
    struct Seat: Equatable, Sendable {
        let id: String
        var name: String
        var country: String
        /// The version of their photo on the server, nil without one.
        var avatar: String?
        /// Their rating as the game began; nil for a guest.
        var rating: Int?
    }

    struct End: Equatable, Sendable {
        /// `checkmate`, `stalemate`, `quietMoveLimit` or `repetition` on the board; `abandoned` after
        /// 90 days without a move, or `disputed` when the two apps and the server disagreed.
        let kind: String
        let winner: Side?
        /// How many moves had been played.
        let ply: Int
    }

    /// As the server writes them: `{black: {before, after}, white: {before, after}}`.
    struct Ratings: Equatable, Sendable, Decodable {
        let black: Change
        let white: Change

        struct Change: Equatable, Sendable, Decodable {
            let before: Int
            let after: Int
        }

        subscript(side: Side) -> Change { side == .white ? white : black }
    }

    /// The side `playerID` plays, nil if they are not playing.
    func side(of playerID: String) -> Side? {
        if black.id == playerID { return .black }
        if white?.id == playerID { return .white }
        return nil
    }

    /// The other player, nil while nobody has joined or for someone not playing.
    func opponent(of playerID: String) -> Seat? {
        switch side(of: playerID) {
        case .black: white
        case .white: black
        case nil: nil
        }
    }
}

extension Outcome {
    /// As the server writes an end it saw: "checkmate white", "stalemate black", "repetition",
    /// "quietMoveLimit".
    var wireName: String {
        switch self {
        case .checkmate(let winner): "checkmate \(winner.wireName)"
        case .stalemate(let winner): "stalemate \(winner.wireName)"
        case .quietMoveLimit: "quietMoveLimit"
        case .repetition: "repetition"
        }
    }
}

extension Side {
    /// "white" or "black", as the server and 1.x write a side.
    var wireName: String { self == .white ? "white" : "black" }

    init?(wireName: String) {
        switch wireName {
        case "white": self = .white
        case "black": self = .black
        default: return nil
        }
    }
}
