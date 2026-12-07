import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats

extension Main {
    /// The app's two strongest levels, with Brutal held to five moves ahead rather than two
    /// seconds, and no deadline for either: a game takes seconds, and the same seed plays the same
    /// game. The weaker levels walk their kings into the open and leave pieces to be taken, and a
    /// position from such a game looks like no game at all.
    private static let miningLevels = [CPULevel.hard, .extraHard].map { level in
        CPULevel(
            id: level.id, depth: min(level.depth, 5), thinkingTime: .seconds(600),
            carelessness: level.carelessness)
    }
    /// Before this many moves nobody has a mate, and a search for one is wasted.
    private static let firstPly = 10
    /// By now a game still going is an ending, with too little on the board for a good puzzle.
    private static let lastPly = 120

    /// Plays the CPU against itself, keeps every position with a forced mate that has one answer
    /// (`PuzzleFinder`), and writes the best of them (`PuzzlePicker`).
    ///
    /// Games run side by side but are taken in order, so the same seed gives the same puzzles.
    static func puzzles(_ options: Options) async {
        let picker = PuzzlePicker(
            count: options.number("count", 365), threes: options.number("threes", 33),
            lead: options.number("lead", 0), seed: options.number("seed", 1))
        var found: [PuzzleRecord] = []
        let from = options.text("from", "")
        if from.isEmpty {
            found = await mine(options)
        }
        // One file, or several with commas between: a long run can be played in parts.
        for path in from.split(separator: ",") {
            guard let data = FileManager.default.contents(atPath: String(path)),
                  let records = try? JSONDecoder().decode([PuzzleRecord].self, from: data)
            else { return log("\(path) is not a file of puzzles.") }
            found += records
        }
        write(found, to: options.text("pool", ""), or: nil)

        let picked = picker.pick(from: found)
        let out = options.text("out", "")
        write(picked, to: out, or: FileHandle.standardOutput)
        let lengths = Dictionary(grouping: picked, by: \.mateIn).sorted { $0.key < $1.key }
            .map { "\($0.value.count) in \($0.key)" }.joined(separator: ", ")
        log("\(picked.count) puzzles (mates: \(lengths)) picked from \(found.count)"
            + "\(out.isEmpty ? "" : ", written to \(out)")")
        if picked.count < picker.count { log("Fewer than the \(picker.count) asked for: play more games.") }
        for (index, record) in picked.prefix(options.number("show", 3)).enumerated() {
            log("\n" + PuzzleText.drawing(of: record, number: index + 1))
        }
    }

    /// Every puzzle in `--games` games from game `--first` on, in the order the games were played.
    private static func mine(_ options: Options) async -> [PuzzleRecord] {
        let seed = options.number("seed", 1)
        let first = options.number("first", 0)
        let games = options.number("games", 1_000)
        let longest = options.number("longest", 3)
        let lead = options.number("lead", 0)
        let threads = options.number("threads", ProcessInfo.processInfo.activeProcessorCount)
        let named = options.text("variant", "glinski")
        guard let variant = Variant.withID(Variant.ID(rawValue: named)) else {
            log("No variant is called \(named).")
            return []
        }
        let clock = ContinuousClock()
        let started = clock.now

        var finished: [Int: GameMined] = [:]
        var nextInOrder = first
        var positions = 0
        var found: [PuzzleRecord] = []

        await withTaskGroup(of: (Int, GameMined).self) { group in
            var nextGame = 0
            func startNext() {
                guard nextGame < games else { return }
                let index = first + nextGame
                nextGame += 1
                group.addTask {
                    (index, await mine(game: index, of: variant, seed: seed, longest: longest, lead: lead))
                }
            }
            for _ in 0..<max(1, threads) { startNext() }
            for await (index, mined) in group {
                finished[index] = mined
                while let done = finished.removeValue(forKey: nextInOrder) {
                    nextInOrder += 1
                    positions += done.positions
                    found += done.puzzles
                    if nextInOrder % 50 == 0 || nextInOrder == first + games {
                        log("\(nextInOrder) games, \(positions) positions, \(found.count) puzzles, \(clock.now - started)")
                    }
                }
                startNext()
            }
        }
        return found
    }

    struct GameMined: Sendable {
        var puzzles: [PuzzleRecord] = []
        var positions = 0
    }

    /// Plays one game and looks for a puzzle after every move that could be played in it. Each
    /// game's levels and moves follow from its number and the seed.
    /// - Parameter lead: the most the solver may be ahead in material: further ahead is never
    ///   picked (`PuzzlePicker`), so is not looked at.
    private static func mine(
        game index: Int, of variant: Variant, seed: Int, longest: Int, lead: Int
    ) async -> GameMined {
        var random = SeededGenerator(seed: UInt64(seed) &* 1_000_003 &+ UInt64(index))
        let white = miningLevels.randomElement(using: &random)!
        let black = miningLevels.randomElement(using: &random)!
        let players = [CPUPlayer(level: white, variant: variant), CPUPlayer(level: black, variant: variant)]
        let finder = PuzzleFinder(variant)
        finder.longest = longest

        var mined = GameMined()
        var game = Game(variant)
        while game.outcome == nil, game.moves.count < lastPly, !Task.isCancelled {
            // Every move that could be played here, not only the one that was: most mates are
            // let in by a slip, and a game holds few slips of its own.
            for slip in game.moves.count >= firstPly ? game.position.legalMoves() : [] {
                mined.positions += 1
                let position = game.position.applying(slip)
                guard finder.lead(in: position) <= lead, finder.mayHoldPuzzle(position) else { continue }
                // Judged as the puzzle will be set: from its pieces alone, without the moves before.
                let start = Game(variant, from: Position(
                    variant, white: PuzzleText.setup(position, .white, variant),
                    black: PuzzleText.setup(position, .black, variant), sideToMove: position.sideToMove))
                if let puzzle = finder.puzzle(at: start) {
                    mined.puzzles.append(PuzzleText.record(puzzle, from: .init(
                        seed: seed, game: index, ply: game.moves.count,
                        slip: MoveText.text(for: slip, in: variant), white: white.id, black: black.id)))
                }
            }
            let player = players[game.sideToMove == .white ? 0 : 1]
            guard let move = await player.move(in: game, seed: random.next()),
                  let next = try? game.playing(move).game else { break }
            game = next
        }
        return Task.isCancelled ? GameMined() : mined
    }

    /// As JSON with sorted keys, so that the same puzzles write the same file. Nowhere if `path`
    /// is empty and there is no `fallback`.
    private static func write(_ records: [PuzzleRecord], to path: String, or fallback: FileHandle?) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let json = try? encoder.encode(records) else { return log("Could not write the puzzles.") }
        if path.isEmpty {
            fallback?.write(json + Data("\n".utf8))
        } else {
            do { try json.write(to: URL(fileURLWithPath: path)) } catch { log("\(path): \(error)") }
        }
    }

    static func log(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
