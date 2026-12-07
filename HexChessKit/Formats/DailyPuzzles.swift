import Foundation
import HexChessCore

/// A position and the line that wins from it, as `hexchess puzzles` finds them. The app ships a
/// year of them, each a forced mate in two moves or three, and sets one a day.
public struct DailyPuzzle: Sendable {
    public enum Goal: String, Hashable, Sendable {
        case mate
        /// Win a piece or more. 2.0's first puzzles; none is shipped now.
        case material
    }

    /// Where it starts, with no moves before it.
    public let start: Game
    /// The solver's moves, with the defender's replies between them.
    public let solution: [Move]
    public let goal: Goal

    /// Nil unless the solution can be played from the start, ends on the solver's move, and, for
    /// a mate, ends in checkmate.
    public init?(start: Game, solution: [Move], goal: Goal) {
        guard start.outcome == nil, solution.count % 2 == 1 else { return nil }
        var game = start
        for move in solution {
            guard let next = try? game.playing(move).game else { return nil }
            game = next
        }
        if goal == .mate, game.outcome != .checkmate(winner: start.sideToMove) { return nil }
        self.start = start
        self.solution = solution
        self.goal = goal
    }

    public var variant: Variant { start.variant }
    /// The side the player takes.
    public var solver: Side { start.sideToMove }
    /// How many moves the player makes: two for a mate in two.
    public var solverMoves: Int { (solution.count + 1) / 2 }
}

/// The file the miner writes: a list of puzzles, each a variant, its pieces as a `Setup` writes
/// them, the side to move, and the solution as `MoveText`.
public enum DailyPuzzles {
    /// Puzzles that cannot be set up (an unknown variant, a piece off the board, a solution that is
    /// not legal) are left out.
    public static func puzzles(from data: Data) throws(FormatError) -> [DailyPuzzle] {
        guard let records = try? JSONDecoder().decode([Record].self, from: data) else {
            throw .notAPuzzleFile
        }
        return records.compactMap(\.puzzle)
    }

    /// Which puzzle to set on a day: the next one each day, going round again after the last. The
    /// same for everyone whose clock shows the same date, wherever and whatever their calendar.
    public static func index(for date: Date, in timeZone: TimeZone = .current, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let days = day(for: date, in: timeZone)
        return (days % count + count) % count
    }

    /// The date `date` shows on a clock in `timeZone`, counted in days from 1 January 2026: one
    /// more each midnight there, the day a new puzzle is set.
    public static func day(for date: Date, in timeZone: TimeZone = .current) -> Int {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let today = local.dateComponents([.year, .month, .day], from: date)
        let first = DateComponents(year: 2026, month: 1, day: 1)
        guard let start = utc.date(from: first), let day = utc.date(from: today),
              let days = utc.dateComponents([.day], from: start, to: day).day else { return 0 }
        return days
    }

    private struct Record: Decodable {
        struct Pieces: Decodable {
            let white: String
            let black: String
        }

        let variant: String
        let position: Pieces
        let sideToMove: String
        let goal: String
        let solutionMoves: [String]

        var puzzle: DailyPuzzle? {
            guard let variant = Variant.withID(Variant.ID(rawValue: variant)),
                  let side: Side = sideToMove == "white" ? .white : sideToMove == "black" ? .black : nil,
                  let goal = DailyPuzzle.Goal(rawValue: goal),
                  Self.isSetup(position.white, variant), Self.isSetup(position.black, variant)
            else { return nil }
            let solution = solutionMoves.compactMap { try? MoveText.move(from: $0, in: variant) }
            guard solution.count == solutionMoves.count else { return nil }
            let start = Position(variant, white: position.white, black: position.black, sideToMove: side)
            return DailyPuzzle(start: Game(variant, from: start), solution: solution, goal: goal)
        }

        /// Whether `Position` can read a side's pieces, which it would stop the app over: each word
        /// a piece's letter and a tile, and one king.
        static func isSetup(_ text: String, _ variant: Variant) -> Bool {
            var royals = 0
            for word in text.split(separator: " ") {
                guard let kind = variant.pieces.first(where: { $0.letter == word.first }),
                      variant.board.cell(named: word.dropFirst()) != nil else { return false }
                if kind.isRoyal { royals += 1 }
            }
            return royals == 1
        }
    }
}
