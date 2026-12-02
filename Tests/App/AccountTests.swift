import Foundation
import HexChessKit
import XCTest
@testable import HexChess

/// A server that signs anyone in, and remembers what it was asked.
@MainActor
private final class FakeAccountBackend: AccountBackend {
    var user: AccountUser?
    var documents: [String: [String: Any]] = [:]
    /// What `signIn(email:password:)` throws, if anything.
    var signInFailure: AccountError?
    private(set) var guestSignIns = 0
    private(set) var registered: [String] = []

    func signInAsGuest() async throws {
        guestSignIns += 1
        user = AccountUser(id: "guest\(guestSignIns)", isGuest: true, isEmailVerified: true)
    }

    func signInWithGoogle() async throws -> AccountUser {
        signedIn(AccountUser(id: "google", isGuest: false, email: "ana@example.com", isEmailVerified: true,
                             name: "Ana", photoURL: URL(string: "https://example.com/ana.png")))
    }

    func signInWithApple(idToken: String, nonce: String, givenName: String?) async throws -> AccountUser {
        signedIn(AccountUser(id: "apple", isGuest: false, isEmailVerified: true, name: givenName))
    }

    func signIn(email: String, password: String) async throws -> AccountUser {
        if let signInFailure { throw signInFailure }
        return signedIn(AccountUser(id: email, isGuest: false, email: email, isEmailVerified: true))
    }

    func register(email: String, password: String) async throws -> AccountUser {
        registered.append(email)
        return signedIn(AccountUser(id: email, isGuest: false, email: email, isEmailVerified: false))
    }

    func sendVerificationEmail() async throws {}
    func reloadUser() async throws -> AccountUser? { user }
    func sendPasswordReset(to email: String) async throws {}
    func signOut() throws { user = nil }
    func deleteUser() async throws {
        if let id = user?.id { documents[id] = nil }
        user = nil
    }

    func document(of id: String) async throws -> [String: Any]? { documents[id] }
    func setDocument(_ fields: [String: Any], of id: String) async throws { documents[id] = fields }
    func updateDocument(_ fields: [String: Any], of id: String) async throws {
        documents[id, default: [:]].merge(fields) { $1 }
    }

    private func signedIn(_ user: AccountUser) -> AccountUser {
        self.user = user
        return user
    }
}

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

    func testAWrongPasswordIsSaidAndAnUnknownAddressIsRegistered() async throws {
        let backend = FakeAccountBackend()
        let account = Account(backend: backend, defaults: defaults)

        backend.signInFailure = .wrongPassword
        account.signIn(email: "sam@example.com", password: "nope")
        try await waitFor("the message") { !account.errorMessage.isEmpty }
        XCTAssertEqual(account.errorMessage, "The password is incorrect. Please try again.")
        XCTAssertFalse(account.isLoggedIn)

        backend.signInFailure = .other("There is no user record corresponding to this identifier.")
        account.signIn(email: "sam@example.com", password: "secret")
        try await waitFor("the new account") { account.isLoggedIn }
        XCTAssertEqual(backend.registered, ["sam@example.com"])
        XCTAssertFalse(account.isEmailVerified, "a new address waits for its email")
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
        backend.user = AccountUser(id: "google", isGuest: false, isEmailVerified: true)
        defaults.set(true, for: .isLoggedIn)
        defaults.set("Ana", for: .displayName)
        defaults.set(1080, for: .eloScore)

        let account = Account(backend: backend, defaults: defaults)

        XCTAssertTrue(account.isLoggedIn)
        XCTAssertEqual(account.displayName, "Ana")
        XCTAssertEqual(account.elo, 1080)
        XCTAssertEqual(backend.guestSignIns, 0)
    }
}
