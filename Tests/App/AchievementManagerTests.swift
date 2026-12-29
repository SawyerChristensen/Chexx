import HexChessUI
import XCTest
@testable import HexChess

/// Hexathon (26 wins) and Hextraordinary (100) count the games won in the app, those won in the
/// iMessage app, which count toward nothing else, and those won on the player's other devices.
@MainActor
final class AchievementManagerTests: XCTestCase {
    private var defaults: UserDefaults!
    private var shared: UserDefaults!
    private var backend: FakeAccountBackend!
    private var messages: MessagesWins!

    override func setUp() async throws {
        for suite in ["AchievementManagerTests", "AchievementManagerTests.shared", "AchievementManagerTests.ipad"] {
            UserDefaults().removePersistentDomain(forName: suite)
        }
        defaults = UserDefaults(suiteName: "AchievementManagerTests")
        shared = UserDefaults(suiteName: "AchievementManagerTests.shared")
        backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.gameCenter]))
        messages = MessagesWins(shared: shared)
    }

    private func manager() -> AchievementManager {
        AchievementManager(
            account: Account(backend: backend, defaults: defaults, googleIDToken: { "google-token" }),
            gameCenter: GameCenterManager(), defaults: defaults, messagesWins: messages)
    }

    /// Another device of the same player's, on the same server.
    private func ipad() -> AchievementManager {
        let own = UserDefaults(suiteName: "AchievementManagerTests.ipad")!
        return AchievementManager(
            account: Account(backend: backend, defaults: own, googleIDToken: { "google-token" }),
            gameCenter: GameCenterManager(), defaults: own, messagesWins: MessagesWins(shared: own))
    }

    private func win(_ games: Int, on manager: AchievementManager) async throws {
        for _ in 0..<games {
            let heard = backend.reports.count
            manager.recordWin(openingKey: nil)
            try await waitFor("the server to hear of the win") { self.backend.reports.count > heard }
        }
    }

    private func waitFor(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(condition(), what)
    }

    private func unlocked(_ manager: AchievementManager) -> [String] {
        manager.achievements.filter(\.isUnlocked).map(\.id)
    }

    func testAWinInMessagesIsTheTwentySixth() {
        let manager = manager()
        for _ in 1...25 { manager.recordWin(openingKey: nil) }
        XCTAssertEqual(unlocked(manager), [])

        messages.leave(1)
        manager.countMessagesWins()

        XCTAssertEqual(manager.totalWins, 26)
        XCTAssertEqual(unlocked(manager), ["hexathon"])
    }

    /// Everything won in Messages before this version, at once.
    func testEarlierWinsInMessagesCount() {
        let manager = manager()
        messages.leave(100)

        manager.countMessagesWins()

        XCTAssertEqual(manager.totalWins, 100)
        XCTAssertEqual(unlocked(manager), ["hexathon", "hextraordinary"], "and no other achievement")
        XCTAssertEqual(manager.winningOpenings, [])
    }

    func testAWinInMessagesIsCountedOnce() {
        messages.leave(2)
        let first = manager()
        first.countMessagesWins()
        first.countMessagesWins()
        XCTAssertEqual(first.totalWins, 2)

        // The next launch.
        let second = manager()
        second.countMessagesWins()
        XCTAssertEqual(second.totalWins, 2)
        messages.leave(3)
        second.countMessagesWins()
        XCTAssertEqual(second.totalWins, 3)
    }

    func testTheServerHearsOfThem() async throws {
        let manager = manager()
        messages.leave(4)
        manager.countMessagesWins()

        for _ in 0..<200 where backend.reports.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(backend.reports.last?.progress.totalWins, 4)

        // And of nothing when nothing was won.
        let heard = backend.reports.count
        manager.countMessagesWins()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(backend.reports.count, heard)
    }

    /// Someone else signs in on this device: what the last player won in Messages is not theirs.
    func testWinsNotYetCountedAreNotTheNextPlayers() {
        let manager = manager()
        messages.leave(30)

        manager.resetLocalAchievements()
        manager.countMessagesWins()

        XCTAssertEqual(manager.totalWins, 0)
        XCTAssertEqual(unlocked(manager), [])
        messages.leave(31)
        manager.countMessagesWins()
        XCTAssertEqual(manager.totalWins, 1)
    }

    // MARK: - Several devices

    func testWinsOnTwoDevicesAddUp() async throws {
        let phone = manager(), ipad = ipad()
        try await win(13, on: phone)
        try await win(12, on: ipad)
        XCTAssertEqual(unlocked(ipad), [])
        try await win(1, on: ipad)

        // The answer to the iPad's thirteenth win says it is the twenty-sixth.
        try await waitFor("Hexathon on the iPad") { self.unlocked(ipad) == ["hexathon"] }
        XCTAssertEqual(ipad.totalWins, 26)
        // The phone hears of the iPad's as its profile opens.
        phone.loadUserAchievements()
        try await waitFor("Hexathon on the phone") { self.unlocked(phone) == ["hexathon"] }
        XCTAssertEqual(phone.totalWins, 26)
    }

    /// Hearing of the other device's wins, and then winning, does not add those a second time.
    func testWinsHeardOfAreNotCountedAgain() async throws {
        let phone = manager(), ipad = ipad()
        try await win(5, on: phone)
        ipad.loadUserAchievements()
        try await waitFor("the phone's wins on the iPad") { ipad.totalWins == 5 }
        try await win(2, on: ipad)
        try await win(1, on: phone)

        try await waitFor("both devices' wins") { phone.totalWins == 8 }
        XCTAssertEqual(backend.player?.progress.totalWins, 8)
        XCTAssertEqual(backend.player?.progress.tallies?.values.sorted(), [2, 6])
    }

    /// 2.0 kept only the larger of two devices' counts, and nothing says what was in both.
    func testWinsFromBeforeTheyWereAddedUpStayTheLargerCount() async throws {
        defaults.set(15, forKey: "achievement_total_wins")
        UserDefaults(suiteName: "AchievementManagerTests.ipad")?.set(15, forKey: "achievement_total_wins")
        let phone = manager(), ipad = ipad()
        try await win(1, on: phone)
        try await win(1, on: ipad)

        try await waitFor("the larger count and the two wins since") { ipad.totalWins == 17 }
    }

    /// 2.1 on a phone before the server that adds up: it has the wins in its larger count already,
    /// so they must not be added to it on the day it starts to.
    func testNothingIsCountedTwiceWhenTheServerStartsToAddUp() async throws {
        backend.keeping = { kept, report in
            var asIn2_0 = report
            asIn2_0.tally = nil
            return kept.adding(asIn2_0)
        }
        let phone = manager()
        try await win(3, on: phone)
        backend.keeping = { $0.adding($1) }
        try await win(1, on: phone)

        XCTAssertEqual(backend.player?.progress.totalWins, 4)
        XCTAssertEqual(backend.player?.progress.tallies?.values.sorted(), [1])
        XCTAssertEqual(phone.totalWins, 4)
    }

    /// Another player signs in here: a tally of their own, not the last player's.
    func testTheNextPlayerStartsATallyOfTheirOwn() async throws {
        let phone = manager()
        try await win(2, on: phone)
        phone.resetLocalAchievements()
        try await win(1, on: phone)

        XCTAssertEqual(backend.reports.last?.tally?.wins, 1)
        XCTAssertNotEqual(backend.reports.first?.tally?.id, backend.reports.last?.tally?.id)
    }

    /// An achievement unlocked before GameKit has said who is signed in never reaches Game Center,
    /// so the wins wait.
    func testNothingIsCountedBeforeGameCenterHasAnswered() {
        let manager = manager()
        messages.leave(26)

        manager.appBecameActive()

        XCTAssertEqual(manager.totalWins, 0)
        manager.countMessagesWins()
        XCTAssertEqual(unlocked(manager), ["hexathon"], "still there once it has")
    }
}
