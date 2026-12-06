import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// The variant chosen in the menu reaches a new game, a saved game keeps its own, and every
/// variant plays in Pass & Play and against the CPU.
///
/// Written against `Variant.all`, so a variant added later is tested here without a change.
@MainActor
final class VariantChoiceTests: XCTestCase {
    private var saves: SavedGames!
    private var defaults: UserDefaults!
    private let suite = "VariantChoiceTests"

    override func setUpWithError() throws {
        saves = SavedGames(directory: try TestGames.folder())
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: saves.directory)
        defaults.removePersistentDomain(forName: suite)
    }

    private func begin(_ setup: GameSetup) -> GameController {
        setup.makeController(services: .disconnected, saves: saves, defaults: defaults)
    }

    private func choose(_ variant: Variant) {
        defaults.set(variant.id.rawValue, forKey: SettingsKey.variant.name)
    }

    func testUntilChosenANewGameIsGlinskis() {
        XCTAssertEqual(begin(.passAndPlay(resume: false)).game.variant.id, Variant.glinski.id)
        XCTAssertEqual(begin(.cpu(resume: false)).game.variant.id, Variant.glinski.id)
    }

    func testAVariantThisVersionDoesNotKnowIsGlinskis() {
        defaults.set("not-a-variant", forKey: SettingsKey.variant.name)
        XCTAssertEqual(begin(.passAndPlay(resume: false)).game.variant.id, Variant.glinski.id)
    }

    /// Switching is off (`VariantPicker`): a variant chosen while it was on is not played.
    func testAVariantChosenEarlierIsNotPlayed() {
        choose(.mccooey)
        XCTAssertEqual(begin(.passAndPlay(resume: false)).game.variant.id, Variant.glinski.id)
        XCTAssertEqual(begin(.cpu(resume: false)).game.variant.id, Variant.glinski.id)
    }

    // Off while variants cannot be switched.
    //
    // func testEveryVariantPlaysInPassAndPlayAndKeepsItsVariantWhenResumed() throws {
    //     for variant in Variant.all {
    //         choose(variant)
    //         let controller = begin(.passAndPlay(resume: false))
    //         XCTAssertEqual(controller.game.variant.id, variant.id)
    //         XCTAssertEqual(controller.game.position, Position(variant))
    //
    //         let move = try XCTUnwrap(controller.game.position.legalMoves().first)
    //         controller.play(move)
    //         XCTAssertEqual(controller.game.moves, [move], "\(variant.id)")
    //
    //         // Choosing another variant changes the next new game, not the one in progress.
    //         choose(Variant.all.first { $0.id != variant.id } ?? variant)
    //         let resumed = begin(.passAndPlay(resume: true))
    //         XCTAssertEqual(resumed.game.variant.id, variant.id)
    //         XCTAssertEqual(resumed.game.moves, [move])
    //         XCTAssertEqual(saves.load(.passAndPlay, legacyOpponent: .passAndPlay)?.variant, variant.id)
    //     }
    // }
    //
    // func testTheCPUPlaysEveryVariant() async throws {
    //     defaults.set("black", forKey: SettingsKey.singlePlayerHumanColor.name)
    //     defaults.set("easy", forKey: SettingsKey.cpuLevel.name)
    //     for variant in Variant.all {
    //         choose(variant)
    //         let controller = begin(.cpu(resume: false))
    //         XCTAssertEqual(controller.game.variant.id, variant.id)
    //
    //         controller.start()  // the CPU plays White
    //         for _ in 0..<500 where controller.game.moves.isEmpty {
    //             try await Task.sleep(for: .milliseconds(10))
    //         }
    //         XCTAssertEqual(controller.game.moves.count, 1, "the CPU did not move in \(variant.id)")
    //         controller.stop()
    //
    //         choose(Variant.all.first { $0.id != variant.id } ?? variant)
    //         let resumed = begin(.cpu(resume: true))
    //         XCTAssertEqual(resumed.game.variant.id, variant.id, "a resumed game keeps its variant")
    //         XCTAssertEqual(resumed.game.moves, controller.game.moves)
    //     }
    // }

    /// Where a stalemate scores a half each, nobody won it.
    func testAStalemateScoredAsADrawIsNoWin() {
        let stalemate = Outcome.stalemate(by: .white)
        let againstCPU = Players(white: .person, black: .cpu)
        for variant in Variant.all {
            let isWin = variant.score(of: .white, for: stalemate) > 0.5
            XCTAssertEqual(EarnedAchievements.forWinning(stalemate, in: variant, players: againstCPU).isEmpty, !isWin)
            XCTAssertEqual(stalemate.resultText(in: variant).hasPrefix("Draw"), !isWin, "\(variant.id)")
        }
        XCTAssertEqual(Outcome.stalemate(by: .black).resultText(in: .mccooey), "Draw by Stalemate!")
        XCTAssertEqual(Outcome.stalemate(by: .black).resultText(in: .glinski), "Black wins by Stalemate!")
    }

    /// 1.x knows only Gliński's game, and people on 1.x play online and in iMessage.
    func testOnlineAndIMessageGamesAreGlinskis() {
        XCTAssertEqual(OnlineMatch.variant.id, Variant.glinski.id)
        XCTAssertEqual(MessageGame.variant.id, Variant.glinski.id)
    }
}
