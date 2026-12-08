import XCTest
@testable import HexChess

/// The 1.x sign-in is given up to production alone: a phone that tried 2.0 on staging still has to
/// claim its account when it moves there.
@MainActor
final class LegacySessionTests: XCTestCase {
    private let staging = URL(string: "https://hexchess-staging.owlorchard.com/v1")!
    private let suite = "LegacySessionTests"
    private var defaults: UserDefaults!
    private var firebase: FakeSignIn!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        firebase = FakeSignIn()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    /// As a launch builds it.
    private func session(on server: URL) -> ServerLegacySession {
        ServerLegacySession(firebase, server: server, defaults: defaults)
    }

    func testStagingIsSentTheSignInOnceAndLeavesItOnThePhone() async {
        let first = await session(on: staging).idToken()
        XCTAssertEqual(first, "token")
        session(on: staging).finish()

        XCTAssertFalse(firebase.isSignedOut)
        let again = await session(on: staging).idToken()
        XCTAssertNil(again)
    }

    func testProductionAfterStagingIsSentItAndSignsOut() async {
        session(on: staging).finish()

        let production = session(on: AppEnvironment.productionServerURL)
        let token = await production.idToken()
        XCTAssertEqual(token, "token")
        production.finish()
        XCTAssertTrue(firebase.isSignedOut)
    }

    /// Staging answering "later" finishes nothing, so the next launch sends it again.
    func testAnUnfinishedClaimIsSentAgain() async {
        _ = await session(on: staging).idToken()

        let again = await session(on: staging).idToken()
        XCTAssertEqual(again, "token")
    }
}

@MainActor
private final class FakeSignIn: LegacySession {
    private(set) var isSignedOut = false
    func idToken() async -> String? { isSignedOut ? nil : "token" }
    func finish() { isSignedOut = true }
}
