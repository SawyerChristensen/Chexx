import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

@Suite struct DailyPuzzlesTests {
    /// As `hexchess puzzles` writes one, including the fields the app does not read.
    func record(
        white: String = "Ka1 Rf3", black: String = "Kl6 Qf9", side: String = "white",
        goal: String = "material", moves: [String] = ["f3-f9"], variant: String = "glinski"
    ) -> String {
        """
        {"variant": "\(variant)", "position": {"white": "\(white)", "black": "\(black)"},
         "sideToMove": "\(side)", "goal": "\(goal)", "mateIn": 2, "solution": ["Rxf9"],
         "solutionMoves": [\(moves.map { "\"\($0)\"" }.joined(separator: ", "))],
         "difficulty": {"choices": 60, "tries": 4, "defences": 2, "keyChecks": true,
                        "keyTakes": 0, "keyPiece": "Q", "keyIsOffered": false, "quietMoves": 0,
                        "sacrifices": 0, "lead": -2, "defenderMaterial": 30},
         "source": {"seed": 1, "game": 0, "ply": 47, "slip": "g10-f11", "white": "extraHard",
                    "black": "extraHard"}}
        """
    }

    /// A mate in two from a CPU game: the queen checks, the bishop steps between, the rook mates.
    func mateInTwo(moves: [String] = ["d5-f9", "c4-f10", "e1-e10"]) -> String {
        record(
            white: "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
            black: "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7", goal: "mate", moves: moves)
    }

    func puzzles(_ records: String...) throws -> [DailyPuzzle] {
        try DailyPuzzles.puzzles(from: Data("[\(records.joined(separator: ","))]".utf8))
    }

    @Test func readsWhatTheMinerWrites() throws {
        let puzzle = try #require(try puzzles(record()).first)
        #expect(puzzle.variant.id == "glinski")
        #expect(puzzle.solver == .white)
        #expect(puzzle.goal == .material)
        #expect(puzzle.solution == [Variant.glinski.move("f3 f9")])
        #expect(puzzle.start.position == Position(.glinski, white: "Ka1 Rf3", black: "Kl6 Qf9"))
    }

    @Test func readsAMate() throws {
        let puzzle = try #require(try puzzles(mateInTwo()).first)
        #expect(puzzle.goal == .mate)
        #expect(puzzle.solverMoves == 2)
        #expect(puzzle.solution.count == 3, "the defender's reply between the solver's two moves")

        let inOne = record(
            white: "Ka1 Rb1 Pc1", black: "Kf11 Pe10 Pg10 Pe9 Pg9", goal: "mate", moves: ["b1-f5"])
        #expect(try puzzles(inOne).first?.solverMoves == 1)
    }

    /// A "mate" that does not end in checkmate is not one.
    @Test func leavesOutAMateThatDoesNotMate() throws {
        #expect(try puzzles(record(goal: "mate")).isEmpty)
        #expect(try puzzles(mateInTwo(moves: ["d5-f9"])).isEmpty, "a check, and the line stops")
        #expect(try puzzles(mateInTwo(moves: ["d5-f9", "c4-f10", "e1-e9"])).isEmpty, "the rook stops short")
    }

    /// Any of these would stop the app if it were set up.
    @Test(arguments: [
        ("Ka1 Rz3", "Kl6 Qf9"), ("Ka1 Xf3", "Kl6 Qf9"), ("Rf3", "Kl6 Qf9"), ("Ka1 Kb1 Rf3", "Kl6 Qf9"),
    ])
    func leavesOutPiecesItCannotSetUp(white: String, black: String) throws {
        #expect(try puzzles(record(white: white, black: black), record()).count == 1)
    }

    @Test func leavesOutSolutionsThatAreNotLegal() throws {
        #expect(try puzzles(record(moves: ["f3-f10"])).isEmpty)
        #expect(try puzzles(record(moves: ["f3-f9", "l6-l5"])).isEmpty, "ends on the defender's move")
        #expect(try puzzles(record(side: "black")).isEmpty, "the wrong side moves")
        #expect(try puzzles(record(variant: "chess")).isEmpty)
    }

    @Test func refusesAFileThatIsNotPuzzles() {
        #expect(throws: FormatError.notAPuzzleFile) { try DailyPuzzles.puzzles(from: Data("{}".utf8)) }
    }

    @Test func setsTheNextPuzzleEachDayAndGoesRound() throws {
        let zone = try #require(TimeZone(identifier: "Europe/Amsterdam"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        func index(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, count: Int = 365) throws -> Int {
            let date = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
            return DailyPuzzles.index(for: date, in: zone, count: count)
        }
        #expect(try index(2026, 1, 1) == 0)
        #expect(try index(2026, 1, 2) == 1)
        #expect(try index(2026, 12, 31) == 364)
        #expect(try index(2027, 1, 1) == 0)
        // Late at night and early in the morning of one day are the same day, across a clock change.
        #expect(try index(2026, 3, 29, hour: 0) == index(2026, 3, 29, hour: 23))
        #expect(try index(2026, 3, 30) == index(2026, 3, 29) + 1)
        #expect(try index(2026, 1, 3, count: 2) == 0)
        #expect(try index(2025, 12, 31, count: 7) == 6)
    }

    /// Days count from 1 January 2026 by the Gregorian calendar, whatever calendar the phone shows.
    @Test func todayIsDay336() throws {
        let date = try #require(ISO8601DateFormatter().date(from: "2026-12-03T12:00:00Z"))
        #expect(DailyPuzzles.index(for: date, in: .gmt, count: 365) == 336)
    }

    /// The day a streak counts in keeps going up past the last puzzle, where the index goes round.
    @Test func daysKeepCountingPastAYear() throws {
        let date = try #require(ISO8601DateFormatter().date(from: "2027-01-02T12:00:00Z"))
        #expect(DailyPuzzles.day(for: date, in: .gmt) == 366)
        #expect(DailyPuzzles.index(for: date, in: .gmt, count: 365) == 1)
        let before = try #require(ISO8601DateFormatter().date(from: "2025-12-31T12:00:00Z"))
        #expect(DailyPuzzles.day(for: before, in: .gmt) == -1)
    }
}
