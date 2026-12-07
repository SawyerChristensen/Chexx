import Foundation
import XCTest
@testable import HexChess

/// Signing in with Game Center (`Account.adoptGameCenter`): the app sends GameKit's proof and takes
/// what the server answers. Whose account that lands on (a guest's, a 1.x account, the older of two)
/// is the server's to decide, and its tests cover it (`Backend/cloudflare/test/worker/accounts.test.ts`).
@MainActor
final class GameCenterAccountTests: XCTestCase {
    private var defaults: UserDefaults!
    private let player = GameCenterPlayer(id: "T:player", alias: "Hexie")

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: "GameCenterAccountTests")
        defaults = UserDefaults(suiteName: "GameCenterAccountTests")
    }

    private func proof(_ alias: String = "Hexie") -> GameCenterProof {
        GameCenterProof(publicKeyURL: "https://static.gc.apple.com/public-key/gc-prod-12.cer", signature: "c2ln",
                        salt: "c2FsdA==", timestamp: 1_790_000_000_000, teamPlayerID: player.id,
                        bundleID: "SawyerChristensen.Chexx", displayName: alias)
    }

    /// Signed in on this device already: a 1.x player, or a guest when `signedIn` is nil.
    private func account(_ signedIn: ServerPlayer? = nil, answer: SignInResult? = nil) -> (FakeAccountBackend, Account) {
        let backend = FakeAccountBackend(player: signedIn)
        if let answer { backend.answer = { _ in answer } }
        defaults.set(signedIn.map { !$0.isGuest } ?? false, for: .isLoggedIn)
        return (backend, Account(backend: backend, defaults: defaults, googleIDToken: { "google-token" }))
    }

    func testTheProofIsSentAndTheAnswerTaken() async throws {
        let hexie = ServerPlayer.signedIn("guest1", name: "Hexie", elo: 1000, [.gameCenter])
        let (backend, account) = account(answer: SignInResult(player: hexie, happened: .linked))

        let changed = await account.adoptGameCenter(player, proof: { self.proof() })

        XCTAssertTrue(changed)
        XCTAssertEqual(backend.proofs, [.device, .gameCenter(proof())])
        XCTAssertEqual(account.playerID, "guest1")
        XCTAssertTrue(account.isLoggedIn)
        XCTAssertFalse(account.isGuest)
        XCTAssertTrue(account.isGameCenterAccount)
        XCTAssertEqual(account.displayName, "Hexie")
        XCTAssertEqual(account.elo, 1000)
        XCTAssertEqual(defaults.string(for: .gameCenterPlayerID), player.id)
        XCTAssertEqual(defaults.string(for: .displayName), "Hexie", "shown at once on the next launch")
    }

    func testTheSamePlayerAgainAsksTheServerNothing() async throws {
        let hexie = ServerPlayer.signedIn("gc", name: "Hexie", [.gameCenter])
        let (backend, account) = account(answer: SignInResult(player: hexie, happened: .linked))
        await account.adoptGameCenter(player, proof: { self.proof() })
        var asked = false

        let changed = await account.adoptGameCenter(player, proof: { asked = true; return self.proof() })

        XCTAssertFalse(changed)
        XCTAssertFalse(asked, "GameKit's signature is not even fetched")
        XCTAssertEqual(backend.proofs.count, 2)
    }

    /// A new alias is a new proof: the server renames the player.
    func testANewAliasSignsInAgain() async throws {
        let (backend, account) = account(answer: SignInResult(player: .signedIn("gc", name: "Hexie", [.gameCenter]), happened: .linked))
        await account.adoptGameCenter(player, proof: { self.proof() })
        backend.answer = { _ in SignInResult(player: .signedIn("gc", name: "Hexagon", [.gameCenter]), happened: .signedIn) }

        let changed = await account.adoptGameCenter(GameCenterPlayer(id: player.id, alias: "Hexagon"),
                                                    proof: { self.proof("Hexagon") })

        XCTAssertFalse(changed, "the same account: Game Center has heard of its achievements")
        XCTAssertEqual(backend.proofs.last, .gameCenter(proof("Hexagon")))
        XCTAssertEqual(account.displayName, "Hexagon")
    }

    /// A 1.x account keeps its rating and flag; the server takes Apple off it, and the app shows
    /// whatever ways in the server says.
    func testA1xAccountTakesTheServersWord() async throws {
        let ana = ServerPlayer.signedIn("apple", name: "Ana", elo: 1300, country: "PL", [.apple])
        let kept = ServerPlayer.signedIn("apple", name: "Hexie", elo: 1300, country: "PL", [.gameCenter])
        let (_, account) = account(ana, answer: SignInResult(player: kept, happened: .linked))
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }

        await account.adoptGameCenter(player, proof: { self.proof() })

        XCTAssertEqual(account.playerID, "apple")
        XCTAssertEqual(account.providers, [.gameCenter])
        XCTAssertEqual(account.elo, 1300)
        XCTAssertEqual(account.country, "PL")
        XCTAssertEqual(account.displayName, "Hexie")
        XCTAssertEqual(forgotten, 0)
    }

    /// Someone else's account was signed in here: what was earned on it leaves the device with it.
    func testMovingOffAnotherPlayersAccountForgetsWhatWasEarnedHere() async throws {
        let sam = ServerPlayer.signedIn("sam", name: "Sam", elo: 1500, [.gameCenter])
        let kim = ServerPlayer.signedIn("kim", name: "Hexie", elo: 1111, [.gameCenter])
        let (_, account) = account(sam, answer: SignInResult(player: kim, happened: .switched))
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }

        let changed = await account.adoptGameCenter(player, proof: { self.proof() })

        XCTAssertTrue(changed)
        XCTAssertEqual(account.playerID, "kim")
        XCTAssertEqual(account.elo, 1111)
        XCTAssertEqual(forgotten, 1, "Sam's achievements leave this device with Sam")
        XCTAssertEqual(defaults.string(for: .gameCenterPlayerID), player.id, "set again after forgetting")
    }

    /// A guest moving into the account their player has: what they earned here stays on the device,
    /// for `AchievementManager` to add to it.
    func testAGuestMovingKeepsWhatItEarnedHere() async throws {
        let ipad = ServerPlayer.signedIn("ipad", name: "Hexie", elo: 1200, [.gameCenter])
        let (_, account) = account(answer: SignInResult(player: ipad, happened: .switched))
        var forgotten = 0
        account.onSignOut = { forgotten += 1 }

        await account.adoptGameCenter(player, proof: { self.proof() })

        XCTAssertEqual(account.playerID, "ipad")
        XCTAssertEqual(account.elo, 1200)
        XCTAssertEqual(forgotten, 0)
    }

    func testWithoutAProofNothingChanges() async throws {
        let (backend, account) = account()

        let changed = await account.adoptGameCenter(player, proof: { throw AccountError.other("GameKit said no") })

        XCTAssertFalse(changed)
        XCTAssertEqual(backend.proofs, [.device])
        XCTAssertTrue(account.isGuest)
        XCTAssertNil(defaults.string(for: .gameCenterPlayerID))
    }

    func testADevPlayerSignsInAsGameCenterWould() async throws {
        let alice = ServerPlayer.signedIn("alice", name: "alice", [.dev])
        let (backend, account) = account(answer: SignInResult(player: alice, happened: .new))

        await account.adoptDevPlayer(named: "alice")

        XCTAssertEqual(backend.proofs.last, .dev(name: "alice"))
        XCTAssertTrue(account.isGameCenterAccount)
        XCTAssertFalse(account.isGuest)
    }

    // MARK: - The photo for games nearby

    func testThePhotoKeptIsTheAccountsGameCenterPlayers() async throws {
        let hexie = ServerPlayer.signedIn("gc", name: "Hexie", [.gameCenter])
        let (_, account) = account(answer: SignInResult(player: hexie, happened: .linked))
        let photo = Data([1, 2, 3])
        account.keepNearbyPhoto(photo, of: player)
        XCTAssertNil(account.nearbyPhoto, "a guest shows no photo")

        await account.adoptGameCenter(player, proof: { self.proof() })

        XCTAssertEqual(account.nearbyPhoto, photo)
        account.keepNearbyPhoto(Data([4]), of: GameCenterPlayer(id: "T:other", alias: "Other"))
        XCTAssertNil(account.nearbyPhoto, "someone else's is never shown")
    }

    /// The player nearby sees the profile's picture: a linked Google account's ahead of Game Center's,
    /// loaded once for each picture, and forgotten with the player.
    func testTheGooglePictureIsSentAheadOfGameCenters() async throws {
        let google = try XCTUnwrap(URL(string: "https://lh3.googleusercontent.com/a/hexie=s96-c"))
        let hexie = ServerPlayer.signedIn("gc", name: "Hexie", [.gameCenter, .google], photoURL: google)
        let backend = FakeAccountBackend()
        backend.answer = { _ in SignInResult(player: hexie, happened: .linked) }
        var asked: [URL] = []
        let account = Account(backend: backend, defaults: defaults, smallPicture: { url in
            asked.append(url)
            return Data([9])
        })
        account.keepNearbyPhoto(Data([1, 2, 3]), of: player)

        await account.adoptGameCenter(player, proof: { self.proof() })
        try await waitFor("the Google picture kept") { account.nearbyPhoto == Data([9]) }
        await account.loadFromServer()

        XCTAssertEqual(asked, [google], "once for each picture")
        XCTAssertEqual(account.picture, .url(google), "the same picture as the player's own seat shows")

        account.signOut()
        try await waitFor("a guest again") { !account.isLoggedIn }
        XCTAssertNil(account.nearbyPhoto)
        XCTAssertNil(defaults.data(for: .nearbyGooglePhoto), "the next player never sends it")
    }

    /// Games nearby are played with no internet: the next launch has the photo without the server.
    func testThePhotoIsThereOffline() {
        defaults.set(true, for: .isLoggedIn)
        defaults.set(player.id, for: .gameCenterPlayerID)
        defaults.set(Data([1, 2, 3]), for: .nearbyPhoto)
        defaults.set(player.id, for: .nearbyPhotoPlayerID)

        let account = Account(backend: UnreachableAccountBackend(), defaults: defaults)

        XCTAssertEqual(account.nearbyPhoto, Data([1, 2, 3]))
    }

    // MARK: - Google, for Android

    func testLinkingGoogle() async throws {
        let (backend, account) = account(.signedIn("gc", name: "Hexie", [.gameCenter]))
        backend.linking = { _ in SignInResult(player: .signedIn("gc", name: "Hexie", [.gameCenter, .google]), happened: .linked) }

        await account.linkGoogle()

        XCTAssertEqual(backend.links, [.google(idToken: "google-token")])
        XCTAssertTrue(account.hasGoogle)
        XCTAssertEqual(account.errorMessage, "")
    }

    /// A Google account with a Hex Chess account of its own: the same person's, and the server
    /// folds the two into the older one.
    func testLinkingAGoogleAccountWithItsOwnAccountTakesTheMerge() async throws {
        let (backend, account) = account(.signedIn("gc", name: "Hexie", elo: 1000, [.gameCenter]))
        backend.linking = { _ in
            SignInResult(player: .signedIn("old", name: "Hexie", elo: 1300, [.gameCenter, .google]), happened: .merged)
        }

        await account.linkGoogle()

        XCTAssertEqual(account.playerID, "old")
        XCTAssertEqual(account.elo, 1300)
    }

    func testAGoogleAccountWithAnotherGameCenterPlayerIsNotLinked() async throws {
        let (backend, account) = account(.signedIn("gc", name: "Hexie", [.gameCenter]))
        backend.linking = { _ in throw AccountError.anotherPlayer }

        await account.linkGoogle()

        XCTAssertFalse(account.hasGoogle)
        XCTAssertEqual(account.errorMessage, AccountError.anotherPlayer.message)
    }
}
