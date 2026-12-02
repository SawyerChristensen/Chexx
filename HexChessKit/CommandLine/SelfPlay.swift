import HexChessCore
import HexChessEngine
import HexChessFormats

extension Main {
    static func selfPlay(_ options: Options) {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<options.number("games", 100) {
            var game = Game(.glinski)
            let search = Search(.glinski)
            while game.outcome == nil, game.moves.count < 400 {
                var limits = Search.Limits()
                limits.deadline = .now + .milliseconds(options.number("ms", 50))
                // Two random moves first, or every game would be much the same.
                let move = game.moves.count < 4
                    ? game.position.legalMoves().randomElement(using: &generator)
                    : search.run(game, limits, using: &generator)?.move
                guard let move, let next = try? game.playing(move).game else { break }
                game = next
            }
            guard let bytes = try? HexPgnV1.bytes(for: game.moves) else { continue }
            let points = game.outcome.map { game.variant.score(of: .white, for: $0) } ?? 0.5
            print("\(bytes.map(String.init).joined(separator: " "));\(points)")
        }
    }
}
