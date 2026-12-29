import HexChessFormats
import HexChessUI
import XCTest
@testable import HexChess

/// The games won on a player's several devices, added up through their iCloud (`WinsCloud`), with
/// a folder on this Mac for it. Each device here has a server of its own that knows nothing of the
/// others, as a guest's has, unless they are given the same.
@MainActor
final class WinsCloudTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = try TestGames.folder()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    @MainActor
    private struct Device {
        let backend: FakeAccountBackend
        let manager: AchievementManager
        let messages: MessagesWins
        let cloud: WinsCloud

        init(_ name: String, _ backend: FakeAccountBackend, _ folder: URL?) {
            UserDefaults().removePersistentDomain(forName: "WinsCloudTests.\(name)")
            let defaults = UserDefaults(suiteName: "WinsCloudTests.\(name)")!
            self.backend = backend
            messages = MessagesWins(shared: defaults)
            cloud = WinsCloud(defaults: defaults) { folder }
            manager = AchievementManager(
                account: Account(backend: backend, defaults: defaults, googleIDToken: { "google-token" }),
                gameCenter: GameCenterManager(), defaults: defaults, messagesWins: messages, cloud: cloud)
        }

        var unlocked: [String] { manager.achievements.filter(\.isUnlocked).map(\.id) }

        func win(_ games: Int, openings: [String] = []) async {
            for game in 0..<games { manager.recordWin(openingKey: game < openings.count ? openings[game] : nil) }
            await settle()
        }

        /// The app comes to the front.
        func open() async {
            manager.countWinsElsewhere()
            await settle()
        }

        /// The server has answered every report, and iCloud's folder has what came of it.
        func settle() async {
            for _ in 0..<5 {
                try? await Task.sleep(for: .milliseconds(20))
                await cloud.finish()
            }
        }
    }

    private func guest(_ name: String) -> Device { Device(name, FakeAccountBackend(player: ServerPlayer(id: name)), folder) }

    private func signedIn(_ name: String, as player: String) -> Device {
        Device(name, FakeAccountBackend(player: .signedIn(player, name: player, [.gameCenter])), folder)
    }

    func testAGuestsDevicesAddUp() async {
        let phone = guest("phone"), ipad = guest("ipad")
        await phone.win(13)
        await ipad.win(12)
        await ipad.open()
        XCTAssertEqual(ipad.unlocked, [])
        await ipad.win(1)
        XCTAssertEqual(ipad.unlocked, ["hexathon"], "the twenty-sixth, with the phone's")
        await phone.open()
        XCTAssertEqual(phone.unlocked, ["hexathon"])
        XCTAssertEqual(phone.manager.totalWins, 13, "only this device's go to the server")
        XCTAssertEqual(phone.backend.player?.progress.totalWins, 13)
    }

    /// The server adds the two up already, and iCloud says the same again.
    func testWinsTheServerHasToldOfAreNotCountedTwice() async {
        let server = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.gameCenter]))
        let phone = Device("phone", server, folder), ipad = Device("ipad", server, folder)
        await phone.win(13)
        await ipad.win(12)
        await phone.open()
        await ipad.open()
        XCTAssertEqual(server.player?.progress.totalWins, 25)
        XCTAssertEqual(phone.unlocked + ipad.unlocked, [])
        await phone.win(1)
        XCTAssertEqual(phone.unlocked, ["hexathon"])
    }

    /// Wins from before 2.1 may be the same games on both, as the server has it too.
    func testEarlierWinsStayTheLargerCount() async {
        let phone = guest("phone"), ipad = guest("ipad")
        for name in ["phone", "ipad"] {
            UserDefaults(suiteName: "WinsCloudTests.\(name)")?.set(20, forKey: "achievement_total_wins")
        }
        await phone.win(3)
        await ipad.win(2)
        await ipad.open()
        XCTAssertEqual(ipad.unlocked, [], "20 and 5, not 45")
        await ipad.win(1)
        XCTAssertEqual(ipad.unlocked, ["hexathon"])
    }

    func testOpeningsWonWithAddUpToo() async {
        let phone = guest("phone"), ipad = guest("ipad")
        await phone.win(6, openings: ["a", "b", "c", "d", "e", "f"])
        await ipad.open()
        await ipad.win(3, openings: ["f", "g", "h"])
        XCTAssertEqual(ipad.unlocked, [])
        await ipad.win(2, openings: ["i", "j"])
        XCTAssertEqual(ipad.unlocked, ["hexperimenter"])
    }

    /// Two people who share an iCloud each have their own account, and their own wins.
    func testAnotherPlayersWinsAreNotCounted() async {
        let ana = signedIn("phone", as: "ana"), ben = signedIn("ipad", as: "ben"), someone = guest("mac")
        await ana.win(25)
        await ben.win(25)
        for device in [ana, ben, someone] { await device.open() }
        await ben.win(0)
        await someone.win(1)
        XCTAssertEqual(ana.unlocked + ben.unlocked + someone.unlocked, [])
        await ana.open()
        XCTAssertEqual(ana.unlocked, ["hexathon"], "a guest's are whoever's the iCloud is")
    }

    func testTheNextPlayerOnADeviceLeavesTheLastOnesWins() async {
        let phone = guest("phone"), ipad = guest("ipad")
        await phone.win(25)
        phone.manager.resetLocalAchievements()
        await phone.settle()
        await ipad.open()
        await ipad.win(1)
        XCTAssertEqual(ipad.unlocked, [])
    }

    // MARK: - Messages

    func testTheNumberInMessagesHasTheOtherDevicesWins() async {
        let phone = guest("phone"), ipad = guest("ipad")
        phone.messages.leave(4, resigned: ["x"])
        await phone.open()
        ipad.messages.leave(2, resigned: ["x"])
        await ipad.open()
        await phone.open()
        XCTAssertEqual(4 + phone.messages.elsewhere, 5, "x was opened on both")
        XCTAssertEqual(2 + ipad.messages.elsewhere, 5)
        XCTAssertEqual(phone.manager.totalWins + ipad.manager.totalWins, 5, "and counts once toward the achievements")
    }

    /// iCloud signed out of, or a file still on its way: the number stays as it last was.
    func testNothingIsLostWithoutICloud() async throws {
        let phone = guest("phone"), ipad = guest("ipad")
        phone.messages.leave(4)
        await phone.open()
        await ipad.open()
        XCTAssertEqual(ipad.messages.elsewhere, 4)

        let signedOut = Device("mac", FakeAccountBackend(player: ServerPlayer(id: "mac")), nil)
        signedOut.messages.hear(of: [.init(won: 4)])
        signedOut.messages.leave(1)
        await signedOut.open()
        XCTAssertEqual(signedOut.messages.elsewhere, 4)
        XCTAssertEqual(signedOut.manager.totalWins, 1, "and its own still count")
    }

    func testWhatIsKeptSaysNothingOfWhomTheyPlayed() async throws {
        let link = MessageLink(
            moves: TestGames.whiteMatesInNine, blackPlayerID: "5E1C7B0A-friend", resigned: .black)
        let phone = guest("phone")
        phone.messages.leave(1, resigned: [try XCTUnwrap(link.fingerprint)])
        await phone.open()
        let name = try XCTUnwrap(FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
        XCTAssertFalse(text.contains("friend"))
        XCTAssertTrue(text.hasPrefix(#"{"messages":{"resigned":["231kvojpu9n34"],"won":1},"progress":{"#), text)

        var asOnTheIPad = link
        asOnTheIPad.blackPlayerID = "another id for the same friend"
        XCTAssertEqual(asOnTheIPad.fingerprint, link.fingerprint)
        asOnTheIPad.resigned = .white
        XCTAssertNotEqual(asOnTheIPad.fingerprint, link.fingerprint)
    }
}
