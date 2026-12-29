import Foundation
import HexChessCore
@testable import HexChessFormats
import Testing

/// The player's devices, each with a folder of its own and one between them, as their iCloud is.
@Suite final class GameHistoryCloudTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let start = Date(timeIntervalSince1970: 1_798_540_000)
    let mate = SharedGameTests.mate

    var phone: GameHistory { GameHistory(directory: folder.appendingPathComponent("phone")) }
    var tablet: GameHistory { GameHistory(directory: folder.appendingPathComponent("tablet")) }
    var cloud: URL { folder.appendingPathComponent("cloud") }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func game(_ plies: Int) throws -> Game { try Game(.glinski, replaying: Array(mate.prefix(plies))) }

    func bubble(_ plies: Int, resigned: Side? = nil) throws -> MessageGame {
        let link = MessageLink(moves: Array(mate.prefix(plies)), blackPlayerID: "black", resigned: resigned)
        return try #require(MessageGame(link, viewerID: "black", viewerSentIt: false))
    }

    /// Both devices, twice over: what the second brings reaches the first.
    func share() {
        for _ in 1...2 {
            phone.merge(withCloud: cloud)
            tablet.merge(withCloud: cloud)
        }
    }

    @Test func eachDeviceGetsTheOthersGames() throws {
        let onPhone = phone.keep(try game(17), as: nil, against: .cpu(level: "hard"), side: .white, at: start)
        let onTablet = tablet.keep(try game(4), as: nil, against: .passAndPlay, side: nil, at: start + 60)
        #expect(!phone.merge(withCloud: cloud), "nothing new for the phone yet")
        #expect(tablet.merge(withCloud: cloud))
        #expect(phone.merge(withCloud: cloud))
        #expect(phone.games() == [onTablet, onPhone])
        #expect(tablet.games() == phone.games())
        #expect(!phone.merge(withCloud: cloud), "and then there is nothing to do")
    }

    @Test func aGamePickedUpElsewhereIsAsItWasLastPlayed() throws {
        let ada = GameRecord.Opponent.online(.init(name: "Ada"), code: "ABCDEF", isRandomMatch: false)
        phone.keep(try game(3), as: nil, against: ada, side: .white, at: start)
        share()
        let earlier = tablet.game(leadingTo: mate, against: ada, as: .white)
        let last = tablet.keep(try game(9), as: earlier, against: ada, side: .white, at: start + 60)
        share()
        #expect(phone.games() == [last])

        // Moves taken back count as played, though there are fewer.
        let back = phone.keep(try game(7), as: last, against: ada, side: .white, at: start + 90)
        share()
        #expect(tablet.games() == [back])
    }

    @Test func aGameTakenBackToItsStartIsGoneEverywhere() throws {
        let cpu = GameRecord.Opponent.cpu(level: "hard")
        let record = phone.keep(try game(1), as: nil, against: cpu, side: .white, at: start)
        share()
        #expect(tablet.games().count == 1)
        phone.remove(record, at: start + 5)
        share()
        #expect(phone.games().isEmpty)
        #expect(tablet.games().isEmpty)
        #expect(tablet.game(leadingTo: mate, against: cpu, as: .white) == nil)
    }

    /// Signed out of iCloud and in again, or its data deleted in Settings: the folder is empty.
    @Test func anEmptyCloudTakesNothingAway() throws {
        let game = phone.keep(try game(5), as: nil, against: .passAndPlay, side: nil, at: start)
        share()
        try FileManager.default.removeItem(at: cloud)
        #expect(!phone.merge(withCloud: cloud))
        #expect(phone.games() == [game])
        #expect(try FileManager.default.contentsOfDirectory(atPath: cloud.path).count == 1, "and it is there again")
    }

    @Test func aFileThisVersionCannotReadIsLeftAlone() throws {
        let game = phone.keep(try game(5), as: nil, against: .passAndPlay, side: nil, at: start)
        let file = cloud.appendingPathComponent("\(game.id).txt")
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        try Data("a newer version's".utf8).write(to: file)
        try Data().write(to: cloud.appendingPathComponent(".cpu-1.txt.icloud")) // not down from iCloud yet
        #expect(!phone.merge(withCloud: cloud))
        #expect(try String(contentsOf: file, encoding: .utf8) == "a newer version's")
        #expect(phone.games() == [game])
    }

    // MARK: - Messages

    /// The same conversation on both devices, each of which began a file of the game by itself.
    @Test func aGameInMessagesOnTwoDevicesIsOneGame() throws {
        phone.keep(try bubble(4), at: start)
        tablet.keep(try bubble(5), at: start + 10)
        phone.keep(try bubble(8), at: start + 20)
        share()
        #expect(phone.games().map(\.moves) == [Array(mate.prefix(8))])
        #expect(tablet.games() == phone.games())

        // It goes on, and ends, on the one that had the shorter file.
        tablet.keep(try bubble(8, resigned: .white), at: start + 30)
        share()
        #expect(phone.games().map(\.outcome) == [.resignation(winner: .black)])
        #expect(tablet.games() == phone.games())
    }

    @Test func twoFilesOfTheSameMovesInMessagesAreOneGame() throws {
        phone.keep(try bubble(6), at: start)
        tablet.keep(try bubble(6), at: start + 10)
        share()
        #expect(phone.games().count == 1)
        #expect(tablet.games() == phone.games())
    }

    @Test func whomAGameInMessagesIsWithIsNotInTheCloudEither() throws {
        phone.keep(try bubble(5), at: start)
        share()
        let name = try #require(try FileManager.default.contentsOfDirectory(atPath: cloud.path).first)
        let text = try String(contentsOf: cloud.appendingPathComponent(name), encoding: .utf8)
        #expect(text.hasPrefix("g=glinski&k=messages&s=b&t=1798540000000&u=1798540000000&m="))
        #expect(!text.contains("blackPlayerID") && !text.contains("&n=") && !text.contains("&i="))
    }
}
