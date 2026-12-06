import HexChessCore
import HexChessFormats

extension Main {
    /// Random games of Gliński's chess with every position's legal moves, for the online server's
    /// port of these rules to list the same (`Backend/cloudflare`: `npm run fuzz`, and the fixture
    /// `npm run fixtures` writes). One JSON object a line, a game each: its moves as `hexPgn`
    /// numbers, how it ended, and for each position, from the start to after the last move, how many
    /// legal moves it has and an FNV-1a hash of them. A move is its two `hexPgn` numbers, "from,to";
    /// the moves are sorted by those and joined with spaces. `--full yes` writes that text instead of
    /// its hash, to find which move two lists disagree on.
    static func legal(_ options: Options) {
        let games = options.number("games", 200)
        let plies = options.number("plies", 1000)
        let full = options.text("full", "no") == "yes"
        var random = SeededGenerator(seed: UInt64(options.number("seed", 1)))
        for _ in 0..<games {
            var game = Game(.glinski)
            var positions: [String] = []
            while true {
                let moves = game.position.legalMoves()
                let text = moves.map(numbers).sorted { $0.lexicographicallyPrecedes($1) }
                    .map { "\($0[0]),\($0[1])" }.joined(separator: " ")
                positions.append(full ? text : "\(moves.count):\(fnv1a(text))")
                guard game.outcome == nil, game.moves.count < plies,
                      let move = moves.randomElement(using: &random) else { break }
                game = try! game.playing(move).game
            }
            let played = game.moves.flatMap(numbers).map(String.init).joined(separator: ",")
            let listed = positions.map { "\"\($0)\"" }.joined(separator: ",")
            print("{\"moves\":[\(played)],\"outcome\":\"\(ending(game.outcome))\",\"positions\":[\(listed)]}")
        }
    }

    private static func numbers(_ move: Move) -> [Int] {
        Array(try! OnlineMoves.field(for: [move]).dropFirst())
    }

    private static func ending(_ outcome: Outcome?) -> String {
        switch outcome {
        case nil: "none"
        case .checkmate(let winner): "checkmate \(winner.rawValue)"
        case .stalemate(let side): "stalemate \(side.rawValue)"
        case .repetition: "repetition"
        case .quietMoveLimit: "quietMoveLimit"
        // Never from the rules, which are all this tool plays by.
        case .resignation(let winner): "resignation \(winner.rawValue)"
        case .agreement: "agreement"
        }
    }

    /// 32-bit FNV-1a over the text's UTF-8, as eight hex digits.
    private static func fnv1a(_ text: String) -> String {
        var hash: UInt32 = 0x811C_9DC5
        for byte in text.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x0100_0193
        }
        let digits = String(hash, radix: 16)
        return String(repeating: "0", count: 8 - digits.count) + digits
    }
}
