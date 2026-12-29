import Foundation
import HexChessCore
import HexChessFormats
import Testing

/// The history's folder of games: which file a game goes to as it is played, left and picked up
/// again, and what the iMessage app's bubbles add to it.
@Suite final class GameHistoryTests {
    let history = GameHistory(
        directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let start = Date(timeIntervalSince1970: 1_798_540_000)
    let mate = SharedGameTests.mate

    deinit { try? FileManager.default.removeItem(at: history.directory) }

    func game(_ plies: Int) throws -> Game { try Game(.glinski, replaying: Array(mate.prefix(plies))) }

    /// A bubble with the first `plies` moves of the mate, or `moves`, as one side's device reads it.
    func bubble(_ plies: Int, as side: Side = .black, resigned: Side? = nil, moves: [Move]? = nil) throws -> MessageGame {
        let link = MessageLink(moves: moves ?? Array(mate.prefix(plies)), blackPlayerID: "black", resigned: resigned)
        return try #require(MessageGame(link, viewerID: side == .black ? "black" : "white", viewerSentIt: false))
    }

    @Test func noFolderIsNoGames() {
        #expect(history.games().isEmpty)
    }

    @Test func aGameIsOneFileFromItsFirstMoveToItsLast() throws {
        var record: GameRecord?
        for ply in 1...mate.count {
            record = history.keep(
                try game(ply), as: record, against: .cpu(level: "hard"), side: .white, at: start + Double(ply))
            #expect(history.games() == [record])
        }
        let kept = try #require(history.games().first)
        #expect(kept.startedAt == start + 1)
        #expect(kept.playedAt == start + Double(mate.count))
        #expect(kept.outcome == .checkmate(winner: .white))
        #expect(kept.moves == mate)
    }

    @Test func theLastPlayedComesFirst() throws {
        let old = history.keep(try game(3), as: nil, against: .passAndPlay, side: nil, at: start)
        let new = history.keep(try game(3), as: nil, against: .passAndPlay, side: nil, at: start)
        #expect(old.id != new.id, "two games begun in the same millisecond are two files")
        let picked = history.keep(try game(4), as: old, against: .passAndPlay, side: nil, at: start + 60)
        #expect(history.games() == [picked, new])
    }

    @Test func aFileThatIsNoGameIsPassedOver() throws {
        history.keep(try game(3), as: nil, against: .passAndPlay, side: nil, at: start)
        try Data("not a game".utf8).write(to: history.directory.appendingPathComponent("cpu-1.txt"))
        #expect(history.games().count == 1)
    }

    @Test func aGamePickedUpAgainIsTheOneThatGotFurthest() throws {
        let cpu = GameRecord.Opponent.cpu(level: "hard")
        history.keep(try game(2), as: nil, against: cpu, side: .white, at: start + 9)
        let left = history.keep(try game(6), as: nil, against: cpu, side: .white, at: start)
        history.keep(try game(6), as: nil, against: .cpu(level: "easy"), side: .white, at: start)
        history.keep(try game(6), as: nil, against: cpu, side: .black, at: start)

        #expect(history.game(leadingTo: try game(6).moves, against: cpu, as: .white) == left)
        history.keep(try game(17), as: left, against: cpu, side: .white, at: start)
        #expect(history.game(leadingTo: mate, against: cpu, as: .white)?.moves.count == 2, "a finished game is over")
    }

    @Test func anOnlineGameIsKnownByItsCode() throws {
        func ada(_ name: String, _ code: String) -> GameRecord.Opponent {
            .online(.init(name: name), code: code, isRandomMatch: false)
        }
        let first = history.keep(try game(3), as: nil, against: ada("Ada", "ABCDEF"), side: .white, at: start)
        history.keep(try game(3), as: nil, against: ada("Ada", "GHIJKL"), side: .white, at: start)
        #expect(first.id == "online-ABCDEF")
        #expect(history.game(leadingTo: mate, against: ada("Ada L.", "ABCDEF"), as: .white) == first)
        #expect(history.game(leadingTo: mate, against: ada("Ada", "ZZZZZZ"), as: .white) == nil)
    }

    // MARK: - Messages

    @Test func aGameInMessagesIsOneGameHoweverManyBubbles() throws {
        history.keep(try bubble(0))
        #expect(history.games().count == 0, "an invitation is no game yet")
        for plies in [1, 2, 3, 4, 7, 8] { history.keep(try bubble(plies), at: start + Double(plies)) }
        let kept = try #require(history.games().first)
        #expect(history.games().count == 1)
        #expect(kept.opponent == .messages)
        #expect(kept.side == .black)
        #expect(kept.moves == Array(mate.prefix(8)))

        // An older bubble of it, opened again, and the newest.
        history.keep(try bubble(3), at: start + 100)
        history.keep(try bubble(8), at: start + 100)
        #expect(history.games() == [kept])

        history.keep(try bubble(8, resigned: .white), at: start + 200)
        #expect(history.games().map(\.outcome) == [.resignation(winner: .black)])
        // The bubble before the resignation, and the resignation, opened again.
        history.keep(try bubble(8), at: start + 300)
        history.keep(try bubble(8, resigned: .white), at: start + 300)
        #expect(history.games().map(\.playedAt) == [start + 200])
    }

    @Test func twoGamesInMessagesPartWhereTheirMovesDo() throws {
        let other = Array(mate.prefix(2)) + [Variant.glinski.move("f5 f6")]
        history.keep(try bubble(3), at: start)
        history.keep(try bubble(0, moves: other), at: start + 1)
        history.keep(try bubble(5), at: start + 2)
        #expect(history.games().map(\.moves) == [Array(mate.prefix(5)), other])
        // The same moves from the other side of the board are another game.
        history.keep(try bubble(5, as: .white), at: start + 3)
        #expect(history.games().count == 3)
    }

    /// A move Messages would not send by itself, deleted from the message field, and then another
    /// made in its place.
    @Test func aMoveNeverSentIsTakenBack() throws {
        for plies in [1, 2, 3] { history.keep(try bubble(plies), at: start) }
        history.takeBack(try bubble(3), at: start + 1)
        #expect(history.games().map(\.moves) == [Array(mate.prefix(2))])
        let other = Array(mate.prefix(2)) + [Variant.glinski.move("f5 f6")]
        history.keep(try bubble(0, moves: other), at: start + 2)
        #expect(history.games().map(\.moves) == [other])

        // A resignation never sent, and the first move of a game.
        history.keep(try bubble(0, resigned: .white, moves: other), at: start + 3)
        history.takeBack(try bubble(0, resigned: .white, moves: other), at: start + 4)
        #expect(history.games().map(\.outcome) == [nil])
        history.keep(try bubble(1, as: .white), at: start + 5)
        history.takeBack(try bubble(1, as: .white), at: start + 6)
        #expect(history.games().map(\.moves) == [other])
    }

    /// Nothing in a bubble that says who the game is with reaches the file.
    @Test func whomAGameInMessagesIsWithIsNotKept() throws {
        history.keep(try bubble(5), at: start)
        let file = try #require(try FileManager.default.contentsOfDirectory(
            at: history.directory, includingPropertiesForKeys: nil).first)
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.hasPrefix("g=glinski&k=messages&s=b&t=1798540000000&u=1798540000000&m="))
        #expect(!text.contains("blackPlayerID") && !text.contains("&n=") && !text.contains("&i="))
    }
}
