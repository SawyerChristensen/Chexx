import Foundation
import XCTest
@testable import HexChess

@MainActor
final class AccountTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: "AccountTests")
        defaults = UserDefaults(suiteName: "AccountTests")
    }

    func testSomeoneWhoHasNotSignedInPlaysAsAGuest() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults)

        try await waitFor("a guest") { account.playerID != nil }
        XCTAssertEqual(backend.guestSignIns, 1)
        XCTAssertTrue(account.isGuest)
        XCTAssertFalse(account.isLoggedIn)
    }

    func testSigningInWithGoogleTakesTheServersProfileOverTheProviders() async throws {
        let backend = FakeAccountBackend()
        backend.documents["google"] = ["email": "ana@example.com", "displayName": "Anka", "country": "PL", "eloScore": 1100]
        let account = Account(backend: backend, defaults: defaults)

        let signedIn = await account.signInWithGoogle()

        XCTAssertTrue(signedIn)
        XCTAssertTrue(account.isLoggedIn)
        XCTAssertEqual(account.displayName, "Anka")
        XCTAssertEqual(account.country, "PL")
        XCTAssertEqual(account.elo, 1100)
        XCTAssertFalse(account.isGuest)
        XCTAssertEqual(account.playerID, "google")
        // Kept on the device under 1.x's keys, for the next launch.
        XCTAssertTrue(defaults.bool(for: .isLoggedIn))
        XCTAssertEqual(defaults.string(for: .displayName), "Anka")
        XCTAssertEqual(defaults.string(for: .profileImageURL), "https://example.com/ana.png")
    }

    func testANewPlayersProfileIsWrittenToTheServer() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults)

        await account.signInWithGoogle()

        let fields = try XCTUnwrap(backend.documents["google"])
        XCTAssertEqual(fields["displayName"] as? String, "Ana")
        XCTAssertEqual(fields["eloScore"] as? Int, Elo.start)
        XCTAssertEqual(fields["profileImageURL"] as? String, "https://example.com/ana.png")
        XCTAssertEqual(account.displayName, "Ana")
    }

    func testARatingChangeIsKeptAndSigningOutForgetsThePlayer() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults)
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }
        await account.signInWithGoogle()

        account.ratingChanged(to: 1032)
        XCTAssertEqual(account.elo, 1032)
        XCTAssertEqual(defaults.integer(for: .eloScore), 1032)

        account.signOut()

        XCTAssertFalse(account.isLoggedIn)
        XCTAssertEqual(account.displayName, "")
        XCTAssertNil(defaults.string(for: .displayName))
        XCTAssertNil(defaults.object(forKey: SettingsKey.eloScore.rawValue))
        XCTAssertEqual(forgotten, 1, "what was earned here goes with the player")
        try await waitFor("a guest again") { account.isGuest && account.playerID != nil }
    }

    func testTheProfileShowsAtOnceFromTheDeviceOnTheNextLaunch() async throws {
        let backend = FakeAccountBackend()
        backend.user = AccountUser(id: "google", isGuest: false)
        defaults.set(true, for: .isLoggedIn)
        defaults.set("Ana", for: .displayName)
        defaults.set(1080, for: .eloScore)

        let account = Account(backend: backend, defaults: defaults)

        XCTAssertTrue(account.isLoggedIn)
        XCTAssertEqual(account.displayName, "Ana")
        XCTAssertEqual(account.elo, 1080)
        XCTAssertEqual(backend.guestSignIns, 0)
    }

    // MARK: - Turn notifications

    /// The server sends "your move" notifications to the token in the player's document, so the
    /// Online Turn Notification switch works by putting this device's token there or taking it out.
    func testThisDevicesTokenIsOnTheServerOnlyWhileTurnNotificationsAreOn() async throws {
        let backend = FakeAccountBackend()
        backend.user = AccountUser(id: "google", isGuest: false)
        let account = Account(backend: backend, defaults: defaults)

        // Off, as it starts: Firebase handing over the token at launch puts nothing on the server.
        await account.setMessagingToken("this-phone")?.value
        XCTAssertNil(backend.documents["google"]?["fcmToken"])

        defaults.set(true, for: .playerTurnNotifEnabled)
        await account.syncTurnNotifications()?.value
        XCTAssertEqual(backend.documents["google"]?["fcmToken"] as? String, "this-phone")

        defaults.set(false, for: .playerTurnNotifEnabled)
        await account.syncTurnNotifications()?.value
        XCTAssertNil(backend.documents["google"]?["fcmToken"], "off must stop the notifications")
    }

    /// One token per player: turning them off here must not silence the iPad that wrote its own.
    func testTurningTurnNotificationsOffLeavesAnotherDevicesToken() async throws {
        let backend = FakeAccountBackend()
        backend.user = AccountUser(id: "google", isGuest: false)
        backend.documents["google"] = ["fcmToken": "the-ipad"]
        let account = Account(backend: backend, defaults: defaults)

        await account.setMessagingToken("this-phone")?.value

        XCTAssertEqual(backend.documents["google"]?["fcmToken"] as? String, "the-ipad")
    }
}
