import XCTest
@testable import HexChess

/// The Lock Screen's activity of an online game, as the server keeps it up to date: a locked phone
/// puts the app to sleep, so the server sends the activity the opponent's moves
/// (`Backend/cloudflare/src/push/live.ts`). What it sends is checked in `WireTests`.
@MainActor
final class OnlineLiveActivityTests: XCTestCase {
    /// Without the token, the activity said "Waiting on Sam…" after Sam had moved, until the app
    /// was opened again.
    func testTheActivitysPushTokenGoesToTheServer() async throws {
        let server = InMemoryServer()
        server.putPlayer("maker", name: "Ana")
        server.putPlayer("joiner", name: "Sam")
        let maker = OnlineDevice("maker", on: server)
        let joiner = OnlineDevice("joiner", on: server)
        let made = try await maker.lobby.create()
        let joined = try await joiner.lobby.join(made.code)
        let screens = (maker.play(made), joiner.play(joined))

        try await waitFor("the activity to start") { maker.liveActivity.pushToken != nil }
        maker.liveActivity.pushToken?("80ab")
        try await waitFor("the server to hear of it") { server.liveActivities[made.code] != nil }
        XCTAssertEqual(server.liveActivities[made.code], ["maker": "80ab"])

        // A new token takes the old one's place.
        maker.liveActivity.pushToken?("80cd")
        try await waitFor("the new token") { server.liveActivities[made.code]?["maker"] == "80cd" }

        // Once the game is over there is nothing to follow.
        joined.resign()
        try await waitFor("the end") { !made.isBeingPlayed }
        XCTAssertNil(server.liveActivities[made.code])
        _ = screens
    }
}
