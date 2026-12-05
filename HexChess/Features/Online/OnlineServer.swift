import Foundation
import HexChessCore

/// The server online games are played through, no wider than they need it.
///
/// Live, it is Firestore (`FirestoreServer`). In tests, UI tests and previews it is `InMemoryServer`,
/// which keeps the same documents in memory, so everything above this protocol runs without a
/// network and never touches the real Firebase project.
@MainActor
protocol OnlineServer: AnyObject {
    // MARK: Games, `games/{code}`

    /// Nil if there is no such game, or it is not one this version can play.
    func game(_ code: String) async throws -> OnlineGameDocument?
    /// Writes a new game under `code`. False, writing nothing, if the code is taken.
    func create(_ game: OnlineGameDocument, code: String) async throws -> Bool
    /// Takes the second seat of a waiting game.
    func join(_ code: String, as seat: OnlineGameDocument.Seat) async throws
    /// Replaces the game's moves with these, which carry on from the ones it has.
    func send(_ moves: [Move], to code: String) async throws
    func markReadyToDelete(_ code: String) async throws
    func delete(_ code: String) async throws
    /// Calls `onChange` with the game soon after it is called, then after every change, until the
    /// watch is cancelled. Nil once the game is deleted.
    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGameDocument?) -> Void) -> any OnlineWatch

    // MARK: Matchmaking, `matchmakingQueue/{playerID}`

    /// Puts the player in the queue that a Cloud Function pairs two at a time.
    func enterQueue(_ playerID: String, elo: Int) async throws
    /// Calls `onMatch` with the code of the game the player was paired into.
    func watchQueue(_ playerID: String, onMatch: @escaping @MainActor (String) -> Void) -> any OnlineWatch
    func leaveQueue(_ playerID: String) async throws

    // MARK: Players, `users/{playerID}`

    /// Nil if the player has no profile, which a guest never has.
    func profile(of playerID: String) async throws -> PlayerProfile?
    /// Nil if the player has no rating yet.
    func elo(of playerID: String) async throws -> Int?
    /// Each player writes only their own rating; the server refuses anything else.
    func setElo(_ elo: Int, of playerID: String) async throws
    /// The highest-rated players, best first.
    func leaderboard(limit: Int) async throws -> [LeaderboardEntry]
}

/// Something the server keeps telling us about until it is cancelled.
@MainActor
protocol OnlineWatch: AnyObject {
    func cancel()
}

/// Another player as the game screen shows them.
struct PlayerProfile: Equatable, Sendable {
    var name: String?
    var photoURL: URL?
    /// A region code such as "NZ", or empty.
    var country: String = ""
    /// A JPEG in base64, uploaded by players with no Google photo so that opponents see something.
    var gameCenterPhoto: String?

    /// 1.x's field names.
    init(fields: [String: Any]) {
        name = fields["displayName"] as? String
        photoURL = (fields["profileImageURL"] as? String).flatMap(URL.init(string:))
        country = fields["country"] as? String ?? ""
        gameCenterPhoto = fields["gameCenterPhotoBase64"] as? String
    }

    init(name: String?, photoURL: URL? = nil, country: String = "", gameCenterPhoto: String? = nil) {
        self.name = name
        self.photoURL = photoURL
        self.country = country
        self.gameCenterPhoto = gameCenterPhoto
    }
}

/// One row of the leaderboard.
struct LeaderboardEntry: Identifiable, Equatable, Sendable {
    /// The player's id.
    let id: String
    let name: String
    let country: String
    let elo: Int
    /// Their Game Center photo (Play Games on Android), a small JPEG. Nil for a player who has not
    /// moved to either yet.
    let avatar: Data?

    /// Nil for a player with no rating, who is not on the board.
    init?(id: String, fields: [String: Any]) {
        guard let elo = fields["eloScore"] as? Int else { return nil }
        self.id = id
        self.elo = elo
        name = fields["displayName"] as? String ?? "Player"
        country = fields["country"] as? String ?? ""
        avatar = (fields["avatar"] as? String).flatMap { Data(base64Encoded: $0) }
    }
}
