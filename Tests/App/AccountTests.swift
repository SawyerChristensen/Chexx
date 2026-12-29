import Foundation
import XCTest
@testable import HexChess

/// The app's half of an account: what it sends the server, and what it makes of the answer. The
/// rules for whose account a sign-in lands on are the server's, and its tests cover them.
@MainActor
final class AccountTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: "AccountTests")
        defaults = UserDefaults(suiteName: "AccountTests")
    }

    private func account(on backend: FakeAccountBackend, google: String = "google-token") -> Account {
        Account(backend: backend, defaults: defaults, googleIDToken: { google })
    }

    func testSomeoneWhoHasNotSignedInPlaysAsAGuest() async throws {
        let backend = FakeAccountBackend()
        let account = account(on: backend)

        let playerID = await account.signedIn()

        XCTAssertEqual(playerID, "guest1")
        XCTAssertEqual(backend.proofs, [.device])
        XCTAssertTrue(account.isGuest)
        XCTAssertFalse(account.isLoggedIn)
    }

    func testSigningInWithGoogleTakesTheServersProfile() async throws {
        let backend = FakeAccountBackend()
        backend.answer = { _ in
            SignInResult(player: .signedIn("ana", name: "Anka", elo: 1100, country: "PL", [.google],
                                           photoURL: URL(string: "https://example.com/ana.png")),
                         happened: .switched)
        }
        let account = account(on: backend)

        let signedIn = await account.signInWithGoogle()

        XCTAssertTrue(signedIn)
        XCTAssertEqual(backend.proofs, [.device, .google(idToken: "google-token")])
        XCTAssertTrue(account.isLoggedIn)
        XCTAssertFalse(account.isGuest)
        XCTAssertEqual(account.playerID, "ana")
        XCTAssertEqual(account.displayName, "Anka")
        XCTAssertEqual(account.country, "PL")
        XCTAssertEqual(account.elo, 1100)
        XCTAssertTrue(account.hasGoogle)
        // Kept on the device under 1.x's keys, for the next launch.
        XCTAssertTrue(defaults.bool(for: .isLoggedIn))
        XCTAssertEqual(defaults.string(for: .displayName), "Anka")
        XCTAssertEqual(defaults.integer(for: .eloScore), 1100)
        XCTAssertEqual(defaults.string(for: .profileImageURL), "https://example.com/ana.png")
        XCTAssertEqual(account.picture, .url(try XCTUnwrap(URL(string: "https://example.com/ana.png"))))
    }

    /// 2.0 makes no new accounts with Apple or Google: the server says so, and the profile shows why.
    func testGoogleWithoutAnAccountSaysToUseGameCenter() async throws {
        let backend = FakeAccountBackend()
        backend.answer = { _ in throw AccountError.noAccount }
        let account = account(on: backend)

        let signedIn = await account.signInWithGoogle()

        XCTAssertFalse(signedIn)
        XCTAssertFalse(account.isLoggedIn)
        XCTAssertEqual(account.errorMessage, AccountError.noAccount.message)
    }

    func testARatingChangeIsKeptAndSigningOutForgetsThePlayer() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", elo: 1000, [.google]))
        defaults.set(true, for: .isLoggedIn)
        let account = account(on: backend)
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }
        _ = await account.signedIn()

        account.ratingChanged(to: 1032)
        XCTAssertEqual(account.elo, 1032)
        XCTAssertEqual(defaults.integer(for: .eloScore), 1032)

        account.signOut()
        try await waitFor("a guest again") { account.playerID == "guest1" }

        XCTAssertEqual(backend.signOuts, 1)
        XCTAssertFalse(account.isLoggedIn)
        XCTAssertTrue(account.isGuest)
        XCTAssertEqual(account.displayName, "")
        XCTAssertNil(defaults.string(for: .profileImageURL))
        XCTAssertEqual(forgotten, 1, "what was earned here goes with the player")
    }

    func testDeletingTheAccountForgetsThePlayer() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.apple]))
        defaults.set(true, for: .isLoggedIn)
        let account = account(on: backend)
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }
        _ = await account.signedIn()

        account.deleteAccount()
        try await waitFor("a guest again") { account.playerID == "guest1" }

        XCTAssertEqual(backend.deletions, 1)
        XCTAssertFalse(account.isLoggedIn)
        XCTAssertEqual(forgotten, 1)
    }

    func testTheProfileShowsAtOnceFromTheDeviceOnTheNextLaunch() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Anka", elo: 1090, [.google]))
        defaults.set(true, for: .isLoggedIn)
        defaults.set("Ana", for: .displayName)
        defaults.set(1080, for: .eloScore)

        let account = account(on: backend)

        XCTAssertTrue(account.isLoggedIn)
        XCTAssertEqual(account.displayName, "Ana")
        XCTAssertEqual(account.elo, 1080)

        _ = await account.signedIn()
        XCTAssertEqual(account.displayName, "Anka", "the server's copy wins when it comes")
        XCTAssertEqual(account.elo, 1090)
    }

    /// Offline at launch: the profile kept on the device stands.
    func testWithoutANetworkTheProfileOnTheDeviceStands() async throws {
        let backend = UnreachableAccountBackend()
        defaults.set(true, for: .isLoggedIn)
        defaults.set("Ana", for: .displayName)

        let account = Account(backend: backend, defaults: defaults)
        let playerID = await account.signedIn()

        XCTAssertNil(playerID)
        XCTAssertTrue(account.isLoggedIn)
        XCTAssertEqual(account.displayName, "Ana")
    }

    func testRenamingAndTheFlagReachTheServer() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.apple]))
        let account = account(on: backend)
        _ = await account.signedIn()

        account.rename(to: "Anka")
        account.setCountry("PL")
        try await waitFor("both changes") { backend.updates.count == 2 }

        XCTAssertEqual(backend.player?.name, "Anka")
        XCTAssertEqual(backend.player?.country, "PL")
        XCTAssertEqual(account.displayName, "Anka")
        XCTAssertEqual(defaults.string(for: .country), "PL")
    }

    func testAPlayerWithNoFlagStartsWithTheDevices() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.gameCenter]))
        let account = Account(backend: backend, defaults: defaults, deviceCountry: "NZ")
        _ = await account.signedIn()

        XCTAssertEqual(account.country, "NZ")
        try await waitFor("the flag") { backend.player?.country == "NZ" }
        XCTAssertEqual(defaults.string(for: .country), "NZ")
    }

    func testAChosenFlagIsKeptWhereverTheDeviceIs() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", country: "PL", [.gameCenter]))
        let account = Account(backend: backend, defaults: defaults, deviceCountry: "NZ")
        _ = await account.signedIn()

        XCTAssertEqual(account.country, "PL")
        XCTAssertTrue(backend.updates.isEmpty)
    }

    /// Someone nearby, over Bluetooth or FaceTime, is sent the name with the flag at its end: the
    /// hello has no country of its own.
    func testSomeoneNearbyIsSentTheNameWithItsFlag() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", country: "PL", [.gameCenter]))
        let account = Account(backend: backend, defaults: defaults)
        _ = await account.signedIn()

        XCTAssertEqual(NearbyLobby.name(of: account), "Ana 🇵🇱")
    }

    /// "None" is a choice like any other: the device's country does not come back over it.
    func testChoosingNoFlagStays() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.gameCenter]))
        let account = Account(backend: backend, defaults: defaults, deviceCountry: "NZ")
        _ = await account.signedIn()
        try await waitFor("the device's") { backend.updates.count == 1 }

        account.setCountry(Country.noFlag.code)
        try await waitFor("none") { backend.player?.country == Country.noFlag.code }
        await account.loadFromServer()

        XCTAssertEqual(account.country, Country.noFlag.code)
        XCTAssertEqual(backend.updates.count, 2)
        XCTAssertNil(Country.flagEmoji(forCode: account.country))
    }

    /// A guest's profile has nowhere to change a flag, so a guest is given none.
    func testAGuestIsGivenNoFlag() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults, deviceCountry: "NZ")
        _ = await account.signedIn()

        XCTAssertEqual(account.country, "")
        XCTAssertTrue(backend.updates.isEmpty)
    }

    // MARK: - Turn notifications

    /// Each device has its own row on the server (`PUT /v1/me/devices/<token>`), so the switch in
    /// Settings speaks for this device alone, and another of the player's phones keeps its choice.
    func testTheTurnNotificationSwitchIsSentForThisDevice() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.gameCenter]))
        let account = account(on: backend)

        // Off, as it starts: the token at launch is sent with notifications off.
        account.setDeviceToken("ab12")
        try await waitFor("the device") { backend.devices["ab12"] != nil }
        XCTAssertEqual(backend.devices, ["ab12": false])

        defaults.set(true, for: .playerTurnNotifEnabled)
        await account.syncTurnNotifications()?.value
        XCTAssertEqual(backend.devices, ["ab12": true])

        defaults.set(false, for: .playerTurnNotifEnabled)
        await account.syncTurnNotifications()?.value
        XCTAssertEqual(backend.devices, ["ab12": false], "off must stop the notifications")
    }

    /// The device's row belongs to whoever is signed in on it: a sign-in says so again.
    func testSigningInTellsTheServerOfThisDeviceAgain() async throws {
        let backend = FakeAccountBackend()
        backend.answer = { _ in SignInResult(player: .signedIn("ana", name: "Ana", [.google]), happened: .switched) }
        defaults.set("ab12", for: .deviceToken)
        defaults.set(true, for: .playerTurnNotifEnabled)
        let account = account(on: backend)
        try await waitFor("the launch's") { backend.devices["ab12"] == true }

        await account.signInWithGoogle()
        await account.syncTurnNotifications()?.value

        XCTAssertEqual(backend.devices, ["ab12": true])
    }

    func testWithoutATokenNothingIsSent() async throws {
        let backend = FakeAccountBackend()
        let account = account(on: backend)
        _ = await account.signedIn()

        XCTAssertNil(account.syncTurnNotifications())
        XCTAssertEqual(backend.devices, [:])
    }

    // MARK: - The photo

    /// The Game Center photo goes up once, and again only when it changes.
    func testThePhotoGoesUpOnlyWhenItChanges() async throws {
        let backend = FakeAccountBackend(player: .signedIn("ana", name: "Ana", [.gameCenter]))
        let account = account(on: backend)

        account.setAvatar(Data([1, 2, 3]))
        try await waitFor("the photo") { backend.avatars.count == 1 }
        account.setAvatar(Data([1, 2, 3]))
        account.setAvatar(Data([4, 5, 6]))
        try await waitFor("the new photo") { backend.avatars.count == 2 }

        XCTAssertEqual(backend.avatars, [Data([1, 2, 3]), Data([4, 5, 6])])
    }
}

/// A server that cannot be reached.
@MainActor
final class UnreachableAccountBackend: AccountBackend {
    let player: ServerPlayer? = nil
    private func fail() throws -> Never { throw ServerError.unreachable }
    func signIn(_ proof: SignInProof) async throws -> SignInResult { try fail() }
    func link(_ proof: SignInProof) async throws -> SignInResult { try fail() }
    func refresh() async throws -> ServerPlayer { try fail() }
    func update(name: String?, country: String?) async throws { try fail() }
    func setAvatar(_ jpeg: Data) async throws { try fail() }
    func report(_ achievements: AchievementReport) async throws -> AchievementProgress { try fail() }
    func setDevice(_ token: String, turnNotifications: Bool) async throws { try fail() }
    func signOut() async throws { try fail() }
    func deleteAccount() async throws { try fail() }
}
