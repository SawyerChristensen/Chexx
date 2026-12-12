package com.owlorchard.hexchess

/// A game: a variant and the moves played. Everything else is worked out from those, but an end
/// the players made themselves: a resignation, or a draw they agreed (`ended(_:)`).
///
/// A value. `playing(_:)` gives a new game and what happened; nothing changes in place.
///
/// ANDROID: a class that nothing outside changes, so sharing one is as good as copying it.
/// `playing` and `ended` give a `Game.Played`, the Swift's tuple `(game:, events:)`. A move that
/// cannot be played throws `Game.IllegalMove`. `Game(variant, trusting = moves)` and
/// `playing(trusting = move)` are told from `replaying` and `playing(move)` by their labels, which
/// Kotlin allows only with an argument more: leave it out.
class Game {
  val variant: Variant
  var records: List<MoveRecord> = emptyList()
    private set
  var position: Position
    private set
  var tally: GameTally
    private set

  /// Nil while the game can continue.
  var outcome: Outcome? = null
    private set

  /// The hash after each move, oldest first, for the CPU to see repetitions.
  var hashes: List<ULong>
    private set

  constructor(variant: Variant) : this(variant, from = Position(variant))

  /// A game from somewhere other than the start. For tests, puzzles and the tutorial.
  constructor(variant: Variant, from: Position) {
    this.variant = variant
    position = from
    tally = GameTally(start = from)
    hashes = listOf(from.hash)
    outcome = ending()
  }

  /// Replays a game played under these rules.
  constructor(variant: Variant, replaying: List<Move>) : this(variant) {
    for (move in replaying) play(move)
  }

  private constructor(other: Game) {
    variant = other.variant
    records = other.records
    position = other.position
    tally = other.tally.copy()
    outcome = other.outcome
    hashes = other.hashes
  }

  companion object

  val moves: List<Move> get() = records.map { it.move }
  val lastMove: MoveRecord? get() = records.lastOrNull()
  val board: BoardShape get() = variant.board
  val sideToMove: Side get() = position.sideToMove

  // MARK: - Playing

  data class IllegalMove(
    val move: Move,
    /// How many moves had been played.
    val ply: Int,
  ) : Exception("illegal move $move at ply $ply")

  /// ANDROID: what `playing` and `ended` give, a tuple in the Swift.
  data class Played(val game: Game, val events: List<GameEvent>)

  fun playing(move: Move): Played {
    val game = Game(this)
    val events = game.play(move)
    return Played(game, events)
  }

  private fun play(move: Move): List<GameEvent> {
    if (outcome != null || !position.legalMoves(from = move.from).contains(move)) {
      throw IllegalMove(move = move, ply = records.size)
    }
    return apply(move, on = position.board())
  }

  private fun apply(move: Move, on: Board): List<GameEvent> {
    val undo = on.make(move)
    position = Position(on)
    hashes = hashes + position.hash

    val checkers = position.checkers
    val mated = checkers.isNotEmpty() && !position.hasLegalMove
    val record = MoveRecord(undo, checkers = checkers, isMate = mated, variant = variant)
    records = records + record
    tally.add(record, reaching = position)
    outcome = ending()

    val events = mutableListOf<GameEvent>(GameEvent.moved(record))
    if (record.isCheck && !mated) events.add(GameEvent.check(sideToMove, from = checkers))
    outcome?.let { events.add(GameEvent.ended(it)) }
    return events
  }

  private fun ending(): Outcome? {
    if (!position.hasLegalMove) {
      val side = sideToMove.opponent
      return if (position.isInCheck) Outcome.checkmate(winner = side) else Outcome.stalemate(by = side)
    }
    val repetitionLimit = variant.draws.repetitionLimit
    if (repetitionLimit != null && tally.occurrences(of = position) >= repetitionLimit) return Outcome.repetition
    val quietMoveLimit = variant.draws.quietMoveLimit
    if (quietMoveLimit != null && position.quietPlies >= quietMoveLimit * 2) return Outcome.quietMoveLimit
    return null
  }

  // MARK: - Ending away from the board

  /// The game ended by its players: one resigned, or they agreed a draw. Nil if it is over
  /// already, or `outcome` is one only the board gives.
  fun ended(outcome: Outcome): Played? {
    if (this.outcome != null || outcome.isOnTheBoard) return null
    val game = Game(this)
    game.outcome = outcome
    return Played(game, listOf(GameEvent.ended(outcome)))
  }

  // MARK: - Games from older versions

  /// Replays a game played by a version of the app whose rules were different, such as 1.x,
  /// which allowed an en passant capture long after the pawn's double step. Moves are trusted,
  /// and the game may have continued past a draw.
  ///
  /// Throws if a move starts from an empty tile or from the wrong side's piece.
  constructor(variant: Variant, trusting: List<Move>, @Suppress("UNUSED_PARAMETER") unused: Unit = Unit) : this(variant) {
    for (move in trusting) playTrusted(move)
  }

  /// Plays a move received from someone whose version of the app may have different rules, such
  /// as an online opponent on 1.x. Trusted as `Game(variant, trusting = moves)` trusts a whole game.
  fun playing(trusting: Move, @Suppress("UNUSED_PARAMETER") unused: Unit = Unit): Played {
    val game = Game(this)
    val events = game.playTrusted(trusting)
    return Played(game, events)
  }

  private fun playTrusted(move: Move): List<GameEvent> {
    // A game its players ended stays ended: only a draw the rules gave may be played past.
    if (position[move.from]?.side != sideToMove || outcome?.isOnTheBoard == false) {
      throw IllegalMove(move = move, ply = records.size)
    }
    val board = position.board()
    board.allowLateEnPassant(move)
    return apply(move, on = board)
  }
}

/// If a pawn captures onto an empty tile, makes the enemy pawn just past that tile capturable.
private fun Board.allowLateEnPassant(move: Move) {
  val from = move.from.raw
  val to = move.to.raw
  val code = cells[from]
  if (!rules.isPawn[code] || cells[to] != 0 || enPassant.passes(to) ||
    !rules.pawnCaptures.contains(rules.row(code, from), to)
  ) return

  for (enemy in rules.steppers[code.codeSide xor 1]) {
    if (!rules.isPawn[enemy]) continue
    val paths = rules.row(enemy, to) * rules.pathsPerPawn
    for (path in paths until paths + rules.pathsPerPawn) {
      val pawn = rules.pawnPaths.first(path)
      if (pawn < 0 || cells[pawn] != enemy) continue
      setEnPassant(Board.EnPassant(pawn = pawn, passed = to, passedFirst = to))
      return
    }
  }
}
