import Foundation
import XCTest
@testable import HexChess

/// Moving accounts to Game Center (`Account.adoptGameCenter`): every 1.x account keeps its rating,
/// achievements and flag, and two accounts of one player become the older one.
@MainActor
final class GameCenterAccountTests: XCTestCase {
    private var defaults: UserDefaults!
    private let player = GameCenterPlayer(id: "T:player", alias: "Hexie")
    private let longAgo = Date(timeIntervalSince1970: 1_700_000_000)
    private let lately = Date(timeIntervalSince1970: 1_790_000_000)

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: "GameCenterAccountTests")
        defaults = UserDefaults(suiteName: "GameCenterAccountTests")
    }

    /// A 1.x player, signed in on this device with `providers`.
    private func returningPlayer(
        _ id: String, _ providers: Set<AccountProvider>, created: Date? = nil, document: [String: Any]
    ) -> (FakeAccountBackend, Account) {
        let backend = FakeAccountBackend()
        backend.user = AccountUser(id: id, isGuest: false, providers: providers, created: created)
        backend.documents[id] = document
        defaults.set(true, for: .isLoggedIn)
        return (backend, Account(backend: backend, defaults: defaults))
    }

    // MARK: - One account

    func testAGuestBecomesTheGameCenterPlayerUnderTheirAlias() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults)

        let changed = await account.adoptGameCenter(player)

        XCTAssertTrue(changed)
        XCTAssertEqual(account.playerID, "guest1", "the same account, so its games carry on")
        XCTAssertFalse(account.isGuest)
        XCTAssertTrue(account.isLoggedIn)
        XCTAssertTrue(account.isGameCenterAccount)
        XCTAssertEqual(account.displayName, "Hexie")
        let fields = try XCTUnwrap(backend.documents["guest1"])
        XCTAssertEqual(fields["displayName"] as? String, "Hexie")
        XCTAssertEqual(fields["eloScore"] as? Int, Elo.start)
    }

    func testAnAppleAccountKeepsEverythingAndLosesApple() async throws {
        let (backend, account) = returningPlayer("apple", [.apple], document: [
            "displayName": "Ana", "country": "PL", "eloScore": 1300, "achievements": ["hex_machina": true],
        ])

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.playerID, "apple")
        XCTAssertEqual(account.providers, [.gameCenter])
        XCTAssertEqual(account.elo, 1300)
        XCTAssertEqual(account.country, "PL")
        XCTAssertEqual(backend.documents["apple"]?["achievements"] as? [String: Bool], ["hex_machina": true])
        XCTAssertEqual(backend.deleted, [])
    }

    // MARK: - The name

    /// Updating from 1.x: the name they chose there gives way to their Game Center name, on the
    /// server too, where the leaderboard and their opponents read it.
    func testA1xNameGivesWayToTheGameCenterName() async throws {
        let (backend, account) = returningPlayer("apple", [.apple], document: ["displayName": "Ana", "eloScore": 1300])

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.displayName, "Hexie")
        try await waitFor("the name on the server") { backend.documents["apple"]?["displayName"] as? String == "Hexie" }
        XCTAssertEqual(defaults.string(for: .displayName), "Hexie", "shown at once on the next launch")
    }

    func testANewPlayerIsNamedAfterTheirAliasAtOnceOnTheNextLaunch() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults)

        await account.adoptGameCenter(player)

        XCTAssertEqual(Account(backend: backend, defaults: defaults).displayName, "Hexie")
        XCTAssertEqual(account.displayName, "Hexie")
    }

    func testANewAliasRenamesThePlayer() async throws {
        let (backend, account) = returningPlayer("gc", [.google], document: ["displayName": "Cy", "eloScore": 1222])
        await account.adoptGameCenter(player)

        await account.adoptGameCenter(GameCenterPlayer(id: player.id, alias: "Hexagon"))

        XCTAssertEqual(account.displayName, "Hexagon")
        try await waitFor("the new name on the server") { backend.documents["gc"]?["displayName"] as? String == "Hexagon" }
    }

    /// Renamed on another device (Android, say): the next load here puts the Game Center name back.
    func testANameChangedElsewhereGivesWayOnTheNextLoad() async throws {
        let (backend, account) = returningPlayer("gc", [.google], document: ["eloScore": 1222])
        await account.adoptGameCenter(player)
        try await waitFor("the name on the server") { backend.documents["gc"]?["displayName"] as? String == "Hexie" }
        backend.documents["gc"]?["displayName"] = "Somebody"

        await account.loadFromServer()

        XCTAssertEqual(account.displayName, "Hexie")
        try await waitFor("the name back on the server") { backend.documents["gc"]?["displayName"] as? String == "Hexie" }
    }

    /// Before GameKit says who is signed in, nothing renames anyone; and a player who never signs in
    /// to Game Center keeps the name they chose.
    func testAPlayerWithoutGameCenterKeepsTheirOwnName() async throws {
        let (backend, account) = returningPlayer("google", [.google], document: ["displayName": "Cy", "eloScore": 1222])
        await account.loadFromServer()

        account.rename(to: "Cyrus")

        XCTAssertEqual(account.displayName, "Cyrus")
        try await waitFor("the chosen name on the server") { backend.documents["google"]?["displayName"] as? String == "Cyrus" }
        await account.loadFromServer()
        XCTAssertEqual(account.displayName, "Cyrus")
    }

    func testAnEmailAccountLosesItsPassword() async throws {
        let (_, account) = returningPlayer("email", [.password], document: ["displayName": "Bo", "eloScore": 1111])

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.providers, [.gameCenter])
        XCTAssertEqual(account.elo, 1111)
    }

    /// Google stays, for signing in to the same account on Android.
    func testAGoogleAccountKeepsGoogle() async throws {
        let (_, account) = returningPlayer("google", [.google], document: ["displayName": "Cy", "eloScore": 1222])

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.providers, [.google, .gameCenter])
        XCTAssertEqual(account.elo, 1222)
    }

    func testTheSamePlayerAgainAsksTheServerNothing() async throws {
        let (backend, account) = returningPlayer("google", [.google], document: ["eloScore": 1222])
        await account.adoptGameCenter(player)
        backend.user = nil // Would make any question to the server fail.

        let changed = await account.adoptGameCenter(player)

        XCTAssertFalse(changed)
        XCTAssertTrue(account.isGameCenterAccount)
    }

    // MARK: - Two accounts

    func testAGuestMovesIntoTheAccountTheirPlayerHasAlready() async throws {
        let backend = FakeAccountBackend()
        backend.gameCenterHolder = AccountUser(id: "ipad", isGuest: false, providers: [.gameCenter])
        backend.documents["ipad"] = ["displayName": "Dee", "eloScore": 1200]
        let account = Account(backend: backend, defaults: defaults)

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.playerID, "ipad")
        XCTAssertEqual(account.elo, 1200)
        XCTAssertEqual(account.displayName, "Hexie")
        XCTAssertEqual(backend.deleted, ["guest1"], "guests keep nothing")
    }

    /// The 1.x account on this phone is older than the one the player's iPad made with Game Center:
    /// the phone's is kept, rating and all, and the iPad's achievements join it.
    func testTheOlderAccountHereIsKeptAndTheOtherFoldedIn() async throws {
        let (backend, account) = returningPlayer("phone", [.apple], created: longAgo, document: [
            "displayName": "Ana", "country": "", "eloScore": 1300, "achievements": ["hex_machina": true],
            "achievementProgress": ["totalWins": 12, "winningOpenings": ["e4"]],
        ])
        backend.gameCenterHolder = AccountUser(id: "ipad", isGuest: false, providers: [.gameCenter], created: lately)
        backend.documents["ipad"] = [
            "displayName": "Hexie", "country": "NL", "eloScore": 1020, "achievements": ["hexathon": true],
            "achievementProgress": ["totalWins": 3, "winningOpenings": ["f5"]],
        ]

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.playerID, "phone")
        XCTAssertEqual(account.providers, [.gameCenter])
        XCTAssertEqual(account.elo, 1300)
        XCTAssertEqual(account.country, "NL", "a flag the kept account did not have")
        XCTAssertEqual(backend.deleted, ["ipad"])
        let fields = try XCTUnwrap(backend.documents["phone"])
        XCTAssertEqual(fields["achievements"] as? [String: Bool], ["hex_machina": true, "hexathon": true])
        let progress = try XCTUnwrap(fields["achievementProgress"] as? [String: Any])
        XCTAssertEqual(progress["totalWins"] as? Int, 12)
        XCTAssertEqual(progress["winningOpenings"] as? [String], ["e4", "f5"])
    }

    /// The account the player's Game Center has is the older one: this device moves to it, and the
    /// newer one here is deleted once its achievements are added.
    func testTheOlderAccountElsewhereIsKeptAndThisOneFoldedIn() async throws {
        let (backend, account) = returningPlayer("new", [.apple], created: lately, document: [
            "displayName": "Ana", "eloScore": 1000, "achievements": ["hexathon": true],
        ])
        backend.gameCenterHolder = AccountUser(id: "old", isGuest: false, providers: [.gameCenter], created: longAgo)
        backend.documents["old"] = ["displayName": "Ana", "eloScore": 1300, "achievements": ["hex_machina": true]]

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.playerID, "old")
        XCTAssertEqual(account.elo, 1300)
        XCTAssertEqual(backend.deleted, ["new"])
        XCTAssertEqual(
            backend.documents["old"]?["achievements"] as? [String: Bool], ["hex_machina": true, "hexathon": true])
    }

    /// Someone else signed in to Game Center on this device: their own account, not a merge.
    func testAnotherPlayersAccountMakesWayForThisPlayersOwn() async throws {
        let (backend, account) = returningPlayer("sam", [.gameCenter], document: ["displayName": "Sam", "eloScore": 1500])
        backend.gameCenterHolder = AccountUser(id: "kim", isGuest: false, providers: [.gameCenter])
        backend.documents["kim"] = ["displayName": "Kim", "eloScore": 1111]
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }

        await account.adoptGameCenter(player)

        XCTAssertEqual(account.playerID, "kim")
        XCTAssertEqual(account.displayName, "Hexie")
        XCTAssertEqual(account.elo, 1111)
        XCTAssertEqual(forgotten, 1, "Sam's achievements leave this device with Sam")
        XCTAssertEqual(backend.deleted, [], "Sam's account is still Sam's")
    }

    // MARK: - Google, for Android

    func testLinkingGoogle() async throws {
        let (_, account) = returningPlayer("gc", [.gameCenter], document: ["eloScore": 1000])

        await account.linkGoogle()

        XCTAssertTrue(account.hasGoogle)
        XCTAssertEqual(account.errorMessage, "")
    }

    func testAGoogleAccountWithAnAccountOfItsOwnIsNotLinked() async throws {
        let (backend, account) = returningPlayer("gc", [.gameCenter], document: ["eloScore": 1000])
        backend.googleAccountInUse = true

        await account.linkGoogle()

        XCTAssertFalse(account.hasGoogle)
        XCTAssertEqual(account.errorMessage, AccountError.googleAccountInUse.message)
    }
}
