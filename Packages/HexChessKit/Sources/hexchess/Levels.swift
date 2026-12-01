import Foundation
import HexChess1x
import HexChessCore
import HexChessEngine

extension Main {
    /// How much each level gives away in a move, judged by a deeper search. A match says who wins;
    /// this says whether the levels are in order and how often each one blunders. It is what showed
    /// that 1.x played worse the deeper it looked.
    static func levels(_ options: Options) async {
        let positions = sensiblePositions(options.number("positions", 60))
        for level in CPULevel.all {
            let cpu = CPUPlayer(level: level, variant: .glinski)
            var losses: [Int] = []
            for game in positions {
                for seed: UInt64 in 0..<(level.carelessness > 0 ? 5 : 1) {
                    if let move = await cpu.move(in: game, seed: seed) { losses.append(loss(move, game)) }
                }
            }
            report("2.0 \(level.id)", losses)
        }
        for level in Oracle.CPU.allCases {
            var losses: [Int] = []
            for game in positions {
                var old = Oracle()
                for move in game.moves { old = await played(move, on: old) }
                guard let move = old.cpuMove(level).map(HexChessCore.Move.init),
                      game.position.legalMoves().contains(move) else { continue }
                losses.append(loss(move, game))
            }
            report("1.x \(level.rawValue)", losses)
        }
    }

    private static func report(_ name: String, _ losses: [Int]) {
        guard !losses.isEmpty else { return }
        let blunders = losses.filter { $0 >= 250 }.count * 100 / losses.count
        print("\(name): gives away \(losses.reduce(0, +) / losses.count) hundredths of a pawn a move,"
            + " 2.5 pawns or more in \(blunders)% of moves")
        fflush(stdout)
    }

    private static func loss(_ move: HexChessCore.Move, _ game: Game) -> Int {
        guard let after = try? game.playing(move).game else { return 0 }
        guard after.outcome == nil else { return 0 }
        return max(0, min(900, score(game, depth: 4) + score(after, depth: 3)))
    }

    private static func score(_ game: Game, depth: Int) -> Int {
        var random = SeededGenerator(seed: 1)
        var limits = Search.Limits()
        limits.depth = depth
        return Search(.glinski).run(game, limits, using: &random)?.score ?? 0
    }

    /// Reached by playing well after a random opening, because real games do not look like random
    /// ones.
    private static func sensiblePositions(_ count: Int) -> [Game] {
        (0..<UInt64(count * 2)).lazy.compactMap { seed -> Game? in
            var random = SeededGenerator(seed: seed)
            var game = Game(.glinski)
            let search = Search(.glinski)
            let plies = Int.random(in: 8...34, using: &random)
            while game.moves.count < plies, game.outcome == nil {
                var limits = Search.Limits()
                limits.depth = 2
                let move = game.moves.count < 4
                    ? game.position.legalMoves().randomElement(using: &random)
                    : search.run(game, limits, using: &random)?.move
                guard let move, let next = try? game.playing(move).game else { return nil }
                game = next
            }
            return game.outcome == nil ? game : nil
        }.prefix(count).map { $0 }
    }
}
