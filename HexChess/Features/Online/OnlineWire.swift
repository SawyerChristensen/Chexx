import Foundation
import HexChessCore
import HexChessFormats

// The games, frames and players as the server writes them (`docs/CLOUDFLARE_PLAN.md` §4;
// `Backend/cloudflare/src/games/match.ts`, `src/durable/game-object.ts`). `Tests/Support/Wire`
// holds an example of each, which both the app's tests and the server's read.

extension OnlineGame: Decodable {
    private enum Key: String, CodingKey {
        case code, status, black, white, moves, end, rated, ratings, random, drawOffer
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        let pairs = try container.decode([[Int]].self, forKey: .moves)
        do {
            moves = try pairs.enumerated().map { ply, pair in try OnlineMoves.move(from: pair, ply: ply) }
        } catch {
            throw DecodingError.dataCorruptedError(forKey: .moves, in: container, debugDescription: "\(error)")
        }
        code = try container.decode(String.self, forKey: .code)
        guard let status = Status(rawValue: try container.decode(String.self, forKey: .status)) else {
            throw DecodingError.dataCorruptedError(forKey: .status, in: container, debugDescription: "status")
        }
        self.status = status
        black = try container.decode(Seat.self, forKey: .black)
        white = try container.decodeIfPresent(Seat.self, forKey: .white)
        end = try container.decodeIfPresent(End.self, forKey: .end)
        rated = try container.decodeIfPresent(Bool.self, forKey: .rated)
        ratings = try container.decodeIfPresent(Ratings.self, forKey: .ratings)
        isRandomMatch = try container.decodeIfPresent(Bool.self, forKey: .random) ?? false
        drawOffer = try container.decodeIfPresent(String.self, forKey: .drawOffer).flatMap(Side.init(wireName:))
    }
}

extension OnlineGame.Seat: Decodable {
    private enum Key: String, CodingKey {
        case id, name, country, avatar, rating
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        country = try container.decodeIfPresent(String.self, forKey: .country) ?? ""
        avatar = try container.decodeIfPresent(String.self, forKey: .avatar)
        rating = try container.decodeIfPresent(Int.self, forKey: .rating)
    }
}

extension OnlineGame.End: Decodable {
    private enum Key: String, CodingKey {
        case kind, winner, ply
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        kind = try container.decode(String.self, forKey: .kind)
        winner = try container.decodeIfPresent(String.self, forKey: .winner).flatMap(Side.init(wireName:))
        ply = try container.decode(Int.self, forKey: .ply)
    }
}

/// What the server sends down a game's socket.
enum GameFrame: Decodable, Equatable {
    /// The game as it stands, first thing, and again after every reconnection.
    case game(OnlineGame)
    /// White's seat is taken: the game has begun.
    case joined(white: OnlineGame.Seat, black: OnlineGame.Seat)
    /// A move, the `ply`th, counted from 0, as two numbers.
    case move(ply: Int, move: [Int])
    /// A draw was offered by that side; or with nobody, the offer is gone: declined, or left
    /// behind by a move.
    case draw(by: Side?)
    /// The game is over, and whether it counted.
    case over(end: OnlineGame.End?, rated: Bool, ratings: OnlineGame.Ratings?)
    /// A move or report this device sent was turned down.
    case refused(ply: Int?, reason: String)
    /// Anything this version does not know.
    case other

    private enum Key: String, CodingKey {
        case t, game, seat, black, ply, move, outcome, rated, ratings, reason, by
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        switch try container.decode(String.self, forKey: .t) {
        case "game":
            self = .game(try container.decode(OnlineGame.self, forKey: .game))
        case "joined":
            self = .joined(white: try container.decode(OnlineGame.Seat.self, forKey: .seat),
                           black: try container.decode(OnlineGame.Seat.self, forKey: .black))
        case "move":
            self = .move(ply: try container.decode(Int.self, forKey: .ply),
                         move: try container.decode([Int].self, forKey: .move))
        case "draw":
            self = .draw(by: try container.decodeIfPresent(String.self, forKey: .by).flatMap(Side.init(wireName:)))
        case "over":
            self = .over(end: try container.decodeIfPresent(OnlineGame.End.self, forKey: .outcome),
                         rated: try container.decodeIfPresent(Bool.self, forKey: .rated) ?? false,
                         ratings: try container.decodeIfPresent(OnlineGame.Ratings.self, forKey: .ratings))
        case "refused":
            self = .refused(ply: try container.decodeIfPresent(Int.self, forKey: .ply),
                            reason: try container.decodeIfPresent(String.self, forKey: .reason) ?? "")
        default:
            self = .other
        }
    }
}

extension OnlineGame {
    /// The game after `frame`. Nil for a frame that does not change it, or a move out of turn,
    /// which the next `game` frame mends.
    func applying(_ frame: GameFrame) -> OnlineGame? {
        var game = self
        switch frame {
        case .game(let newer):
            return newer
        case .joined(let white, let black):
            game.white = white
            game.black = black
            game.status = .playing
        case .move(let ply, let pair):
            guard ply == moves.count, let move = try? OnlineMoves.move(from: pair, ply: ply) else { return nil }
            game.moves.append(move)
        case .draw(let side):
            game.drawOffer = side
        case .over(let end, let rated, let ratings):
            game.status = .over
            game.end = end ?? game.end
            game.rated = rated
            game.ratings = ratings
            game.drawOffer = nil
        case .refused, .other:
            return nil
        }
        return game
    }
}

/// What the server sends down the Random Match socket.
struct QueueFrame: Decodable {
    /// `waiting` unless someone is there at once, then `matched` with the game's code, after which
    /// the server closes the socket.
    let t: String
    let code: String?
    /// With `waiting`: how many played in the last day, and how many seconds a search usually takes.
    /// Null where the server cannot tell, and absent from one older than December 2026.
    let players: Int?
    let wait: Double?

    var outlook: MatchOutlook {
        MatchOutlook(playersToday: players, usualWait: wait.map { .seconds($0) })
    }
}

/// `POST /v1/games/<code>/moves`.
struct MoveRequest: Encodable {
    let ply: Int
    let move: [Int]
}

/// `POST /v1/games/<code>/end`.
struct EndReport: Encodable {
    let ply: Int
    let outcome: String
}

/// An empty JSON body, `{}`: `POST /v1/games`, `…/join` and `…/resign`.
struct EmptyRequest: Encodable {}

/// `POST /v1/games/<code>/draw`: `offer`, `accept` or `decline`.
struct DrawRequest: Encodable {
    let action: String
}

/// `PUT /v1/games/<code>/live-activity`: where the Lock Screen's activity of the game is reached,
/// which the server sends the opponent's moves while the app is asleep.
struct LiveActivityRequest: Encodable {
    /// The activity's push token, in hex.
    let token: String
    /// A build run from Xcode, whose token only APNs' sandbox knows.
    let sandbox: Bool
    /// The opponent as the activity names them: the server's pushes name them so too.
    let opponentName: String
}

/// `GET /v1/players/<id>`.
struct PublicPlayer: Decodable {
    let id: String
    let name: String?
    let country: String?
    let avatar: String?
    let photoURL: String?
}

/// `GET /v1/leaderboard`.
struct LeaderboardAnswer: Decodable {
    let rows: [Row]

    struct Row: Decodable {
        let rank: Int
        let id: String
        let name: String?
        let country: String?
        let elo: Int
        let avatar: String?
        let photoURL: String?
    }
}
