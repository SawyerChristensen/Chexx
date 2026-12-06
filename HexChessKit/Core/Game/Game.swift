/// A game: a variant and the moves played. Everything else is worked out from those, but an end
/// the players made themselves: a resignation, or a draw they agreed (`ended(_:)`).
///
/// A value. `playing(_:)` gives a new game and what happened; nothing changes in place.
public struct Game: Sendable {
    public let variant: Variant
    public private(set) var records: [MoveRecord] = []
    public private(set) var position: Position
    public private(set) var tally: GameTally
    /// Nil while the game can continue.
    public private(set) var outcome: Outcome?

    /// The hash after each move, oldest first, for the CPU to see repetitions.
    package private(set) var hashes: [UInt64]

    public init(_ variant: Variant) {
        self.init(variant, from: Position(variant))
    }

    /// A game from somewhere other than the start. For tests, puzzles and the tutorial.
    public init(_ variant: Variant, from position: Position) {
        self.variant = variant
        self.position = position
        tally = GameTally(start: position)
        hashes = [position.hash]
        outcome = ending()
    }

    /// Replays a game played under these rules.
    public init(_ variant: Variant, replaying moves: [Move]) throws(IllegalMove) {
        self.init(variant)
        for move in moves { _ = try play(move) }
    }

    public var moves: [Move] { records.map(\.move) }
    public var lastMove: MoveRecord? { records.last }
    public var board: BoardShape { variant.board }
    public var sideToMove: Side { position.sideToMove }

    // MARK: - Playing

    public struct IllegalMove: Error, Hashable {
        public let move: Move
        /// How many moves had been played.
        public let ply: Int
    }

    public func playing(_ move: Move) throws(IllegalMove) -> (game: Game, events: [GameEvent]) {
        var game = self
        let events = try game.play(move)
        return (game, events)
    }

    private mutating func play(_ move: Move) throws(IllegalMove) -> [GameEvent] {
        guard outcome == nil, position.legalMoves(from: move.from).contains(move) else {
            throw IllegalMove(move: move, ply: records.count)
        }
        return apply(move, on: position.board())
    }

    private mutating func apply(_ move: Move, on board: Board) -> [GameEvent] {
        let undo = board.make(move)
        position = Position(board)
        hashes.append(position.hash)

        let checkers = position.checkers
        let mated = !checkers.isEmpty && !position.hasLegalMove
        let record = MoveRecord(undo, checkers: checkers, isMate: mated, variant: variant)
        records.append(record)
        tally.add(record, reaching: position)
        outcome = ending()

        var events: [GameEvent] = [.moved(record)]
        if record.isCheck && !mated { events.append(.check(sideToMove, from: checkers)) }
        if let outcome { events.append(.ended(outcome)) }
        return events
    }

    private func ending() -> Outcome? {
        if !position.hasLegalMove {
            let side = sideToMove.opponent
            return position.isInCheck ? .checkmate(winner: side) : .stalemate(by: side)
        }
        if let limit = variant.draws.repetitionLimit, tally.occurrences(of: position) >= limit {
            return .repetition
        }
        if let limit = variant.draws.quietMoveLimit, position.quietPlies >= limit * 2 {
            return .quietMoveLimit
        }
        return nil
    }
}

// MARK: - Ending away from the board

extension Game {
    /// The game ended by its players: one resigned, or they agreed a draw. Nil if it is over
    /// already, or `outcome` is one only the board gives.
    public func ended(_ outcome: Outcome) -> (game: Game, events: [GameEvent])? {
        guard self.outcome == nil, !outcome.isOnTheBoard else { return nil }
        var game = self
        game.outcome = outcome
        return (game, [.ended(outcome)])
    }
}

// MARK: - Games from older versions

extension Game {
    /// Replays a game played by a version of the app whose rules were different, such as 1.x,
    /// which allowed an en passant capture long after the pawn's double step. Moves are trusted,
    /// and the game may have continued past a draw.
    ///
    /// Throws if a move starts from an empty tile or from the wrong side's piece.
    public init(_ variant: Variant, trusting moves: [Move]) throws(IllegalMove) {
        self.init(variant)
        for move in moves { _ = try playTrusted(move) }
    }

    /// Plays a move received from someone whose version of the app may have different rules, such
    /// as an online opponent on 1.x. Trusted as `init(_:trusting:)` trusts a whole game.
    public func playing(trusting move: Move) throws(IllegalMove) -> (game: Game, events: [GameEvent]) {
        var game = self
        let events = try game.playTrusted(move)
        return (game, events)
    }

    private mutating func playTrusted(_ move: Move) throws(IllegalMove) -> [GameEvent] {
        // A game its players ended stays ended: only a draw the rules gave may be played past.
        guard position[move.from]?.side == sideToMove, outcome?.isOnTheBoard != false else {
            throw IllegalMove(move: move, ply: records.count)
        }
        let board = position.board()
        board.allowLateEnPassant(move)
        return apply(move, on: board)
    }
}

extension Board {
    /// If a pawn captures onto an empty tile, makes the enemy pawn just past that tile capturable.
    fileprivate func allowLateEnPassant(_ move: Move) {
        let from = move.from.raw
        let to = move.to.raw
        let code = cells[Int(from)]
        guard rules.isPawn[Int(code)], cells[Int(to)] == 0, !enPassant.passes(to),
              rules.pawnCaptures[rules.row(code, from)].contains(to) else { return }

        for enemy in rules.steppers[code.codeSide ^ 1] where rules.isPawn[Int(enemy)] {
            let paths = rules.row(enemy, to) * rules.pathsPerPawn
            for path in paths..<paths + rules.pathsPerPawn {
                guard let pawn = rules.pawnPaths[path].first, cells[Int(pawn)] == enemy else { continue }
                setEnPassant(EnPassant(pawn: pawn, passed: to, passedFirst: to))
                return
            }
        }
    }
}
