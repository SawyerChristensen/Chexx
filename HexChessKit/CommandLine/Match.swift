import Foundation
import HexChess1x
import HexChessCore
import HexChessEngine

/// Results from the new CPU's point of view.
struct Tally {
    var wins = 0, losses = 0, points = 0.0, games = 0
    var endings: [String: Int] = [:]
    /// 1.x sometimes plays a move that is not legal. Those games do not count.
    var abandoned = 0
}

extension Main {
    static func match(_ options: Options) async {
        guard let old = Oracle.CPU(rawValue: options.text("against", "extraHard")) else {
            print("--against easy, medium, hard or extraHard")
            return
        }
        let games = options.number("games", 200)
        let new = CPULevel.withID(options.text("level", "")) ?? CPULevel(
            id: "match", depth: options.number("depth", 60),
            thinkingTime: .milliseconds(options.number("ms", 100)),
            carelessness: options.number("careless", 0))
        let seed = options.number("seed", 1)
        var tally = Tally()

        await withTaskGroup(of: GameResult?.self) { group in
            var next = 0
            func startNext() {
                guard next < games else { return }
                let index = next
                next += 1
                group.addTask { await play(index, seed, new, against: old) }
            }
            for _ in 0..<options.number("threads", 8) { startNext() }
            for await result in group {
                startNext()
                tally.add(result)
                if (tally.games + tally.abandoned) % 10 == 0 {
                    print(tally.summary)
                    fflush(stdout)
                }
            }
        }
        print("Final: \(tally.summary)")
        print(tally.endings.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", "))
    }

    private static func play(
        _ index: Int, _ seed: Int, _ level: CPULevel, against oldLevel: Oracle.CPU
    ) async -> GameResult? {
        // Two games from each opening, one from each side.
        var random = SeededGenerator(seed: UInt64(seed * 1_000_003 + index / 2))
        let newSide: Side = index.isMultiple(of: 2) ? .white : .black
        var game = Game(.glinski)
        var old = Oracle()

        func advance(_ move: HexChessCore.Move) async -> Bool {
            guard let next = try? game.playing(move).game else { return false }
            game = next
            old = await played(move, on: old)
            return true
        }

        for _ in 0..<4 {
            if let move = game.position.legalMoves().randomElement(using: &random) { _ = await advance(move) }
        }

        let cpu = CPUPlayer(level: level, variant: .glinski)
        while game.outcome == nil, game.moves.count < 400 {
            if game.sideToMove == newSide {
                guard let move = await cpu.move(in: game), await advance(move) else {
                    return GameResult(points: 0, ending: "ILLEGAL MOVE BY THE NEW CPU")
                }
            } else {
                guard let ply = old.cpuMove(oldLevel), await advance(Move(ply)) else { return nil }
            }
        }
        return GameResult(
            points: game.outcome.map { Variant.glinski.score(of: newSide, for: $0) } ?? 0.5,
            ending: "\(game.outcome.map(name) ?? "too long") \(game.outcome?.winner.map { $0 == newSide ? "won" : "lost" } ?? "")")
    }

    private static func name(_ outcome: Outcome) -> String {
        switch outcome {
        case .checkmate: "checkmate"
        case .stalemate: "stalemate"
        case .repetition: "repetition"
        case .quietMoveLimit: "50 moves"
        case .resignation: "resignation"
        case .agreement: "agreement"
        }
    }

    @MainActor static func played(_ move: HexChessCore.Move, on oracle: Oracle) -> Oracle {
        var oracle = oracle
        oracle.play(Oracle.Ply(
            from: move.from.index, to: move.to.index,
            promotion: move.promotion.flatMap { kind in
                Variant.glinski.pieces.first { $0.id == kind }?.name
            }))
        return oracle
    }
}

struct GameResult: Sendable {
    let points: Double
    let ending: String
}

extension Tally {
    mutating func add(_ result: GameResult?) {
        guard let result else {
            abandoned += 1
            return
        }
        games += 1
        points += result.points
        if result.points > 0.5 { wins += 1 }
        if result.points < 0.5 { losses += 1 }
        endings[result.ending, default: 0] += 1
    }

    var summary: String {
        let percent = games == 0 ? 0 : Int((points / Double(games) * 100).rounded())
        return "\(games) games: won \(wins), lost \(losses), drew \(games - wins - losses), scored \(percent)%"
            + (abandoned > 0 ? ", \(abandoned) not counted" : "")
    }
}

extension HexChessCore.Move {
    init(_ ply: Oracle.Ply) {
        let kind = Variant.glinski.pieces.first { $0.name == ply.promotion }?.id
        self.init(from: Cell(index: ply.from), to: Cell(index: ply.to), promotion: kind)
    }
}
