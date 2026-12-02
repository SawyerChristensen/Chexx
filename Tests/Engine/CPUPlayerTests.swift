import Foundation
import HexChessCore
import HexChessEngine
import HexChessTestSupport
import Testing

@Suite struct CPUPlayerTests {
    let glinski = Variant.glinski

    /// The one fault no other test here would notice: the move played is the same either way, and
    /// the board freezes while the CPU thinks.
    @MainActor @Test func searchesOffTheMainThread() async throws {
        let threads = Threads()
        let cpu = CPUPlayer(level: .hard, variant: glinski) { threads.record(pthread_main_np() != 0) }
        let game = try Game(glinski).playing("b1 b2", "c7 c6")

        #expect(pthread_main_np() != 0)
        #expect(await cpu.move(in: game) != nil)
        // Stop here if it failed: pondering on the main thread would never let this test continue.
        try #require(threads.wereMain == [false])

        let pondering = Task { await cpu.ponder(on: game) }
        try await Task.sleep(for: .milliseconds(50))
        pondering.cancel()
        await pondering.value

        #expect(threads.wereMain == [false, false])
    }

    @Test func ponderingStopsWhenCancelledAndTheMoveFollows() async throws {
        let cpu = CPUPlayer(level: .medium, variant: glinski)
        let game = try Game(glinski).playing("b1 b2", "c7 c6")
        let pondering = Task { await cpu.ponder(on: game) }
        try await Task.sleep(for: .milliseconds(200))

        let start = ContinuousClock.now
        pondering.cancel()
        #expect(await cpu.move(in: game) != nil)
        #expect(ContinuousClock.now - start < .seconds(1))
    }

    @Test func aCancelledRequestPlaysNothing() async throws {
        let cpu = CPUPlayer(level: .extraHard, variant: glinski)
        let game = try Game(glinski).playing("b1 b2", "c7 c6")
        let request = Task {
            try? await Task.sleep(for: .seconds(10))
            return await cpu.move(in: game)
        }
        request.cancel()
        #expect(await request.value == nil)
    }

    @Test func ponderingDoesNotConfuseTheSides() async throws {
        // In 1.x, scores remembered while pondering were read back with the wrong sign.
        let game = Game(
            glinski, from: Position(glinski, white: "Ka1 Qf1 Pf4", black: "Kl6 Rf9 Pf6", sideToMove: .white))
        let cpu = CPUPlayer(level: .hard, variant: glinski)
        let pondering = Task { await cpu.ponder(on: game) }
        try await Task.sleep(for: .milliseconds(300))
        pondering.cancel()
        let after = try game.playing("f1 f3")
        let move = try #require(await cpu.move(in: after))
        #expect(after.position.legalMoves().contains(move))
        #expect(move.to != glinski.board.cell(named: "f4"))
    }

    @Test(arguments: CPULevel.all)
    func everyLevelPlaysLegalMoves(level: CPULevel) async throws {
        let quick = CPULevel(
            id: level.id, depth: min(level.depth, 3), thinkingTime: .milliseconds(100),
            carelessness: level.carelessness)
        let cpu = CPUPlayer(level: quick, variant: glinski)
        var game = Game(glinski)
        while game.outcome == nil, game.moves.count < 30 {
            let move = try #require(await cpu.move(in: game))
            game = try game.playing(move).game
        }
    }

    @Test func aFinishedGameHasNoMove() async throws {
        let mated = Fixtures.v1Games.first { $0.status == "checkmate" }!
        let game = try Game(glinski, trusting: mated.moves)
        #expect(await CPUPlayer(level: .easy, variant: glinski).move(in: game) == nil)
    }

    @Test func levelNamesArePermanent() {
        #expect(CPULevel.all.map(\.id) == ["easy", "medium", "hard", "extraHard"])
        #expect(CPULevel.withID("extraHard") == .extraHard)
        #expect(CPULevel.withID("impossible") == nil)
    }

    @Test(arguments: [(0, 40...40), (50, 8...32), (100, 0...30)])
    func carelessLevelsOverlookMoves(carelessness: Int, mated: ClosedRange<Int>) async throws {
        let game = Game(glinski, from: Position(glinski, white: "Kg8 Qb1", black: "Kg10 Pa6"))
        let mates = game.position.legalMoves().filter { move in
            let after = game.position.applying(move)
            return after.isInCheck && !after.hasLegalMove
        }
        #expect(mates.count == 1)
        let cpu = CPUPlayer(
            level: CPULevel(id: "test", depth: 1, thinkingTime: .seconds(5), carelessness: carelessness),
            variant: glinski)
        var random = SeededGenerator(seed: 1)
        var count = 0
        for _ in 0..<40 {
            let move = try #require(await cpu.move(in: game, seed: random.next()))
            #expect(game.position.legalMoves().contains(move))
            if mates.contains(move) { count += 1 }
        }
        #expect(mated.contains(count))
    }

    /// With no time at all it still plays something.
    @Test(arguments: [0, 50]) func noTimeIsStillAMove(carelessness: Int) async throws {
        let cpu = CPUPlayer(
            level: CPULevel(id: "test", depth: 9, thinkingTime: .zero, carelessness: carelessness),
            variant: glinski)
        let game = try Game(glinski).playing("b1 b2", "c7 c6")
        #expect(await cpu.move(in: game) != nil)
    }

    // MARK: - Opening

    @Test func whiteOpensWithACentralPawn() throws {
        var random = SeededGenerator(seed: 1)
        var seen: Set<String> = []
        for _ in 0..<200 {
            let move = try #require(OpeningBook.move(for: Game(glinski), using: &random))
            seen.insert(MoveName.of(move))
        }
        #expect(seen == ["e4 e5", "e4 e6", "f5 f6", "g4 g5", "g4 g6"])
    }

    @Test(arguments: [("b1 b2", "b7 b6"), ("b1 b3", "b7 b5"), ("k1 k3", "k7 k5"), ("h3 h4", "h7 h6")])
    func blackMirrorsAPawnsFirstPush(white: String, black: String) throws {
        var random = SeededGenerator(seed: 1)
        let game = try Game(glinski).playing(white)
        let reply = try #require(OpeningBook.move(for: game, using: &random))
        #expect(MoveName.of(reply) == black)
    }

    @Test func otherwiseThereIsNoBookMove() throws {
        var random = SeededGenerator(seed: 1)
        // Black's own pawn is in the way of nothing here, but f7 is blocked by White's.
        #expect(OpeningBook.move(for: try Game(glinski).playing("f5 f6"), using: &random) == nil)
        #expect(OpeningBook.move(for: try Game(glinski).playing("g1 h2"), using: &random) == nil)
        #expect(OpeningBook.move(for: try Game(glinski).playing("b1 b2", "b7 b6"), using: &random) == nil)
        #expect(OpeningBook.move(for: Game(.large), using: &random) == nil)
    }
}

private enum MoveName {
    static func of(_ move: Move) -> String {
        let board = Variant.glinski.board
        return "\(board.name(of: move.from)) \(board.name(of: move.to))"
    }
}

/// Written where the search runs and read afterwards.
private final class Threads: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Bool] = []

    func record(_ isMain: Bool) { lock.withLock { recorded.append(isMain) } }
    var wereMain: [Bool] { lock.withLock { recorded } }
}
