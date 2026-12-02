import HexChessCore
import HexChessEngine
import HexChessFormats

/// Someone here against the CPU. The board faces the person, whichever side they play.
///
/// The search runs on `CPUPlayer`, an actor, so it never runs on the main thread: a search there
/// plays the same move and freezes the board for as long as it takes, up to two seconds.
final class CPUMode: GameMode {
    let players: Players
    let saveSlot: SaveSlot? = .singlePlayer
    let person: Side
    let level: CPULevel

    private let cpu: CPUPlayer
    private let pace: Duration
    private var ponderTask: Task<Void, Never>?

    /// - Parameter pace: the least time from the person's move to the CPU's, so that the person's
    ///   piece has landed before the CPU's sets off. A reply from the opening book is otherwise
    ///   instant.
    init(person: Side, level: CPULevel, variant: Variant = .glinski, pace: Duration = .milliseconds(350)) {
        self.person = person
        self.level = level
        self.pace = pace
        players = person == .white ? Players(white: .person, black: .cpu) : Players(white: .cpu, black: .person)
        cpu = CPUPlayer(level: level, variant: variant)
    }

    var savedOpponent: SavedGame.Opponent { .cpu(side: person.opponent, level: level.id) }

    func orientation(in game: Game) -> Side { person }

    func opponentMove(in game: Game) async -> Move? {
        let asked = ContinuousClock.now
        // Waits for the actor to finish the pass it is on, which stops as soon as it is cancelled.
        stopPondering()
        let move = await cpu.move(in: game)
        try? await Task.sleep(until: asked + pace)
        return Task.isCancelled ? nil : move
    }

    /// Thinks about the person's position while they do, so the reply comes sooner. Picking up a
    /// piece starts again from that piece's moves, the likeliest to be played.
    func personIsThinking(in game: Game, holding cell: Cell?) {
        stopPondering()
        let cpu = cpu
        ponderTask = Task { await cpu.ponder(on: game, pickedUp: cell) }
    }

    func stop() {
        stopPondering()
    }

    private func stopPondering() {
        ponderTask?.cancel()
        ponderTask = nil
    }
}
