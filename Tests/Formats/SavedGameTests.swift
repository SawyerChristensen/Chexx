import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

@Suite struct SavedGameTests {
    let cpu = SavedGame.Opponent.cpu(side: .black, level: "extraHard")

    func fixture(_ name: String, _ opponent: SavedGame.Opponent) throws -> SavedGame {
        try SavedGame(data: Fixtures.data("saves/\(name).json"), legacyOpponent: opponent)
    }

    // MARK: - 1.x files

    @Test(arguments: [
        ("v1.3.2-singlePlayer", SavedGame.Opponent.cpu(side: .black, level: "extraHard")),
        ("v1.5-singlePlayer-cpuWhite", .cpu(side: .white, level: "extraHard")),
        ("v1.5-passAndPlay", .passAndPlay),
        ("v1.5-noMoves", .passAndPlay),
    ])
    func everyShippedSaveStillOpens(name: String, opponent: SavedGame.Opponent) throws {
        let saved = try fixture(name, opponent == .passAndPlay ? .passAndPlay : cpu)
        #expect(saved.opponent == opponent)
        #expect(saved.variant == "glinski" && saved.rulesRevision == 1)
        #expect(saved.savedAt == ISO8601DateFormatter().date(from: "2026-09-21T14:13:20Z"))
        #expect(try saved.game().moves == saved.moves)
        #expect(saved.moves.isEmpty == (name == "v1.5-noMoves"))
    }

    /// Resuming in 1.x forgot en passant rights, the 50-move count, repetitions and the tallies.
    /// All of them come from the moves, so an old save gets them back.
    @Test func resumingLosesNothing() throws {
        let v1 = Fixtures.v1Games.first { $0.halfmoveClock > 20 && $0.timesInCheck != [0, 0] }!
        let json = #"{"date":"2026-09-21T14:13:20Z","hexPgn":\#(v1.hexPgn)}"#
        let game = try SavedGame(data: Data(json.utf8), legacyOpponent: .passAndPlay).game()
        #expect(game.position.quietPlies == v1.halfmoveClock)
        #expect(Side.allCases.map(game.tally.timesInCheck) == v1.timesInCheck)
        #expect(game.tally.visited.count == v1.visitedTiles)
    }

    @Test func aSaveWithALateEnPassantCaptureStillOpens() throws {
        let moves = ["b1 b2", "f7 f6", "e4 e6", "b7 b5", "c2 c3", "f6 e5"].map(Variant.glinski.move)
        let json = #"{"date":"2026-09-21T14:13:20Z","hexPgn":\#(try HexPgnV1.bytes(for: moves))}"#
        var saved = try SavedGame(data: Data(json.utf8), legacyOpponent: .passAndPlay)
        #expect(try saved.game().moves.count == 6)

        // Continued under 2.0's rules and saved again, it still opens.
        saved.moves.append(Variant.glinski.move("c3 c4"))
        let again = try SavedGame(data: saved.data(), legacyOpponent: .passAndPlay)
        #expect(try again.game().moves.count == 7)
    }

    // MARK: - Version 2

    @Test func roundTrips() throws {
        for v1 in Fixtures.v1Games {
            let saved = SavedGame(
                variant: "glinski", rulesRevision: 1, moves: v1.moves,
                opponent: .cpu(side: .white, level: "hard"),
                savedAt: Date(timeIntervalSince1970: 1_800_000_000))
            #expect(try SavedGame(data: saved.data(), legacyOpponent: .passAndPlay) == saved)
        }
    }

    /// If this fails, files people already have would stop opening. Add a format 3 instead.
    @Test func formatTwoIsFrozen() throws {
        let saved = SavedGame(
            variant: "glinski", rulesRevision: 2,
            moves: ["e4 e6", "g7 g6"].map(Variant.glinski.move)
                + [Variant.glinski.move("g9 g10 queen")],
            opponent: cpu, savedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let text = #"{"cpu":{"level":"extraHard","side":"black"},"format":2,"moves":["e4-e6","g7-g6","g9-g10=queen"],"rules":2,"savedAt":"2027-01-15T08:00:00Z","variant":"glinski"}"#
        #expect(String(decoding: try saved.data(), as: UTF8.self) == text)
        #expect(try SavedGame(data: Data(text.utf8), legacyOpponent: .passAndPlay) == saved)
    }

    @Test func aNewGameIsCheckedWhenItIsOpened() throws {
        let saved = SavedGame(
            variant: "glinski", rulesRevision: 2, moves: [Variant.glinski.move("e4 e7")],
            opponent: .passAndPlay, savedAt: .now)
        #expect(throws: Game.IllegalMove.self) { try saved.game() }
    }

    @Test(arguments: [
        ("", FormatError.notASavedGame),
        ("[]", .notASavedGame),
        (#"{"hexPgn":[0]}"#, .notASavedGame),
        (#"{"format":3}"#, .newerFormat(3)),
        (#"{"format":2,"variant":"chess","rules":1,"moves":[],"savedAt":"2027-01-15T08:00:00Z"}"#, .unknownVariant("chess")),
        (#"{"format":2,"variant":"glinski","rules":2,"moves":["e4-j5"],"savedAt":"2027-01-15T08:00:00Z"}"#, .unreadableMove("e4-j5")),
        (#"{"format":2,"variant":"glinski","rules":2,"moves":["e4"],"savedAt":"2027-01-15T08:00:00Z"}"#, .unreadableMove("e4")),
        (#"{"format":2,"variant":"glinski","rules":2,"moves":["e4-e5=rock"],"savedAt":"2027-01-15T08:00:00Z"}"#, .unreadableMove("e4-e5=rock")),
    ])
    func badFilesSayWhatIsWrong(text: String, error: FormatError) {
        #expect(throws: error) {
            try SavedGame(data: Data(text.utf8), legacyOpponent: .passAndPlay)
        }
    }
}
