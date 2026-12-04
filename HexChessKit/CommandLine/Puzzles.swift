import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats

/// A puzzle and where it came from.
struct MinedPuzzle: Sendable {
    let puzzle: Puzzle
    let game: Int
    let ply: Int
    let levels: (white: String, black: String)

    /// The same pieces on the same tiles with the same side to move is the same puzzle.
    var key: String {
        let game = puzzle.game
        return "\(game.variant.id.rawValue) \(game.sideToMove) \(PuzzleText.setup(game.position, .white, game.variant))"
            + " / \(PuzzleText.setup(game.position, .black, game.variant))"
    }
}

extension Main {
    /// The app's levels, with Extra Hard held to five moves ahead rather than two seconds, and no
    /// deadline for any: a game takes seconds, and the same seed plays the same game.
    private static let miningLevels = CPULevel.all.map { level in
        CPULevel(
            id: level.id, depth: min(level.depth, 5), thinkingTime: .seconds(600),
            carelessness: level.carelessness)
    }
    /// So that no one game supplies most of the puzzles.
    private static let puzzlesPerGame = 2

    /// Plays the CPU against itself and keeps positions with one clearly winning move.
    ///
    /// Games run side by side but are taken in order, so the same seed gives the same puzzles.
    static func puzzles(_ options: Options) async {
        let count = options.number("count", 20)
        let depth = options.number("depth", 5)
        let seed = options.number("seed", 1)
        let maxGames = options.number("games", 1_000)
        let threads = options.number("threads", ProcessInfo.processInfo.activeProcessorCount)
        let named = options.text("variant", "")
        let variants = named.isEmpty ? Variant.all : Variant.withID(Variant.ID(rawValue: named)).map { [$0] } ?? []
        guard !variants.isEmpty else { return log("No variant is called \(named).") }
        let clock = ContinuousClock()
        let started = clock.now

        var finished: [Int: GameMined] = [:]
        var nextInOrder = 0
        var positions = 0
        var accepted: [MinedPuzzle] = []
        var seen: Set<String> = []

        await withTaskGroup(of: (Int, GameMined).self) { group in
            var nextGame = 0
            func startNext() {
                guard nextGame < maxGames else { return }
                let index = nextGame
                nextGame += 1
                group.addTask {
                    (index, await mine(game: index, of: variants, seed: seed, depth: depth))
                }
            }
            for _ in 0..<max(1, threads) { startNext() }
            for await (index, mined) in group {
                finished[index] = mined
                while let done = finished.removeValue(forKey: nextInOrder) {
                    nextInOrder += 1
                    positions += done.positions
                    for puzzle in done.puzzles where accepted.count < count && seen.insert(puzzle.key).inserted {
                        accepted.append(puzzle)
                    }
                }
                log("\(nextInOrder) games, \(positions) positions, \(accepted.count) puzzles, \(clock.now - started)")
                if accepted.count >= count {
                    group.cancelAll()
                    break
                }
                startNext()
            }
        }

        let time = clock.now - started
        let records = accepted.map { PuzzleText.record($0, seed: seed) }
        let encoder = JSONEncoder()
        // Sorted keys, so that the same seed writes the same file.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let json = try? encoder.encode(records) else { return log("Could not write the puzzles.") }
        let out = options.text("out", "")
        if out.isEmpty {
            print(String(decoding: json, as: UTF8.self))
        } else {
            do { try json.write(to: URL(fileURLWithPath: out)) } catch { return log("\(out): \(error)") }
        }

        let byVariant = Dictionary(grouping: accepted) { $0.puzzle.game.variant.id.rawValue }
            .map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", ")
        log("\(accepted.count) puzzles (\(byVariant)) from \(nextInOrder) games and \(positions) positions"
            + " in \(time)\(out.isEmpty ? "" : ", written to \(out)")")
        for (index, mined) in accepted.prefix(options.number("show", 3)).enumerated() {
            log("\n" + PuzzleText.drawing(of: mined, number: index + 1))
        }
    }

    struct GameMined: Sendable {
        var puzzles: [MinedPuzzle] = []
        var positions = 0
    }

    /// Plays one game and looks for a puzzle in each position of it. Each game's variant, levels
    /// and moves follow from its number and the seed.
    private static func mine(game index: Int, of variants: [Variant], seed: Int, depth: Int) async -> GameMined {
        let variant = variants[index % variants.count]
        var random = SeededGenerator(seed: UInt64(seed) &* 1_000_003 &+ UInt64(index))
        let white = miningLevels.randomElement(using: &random)!
        let black = miningLevels.randomElement(using: &random)!
        let players = [CPUPlayer(level: white, variant: variant), CPUPlayer(level: black, variant: variant)]
        let finder = PuzzleFinder(variant, depth: depth)

        var mined = GameMined()
        var game = Game(variant)
        var solutions: Set<Move> = []
        while game.outcome == nil, game.moves.count < 160, mined.puzzles.count < puzzlesPerGame,
              !Task.isCancelled {
            if game.moves.count >= 6 {
                mined.positions += 1
                // Judged as the puzzle will be set: from its pieces alone, without the moves before.
                let position = game.position
                let start = Game(variant, from: Position(
                    variant, white: PuzzleText.setup(position, .white, variant),
                    black: PuzzleText.setup(position, .black, variant), sideToMove: position.sideToMove))
                if let puzzle = finder.puzzle(at: start, after: game.lastMove),
                   solutions.insert(puzzle.line[0]).inserted {
                    mined.puzzles.append(MinedPuzzle(
                        puzzle: puzzle, game: index, ply: game.moves.count, levels: (white.id, black.id)))
                }
            }
            let player = players[game.sideToMove == .white ? 0 : 1]
            guard let move = await player.move(in: game, seed: random.next()),
                  let next = try? game.playing(move).game else { break }
            game = next
        }
        return Task.isCancelled ? GameMined() : mined
    }

    static func log(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
