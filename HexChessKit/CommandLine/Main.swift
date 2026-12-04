import HexChessCore

@main
struct Main {
    static let usage = """
        hexchess perft [--depth 4]
            Counts every way to play the opening.
        hexchess bench [--depth 8]
            Searches fixed positions and reports the speed.
        hexchess match [--games 200] [--against extraHard] [--ms 100] [--depth 60] [--careless 0]
                       [--level easy] [--threads 8] [--seed 1]
            Plays the CPU against 1.x's, from random openings, each played from both sides.
            --level replaces --ms, --depth and --careless.
        hexchess levels [--positions 60]
            How much each level, 1.x's included, gives away in a move.
        hexchess selfplay [--games 100] [--ms 50]
            Prints games as HexPgn v1, one a line, with the result for White.
        hexchess legal [--games 200] [--seed 1] [--plies 1000] [--full no]
            Random games with every position's legal moves, as JSON lines, for the online server's
            port of the rules to match (Backend/cloudflare).
        hexchess puzzles [--count 20] [--out puzzles.json] [--variant glinski] [--depth 5] [--seed 1]
                         [--threads 8] [--games 1000] [--show 3]
            Plays the CPU against itself at mixed levels, in every variant or the one named, keeps
            positions where one move wins and every other is clearly worse, and writes them as
            JSON. --show draws the first few.

        Run from the top of the repository with: swift run -c release hexchess ...
        """

    static func main() async {
        let options = Options(CommandLine.arguments.dropFirst())
        switch options.command {
        case "perft": perft(depth: options.number("depth", 4))
        case "bench": bench(depth: options.number("depth", 8))
        case "match": await match(options)
        case "selfplay": selfPlay(options)
        case "legal": legal(options)
        case "levels": await levels(options)
        case "puzzles": await puzzles(options)
        default: print(usage)
        }
    }

    static func perft(depth: Int) {
        for depth in 1...max(1, depth) {
            let clock = ContinuousClock()
            var count = 0
            let time = clock.measure { count = Position(.glinski).perft(depth) }
            print("perft \(depth): \(count) in \(time)")
        }
    }
}

struct Options {
    let command: String
    private var values: [String: String] = [:]

    init(_ arguments: some Collection<String>) {
        command = arguments.first ?? ""
        var rest = arguments.dropFirst()
        while let name = rest.popFirst(), let value = rest.popFirst() {
            values[String(name.drop { $0 == "-" })] = value
        }
    }

    func number(_ name: String, _ standard: Int) -> Int { values[name].flatMap { Int($0) } ?? standard }
    func text(_ name: String, _ standard: String) -> String { values[name] ?? standard }
}
