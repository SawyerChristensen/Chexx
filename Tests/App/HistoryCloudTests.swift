import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// When the player's past games go to their other devices and come from them (`HistoryCloud`), with
/// a folder on this Mac for their iCloud. What goes and what stands is `GameHistoryCloudTests`'.
@MainActor
final class HistoryCloudTests: XCTestCase {
    private var folder: URL!
    private var history: GameHistory { GameHistory(directory: folder.appending(path: "Here")) }
    private var elsewhere: GameHistory { GameHistory(directory: folder.appending(path: "Elsewhere")) }

    override func setUpWithError() throws {
        folder = try TestGames.folder()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func cloud() -> HistoryCloud {
        let shared = folder.appending(path: "Shared")
        return HistoryCloud(history) { shared }
    }

    func testAGameThatEndsGoesToTheOtherDevices() async throws {
        let cloud = cloud()
        let controller = GameSetup.passAndPlay(resume: false).makeController(
            services: GameServices(
                achievements: SpyAchievementService(), reviews: SpyReviewPrompting(), history: history,
                historyCloud: cloud),
            saves: SavedGames(directory: folder), defaults: try XCTUnwrap(UserDefaults(suiteName: "HistoryCloudTests")))
        for move in TestGames.whiteMatesInNine { controller.play(move) }
        await cloud.finish()

        elsewhere.merge(withCloud: folder.appending(path: "Shared"))
        XCTAssertEqual(elsewhere.games().map(\.moves), [TestGames.whiteMatesInNine])
        XCTAssertEqual(cloud.arrivals, 0, "nothing came the other way")
    }

    func testAGameFromAnotherDeviceIsHeardOfOnce() async throws {
        let game = try Game(.glinski, replaying: TestGames.whiteMatesInNine)
        elsewhere.keep(game, as: nil, against: .passAndPlay, side: nil)
        elsewhere.merge(withCloud: folder.appending(path: "Shared"))

        let cloud = cloud()
        for _ in 1...3 { cloud.sync() }
        await cloud.finish()
        XCTAssertEqual(cloud.arrivals, 1)
        XCTAssertEqual(history.games().map(\.moves), [TestGames.whiteMatesInNine])
    }

    func testWithoutICloudTheGamesStayHere() async throws {
        let game = try Game(.glinski, replaying: TestGames.whiteMatesInNine)
        history.keep(game, as: nil, against: .passAndPlay, side: nil)
        let cloud = HistoryCloud(history) { nil }
        cloud.sync()
        await cloud.finish()
        XCTAssertEqual(cloud.arrivals, 0)
        XCTAssertEqual(history.games().count, 1)
    }

    /// Neither a test nor a UI test may reach the iCloud of whoever runs it.
    func testOfflineThereIsNoCloud() {
        XCTAssertTrue(AppEnvironment.isOffline)
        XCTAssertNil(AppComposition().gameServices.historyCloud)
    }
}
