import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

/// A game in the player's history, as its file's one line of text (`GameRecord`).
@Suite struct GameRecordTests {
    let start = Date(timeIntervalSince1970: 1_798_540_000)
    let end = Date(timeIntervalSince1970: 1_798_540_912)

    func record(
        _ opponent: GameRecord.Opponent, side: Side? = .white, moves: [Move] = SharedGameTests.mate,
        outcome: Outcome? = .checkmate(winner: .white)
    ) -> GameRecord {
        GameRecord(
            variant: "glinski", opponent: opponent, side: side, moves: moves, outcome: outcome,
            startedAt: start, playedAt: end)
    }

    /// If this fails, the games players already have would leave their history. Add an item instead.
    @Test func theTextIsFrozen() throws {
        let text = "g=glinski&k=cpu&l=hard&s=w&t=1798540000000&u=1798540912000&e=mb"
            + "&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw"
        let record = record(.cpu(level: "hard"))
        #expect(try record.text() == text)
        #expect(try GameRecord(text: text) == record)
        #expect(record.id == "cpu-1798540000000")
    }

    @Test(arguments: [
        GameRecord.Opponent.passAndPlay, .cpu(level: "extraHard"), .messages,
        .online(.init(name: "Ada 🇬🇧", id: "a1B2"), code: "ABCDEF", isRandomMatch: false),
        .online(.init(name: "Tom & Jerry = 100%26"), code: "ABCDEF", isRandomMatch: true),
        .nearby(.init(name: "Дмитро 🇺🇦"), isSharePlay: false), .nearby(.init(), isSharePlay: true),
    ])
    func everyKindOfGameComesBack(opponent: GameRecord.Opponent) throws {
        for side in [Side.white, .black, nil] {
            let record = record(opponent, side: side)
            #expect(try GameRecord(text: record.text()) == record)
        }
    }

    @Test(arguments: [
        Outcome.checkmate(winner: .white), .checkmate(winner: .black), .stalemate(by: .white),
        .stalemate(by: .black), .resignation(winner: .white), .resignation(winner: .black), .agreement,
        .repetition, .quietMoveLimit,
    ])
    func everyEndingComesBack(outcome: Outcome) throws {
        #expect(try GameRecord(text: record(.passAndPlay, outcome: outcome).text()).outcome == outcome)
    }

    @Test func theGameIsPlayedAgainAsItEnded() throws {
        #expect(try record(.passAndPlay).game().outcome == .checkmate(winner: .white))

        let few = Array(SharedGameTests.mate.prefix(5))
        #expect(try record(.passAndPlay, moves: few, outcome: nil).game().outcome == nil)
        let resigned = try record(.passAndPlay, moves: few, outcome: .resignation(winner: .black)).game()
        #expect(resigned.outcome == .resignation(winner: .black))
        #expect(resigned.moves == few)
    }

    /// Promotions among them, and captures en passant 2.0 would not allow. Three characters a move
    /// and a short head, where the JSON of a game to resume has eight or more.
    @Test func everyRecordedGameIsSmall() throws {
        for v1 in Fixtures.v1Games {
            let record = record(.cpu(level: "extraHard"), moves: v1.moves, outcome: nil)
            let text = try record.text()
            #expect(text.utf8.count <= 80 + 3 * v1.moves.count)
            #expect(try GameRecord(text: text).game().moves == v1.moves)
        }
    }

    @Test(arguments: [
        ("", FormatError.notASavedGame),
        ("hello", .notASavedGame),
        ("g=glinski&k=cpu&m=", .notASavedGame),
        ("g=glinski&k=telepathy&t=1&u=1&m=", .notASavedGame),
        ("g=glinski&k=cpu&t=1&u=1&e=zz&m=", .notASavedGame),
        ("g=chess&k=cpu&t=1&u=1&m=", .unknownVariant("chess")),
        ("g=glinski&k=cpu&t=1&u=1&m=5W", .unreadableMove("5W")),
        ("g=glinski&k=cpu&t=1&u=1&m=zzz", .unreadableMove("zzz")),
    ])
    func badTextSaysWhatIsWrong(text: String, error: FormatError) {
        #expect(throws: error) { try GameRecord(text: text) }
    }
}
