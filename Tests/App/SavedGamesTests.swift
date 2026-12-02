import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// Games in progress on disk: what 1.x left there still opens, and what 2.0 writes opens again.
@MainActor
final class SavedGamesTests: XCTestCase {
    private var saves: SavedGames!
    private let cpu = SavedGame.Opponent.cpu(side: .black, level: "medium")

    override func setUpWithError() throws {
        saves = SavedGames(directory: try TestGames.folder())
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: saves.directory)
    }

    /// What 1.5 wrote for a game against the CPU playing White: f5-f6, then e7-e6.
    private var v1SinglePlayer: String { v1File("f5 f6, e7 e6", cpuColor: "white") }

    private func v1File(_ moves: String, cpuColor: String? = nil) -> String {
        let bytes = try! HexPgnV1.bytes(for: Variant.glinski.moves(moves))
        let cpu = cpuColor.map { #","cpuColor":"\#($0)""# } ?? ""
        return #"{"date":"2026-09-21T14:13:20Z","hexPgn":\#(bytes)\#(cpu)}"#
    }

    private func write(_ json: String, to slot: SaveSlot) throws {
        try Data(json.utf8).write(to: saves.directory.appendingPathComponent(slot.filename))
    }

    private func saveReaction(_ slot: SaveSlot = .passAndPlay, rulesRevision: Int = 2) -> SaveReaction {
        SaveReaction(slot: slot, opponent: slot == .passAndPlay ? .passAndPlay : cpu,
                     rulesRevision: rulesRevision, saves: saves)
    }

    private func play(_ moves: [Move], from game: Game = Game(.glinski), with reaction: SaveReaction) throws -> Game {
        var game = game
        for move in moves {
            let (next, events) = try game.playing(move)
            game = next
            for event in events { reaction.handle(event, in: next) }
        }
        return game
    }

    // MARK: - Reading

    func testA1xSinglePlayerGameOpensWithTheCPUsSideFromTheFile() throws {
        try write(v1SinglePlayer, to: .singlePlayer)

        let saved = try XCTUnwrap(saves.load(.singlePlayer, legacyOpponent: cpu))

        XCTAssertEqual(saved.opponent, .cpu(side: .white, level: "medium"))
        XCTAssertEqual(saved.rulesRevision, 1)
        XCTAssertEqual(try saved.game().moves, Variant.glinski.moves("f5 f6, e7 e6"))
    }

    func testA1xPassAndPlayGameOpens() throws {
        try write(v1File("f5 f6"), to: .passAndPlay)

        let saved = try XCTUnwrap(saves.load(.passAndPlay, legacyOpponent: .passAndPlay))

        XCTAssertEqual(saved.opponent, .passAndPlay)
        XCTAssertEqual(try saved.game().sideToMove, .black)
    }

    func testAMissingOrUnreadableFileIsNoGame() throws {
        XCTAssertNil(saves.load(.passAndPlay, legacyOpponent: .passAndPlay))
        XCTAssertFalse(saves.exists(.passAndPlay))

        try write("not a game", to: .passAndPlay)
        XCTAssertNil(saves.load(.passAndPlay, legacyOpponent: .passAndPlay))
    }

    // MARK: - Writing, through the reaction

    func testEachMoveIsSavedInTheNewFormat() throws {
        let reaction = saveReaction(.singlePlayer)
        _ = try play(Variant.glinski.moves("f5 f6, e7 e6"), with: reaction)

        let data = try Data(contentsOf: saves.directory.appendingPathComponent("currentSinglePlayer"))
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains(#""format":2"#))
        let saved = try XCTUnwrap(saves.load(.singlePlayer, legacyOpponent: .passAndPlay))
        XCTAssertEqual(saved.moves, Variant.glinski.moves("f5 f6, e7 e6"))
        XCTAssertEqual(saved.opponent, cpu, "the file says who the opponent is, not its name")
        XCTAssertEqual(saved.rulesRevision, 2)
    }

    func testA1xGameContinuedIn2KeepsTheRulesItBeganUnder() throws {
        try write(v1SinglePlayer, to: .singlePlayer)
        let resumed = try XCTUnwrap(saves.load(.singlePlayer, legacyOpponent: cpu))
        let reaction = saveReaction(.singlePlayer, rulesRevision: resumed.rulesRevision)

        _ = try play([Variant.glinski.move("e4 e5")], from: try resumed.game(), with: reaction)

        let again = try XCTUnwrap(saves.load(.singlePlayer, legacyOpponent: cpu))
        XCTAssertEqual(again.rulesRevision, 1)
        XCTAssertEqual(again.opponent, cpu)
        XCTAssertEqual(again.moves.count, 3)
    }

    func testARematchOfAnOldGameIsSavedUnderTodaysRules() throws {
        let reaction = saveReaction(rulesRevision: 1)

        _ = try play([Variant.glinski.move("f5 f6")], with: reaction)

        XCTAssertEqual(saves.load(.passAndPlay, legacyOpponent: .passAndPlay)?.rulesRevision, 2)
    }

    func testAFinishedGameLeavesNothingToResume() throws {
        let reaction = saveReaction()
        let moves = TestGames.whiteMatesInNine

        _ = try play(Array(moves.dropLast()), with: reaction)
        XCTAssertTrue(saves.exists(.passAndPlay))
        _ = try play([moves.last!], from: try Game(.glinski, replaying: moves.dropLast()), with: reaction)

        XCTAssertFalse(saves.exists(.passAndPlay))
    }

    func testOnlyAModeWithASlotIsSaved() {
        func hasSaveReaction(_ mode: any GameMode) -> Bool {
            GameReactions.all(for: mode, rulesRevision: 2, services: .disconnected, saves: saves).contains { $0 is SaveReaction }
        }
        XCTAssertTrue(hasSaveReaction(PassAndPlayMode()))
        XCTAssertFalse(hasSaveReaction(KeptElsewhere()))
    }
}

/// A mode whose games are kept somewhere other than this device, as an online game's are.
@MainActor
private final class KeptElsewhere: GameMode {
    let players = Players(white: .person, black: .person)
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay
    func orientation(in game: Game) -> Side { .white }
}
