import Foundation

/// Whole games 1.x played, for the tests of its rules that need real games to replay: captures,
/// promotions and en passant, not just quiet opening moves.
///
/// Phase 0 recorded them (`Tests/Support/Fixtures/v1-games.json`), so they are the same on every
/// run and cost nothing to make. They used to be played afresh by 1.x's CPU at the start of each
/// run, which was the slowest thing the tests did.
enum RecordedGames {
    struct Game: Decodable {
        let hexPgn: [UInt8]
    }

    static let games: [Game] = {
        let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../Support/Fixtures/v1-games.json")
        // A missing fixture fails every test that replays one, which says where to look.
        guard let data = try? Data(contentsOf: fixtures),
              let games = try? JSONDecoder().decode([Game].self, from: data) else { return [] }
        return games
    }()

    /// One game, for the tests that only need a single recorded history.
    static var first: Game { games[0] }

    static func prefix(_ count: Int) -> [Game] {
        precondition(count <= games.count, "there are \(games.count) recorded games")
        return Array(games.prefix(count))
    }
}
