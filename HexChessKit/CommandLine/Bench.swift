import HexChessCore
import HexChessEngine

extension Main {
    /// The same positions and limits every time, so a change in the node count is a change in the
    /// search, and a change in nodes per second is a change in its speed.
    static func bench(depth: Int) {
        let clock = ContinuousClock()
        var nodes = 0
        var time = Duration.zero
        for (index, game) in positions().enumerated() {
            var random = SeededGenerator(seed: 1)
            let search = Search(.glinski)
            var limits = Search.Limits()
            limits.depth = depth
            var result: Search.Result?
            let taken = clock.measure { result = search.run(game, limits, using: &random) }
            nodes += result?.nodes ?? 0
            time += taken
            print("position \(index): \(result.map { "score \($0.score), \($0.nodes) nodes" } ?? "over"), \(taken)")
        }
        let seconds = time / .seconds(1)
        print("\(nodes) nodes in \(time), \(Int(Double(nodes) / seconds / 1000)) thousand a second")
    }

    private static func positions() -> [Game] {
        (0..<8).map { index in
            var random = SeededGenerator(seed: UInt64(index))
            var game = Game(.glinski)
            for _ in 0..<index * 8 {
                guard game.outcome == nil, let move = game.position.legalMoves().randomElement(using: &random),
                      let next = try? game.playing(move).game else { break }
                game = next
            }
            return game
        }
    }
}
