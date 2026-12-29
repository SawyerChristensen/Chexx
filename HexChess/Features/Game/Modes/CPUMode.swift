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
    /// A move can be taken back against the CPU, as chess.com lets its bots' opponents (Sawyer,
    /// December 2026), and the game earns what it would have earned without. The person can give
    /// the game up too: it ends at once, as a loss, and leaves nothing to resume.
    let actions: [GameAction] = [.undo, .resign]
    let person: Side
    let level: CPULevel

    private let cpu: CPUPlayer
    private let pace: Duration
    private var ponderTask: Task<Void, Never>?
    /// The person has given up the game being played, and the controller has yet to end it.
    private var hasResigned = false
    /// Whoever is waiting to hear that: the controller, for the game as it stands.
    private var resignation: AsyncStream<Void>.Continuation?

    /// - Parameter pace: the least time from the person's move to the CPU's, so that the person's
    ///   piece has landed before the CPU's sets off. A reply from the opening book is otherwise
    ///   instant.
    init(person: Side, level: CPULevel, variant: Variant, pace: Duration = .milliseconds(350)) {
        self.person = person
        self.level = level
        self.pace = pace
        players = person == .white ? Players(white: .person, black: .cpu) : Players(white: .cpu, black: .person)
        cpu = CPUPlayer(level: level, variant: variant)
    }

    var savedOpponent: SavedGame.Opponent { .cpu(side: person.opponent, level: level.id) }
    var recordedOpponent: GameRecord.Opponent? { .cpu(level: level.id) }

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

    /// Also when the game has ended, or is started again: a resignation ends the game it was made
    /// in, and not the rematch after it.
    func stop() {
        stopPondering()
        hasResigned = false
    }

    // MARK: Giving the game up

    let canResign = true

    /// There is nobody to ask: the game is over as soon as the controller hears.
    func resign() {
        hasResigned = true
        resignation?.yield()
    }

    /// The CPU wins once the person gives up. Asked again after every move, the earlier asking
    /// cancelled, so only the newest is kept.
    func ending(after game: Game) async -> Outcome? {
        let (heard, resignation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        self.resignation = resignation
        // Given up between two askings, while nobody was listening.
        if hasResigned { resignation.yield() }
        for await _ in heard { return .resignation(winner: person.opponent) }
        return nil
    }

    private func stopPondering() {
        ponderTask?.cancel()
        ponderTask = nil
    }
}
