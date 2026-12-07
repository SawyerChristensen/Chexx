import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats
import Testing

/// The year of puzzles the app ships (`HexChess/Features/Puzzles/DailyPuzzles.json`), each proved
/// again by trying every move. A puzzle that marks a right answer wrong is the worst a puzzle can
/// do, and nothing else would notice one: the app only checks that the line can be played.
@Suite struct ShippedPuzzlesTests {
    static let puzzles: [DailyPuzzle] = {
        let repository = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = repository.appending(path: "HexChess/Features/Puzzles/DailyPuzzles.json")
        return (try? DailyPuzzles.puzzles(from: Data(contentsOf: file))) ?? []
    }()

    @Test func aYearOfMatesInTwoAndThree() {
        let puzzles = Self.puzzles
        #expect(puzzles.count >= 365)
        #expect(puzzles.allSatisfy { $0.goal == .mate })
        #expect(Set(puzzles.map(\.solverMoves)) == [2, 3])
        // The longer ones are a good part of the year, and never most of it.
        let threes = puzzles.filter { $0.solverMoves == 3 }.count
        #expect(threes * 5 >= puzzles.count && threes * 2 <= puzzles.count, "\(threes) mates in three")
    }

    @Test func noPositionIsSetTwice() {
        let positions = Self.puzzles.map { puzzle in
            puzzle.start.position.pieces.map { "\($0.cell.index):\($0.piece.side)\($0.piece.kind.rawValue)" }
                .joined(separator: " ") + " \(puzzle.solver)"
        }
        #expect(Set(positions).count == positions.count)
    }

    /// As Lichess asks of its puzzles: a side already ahead wins whatever it plays, and its mate
    /// is a formality.
    @Test func theSolverIsNeverAheadInMaterial() {
        for (index, puzzle) in Self.puzzles.enumerated() {
            func material(_ side: Side) -> Int {
                puzzle.start.position.pieces(of: side).reduce(0) { sum, placed in
                    sum + (puzzle.variant.kind(withID: placed.piece.kind)?.value ?? 0)
                }
            }
            #expect(material(puzzle.solver) <= material(puzzle.solver.opponent), "puzzle \(index)")
        }
    }

    /// Every move of the solver's but the last is the only one that mates in time, and no reply
    /// of the defender's lets the mate come sooner. The last move is a mate; the app takes any.
    @Test func everyPuzzleHasOneAnswer() {
        var solvers: [Variant.ID: MateSolver] = [:]
        for (index, puzzle) in Self.puzzles.enumerated() {
            let solver = solvers[puzzle.variant.id] ?? MateSolver(puzzle.variant)
            solvers[puzzle.variant.id] = solver
            var position = puzzle.start.position
            #expect(!solver.canMate(in: position, within: puzzle.solverMoves - 1), "puzzle \(index) has a quicker mate")

            for (ply, move) in puzzle.solution.enumerated() {
                let left = puzzle.solverMoves - (ply + 1) / 2
                if ply.isMultiple(of: 2) {
                    let mating = solver.matingMoves(in: position, within: left)
                    if left > 1 {
                        #expect(mating.map(\.move) == [move], "puzzle \(index), move \(ply + 1): \(mating.count) answers")
                    } else {
                        #expect(mating.contains { $0.move == move }, "puzzle \(index) does not end in mate")
                    }
                } else {
                    let after = position.applying(move)
                    #expect(solver.canMate(in: after, within: left), "puzzle \(index), move \(ply + 1) gets out")
                    #expect(
                        left == 1 || !solver.canMate(in: after, within: left - 1),
                        "puzzle \(index), move \(ply + 1) gives in")
                }
                position = position.applying(move)
            }
        }
    }
}
