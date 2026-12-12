package com.owlorchard.hexchess

import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.suspendCoroutine
import kotlin.time.TimeSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext

/// The CPU opponent.
///
/// An actor in the Swift; here its work runs one piece at a time on a thread of its own, so that a
/// search can never run on the main thread or beside another search. A search on the main thread
/// would play the same move and freeze the board for as long as it took.
///
/// A running search keeps it busy, so stop one by cancelling the coroutine that asked for it. As
/// in the Swift, a cancelled request still comes back, with nil or with what it had found, rather
/// than throwing, and the next request waits only for the search to notice.
class CPUPlayer
/// - Parameter willSearch: called where the search runs. For tests.
internal constructor(val level: CPULevel, variant: Variant, private val willSearch: () -> Unit) {
  private val search = Search(variant)
  private val thread = Dispatchers.Default.limitedParallelism(1)

  constructor(level: CPULevel, variant: Variant) : this(level, variant, willSearch = {})

  /// The move to play, or nil if there is none or the task was cancelled before one was found.
  suspend fun move(`in`: Game): Move? = onItsThread { task ->
    move(`in`, systemRandom(), task)
  }

  /// The same choices every time, for tests.
  internal suspend fun move(`in`: Game, seed: ULong): Move? = onItsThread { task ->
    move(`in`, SeededGenerator(seed = seed), task)
  }

  private fun move(game: Game, random: SeededGenerator, task: Task): Move? {
    if (game.outcome != null || task.isCancelled) return null
    OpeningBook.move(`for` = game, using = random)?.let { return it }

    willSearch()
    val limits = Search.Limits()
    limits.depth = level.depth
    limits.deadline = TimeSource.Monotonic.markNow() + level.thinkingTime
    limits.isCancelled = { task.isCancelled }

    if (level.carelessness > 0) {
      return carelessMove(game, limits, random, task)
    }
    val found = search.run(game, limits, using = random)
    return if (task.isCancelled && found?.depth == 0) null else found?.move
  }

  /// Thinks about the player's position until the task is cancelled, so that the reply comes
  /// sooner.
  /// - Parameter pickedUp: the piece the player has picked up, if any.
  suspend fun ponder(on: Game, pickedUp: Cell? = null) {
    val game = on
    onItsThread { task ->
      if (game.outcome == null && !task.isCancelled) {
        willSearch()
        val limits = Search.Limits()
        limits.firstFrom = pickedUp
        limits.isCancelled = { task.isCancelled }
        search.run(game, limits, using = systemRandom())
      }
    }
  }

  /// The best of the moves it did not overlook. This still plays with a purpose, which choosing
  /// at random among decent moves does not.
  private fun carelessMove(game: Game, limits: Search.Limits, random: SeededGenerator, task: Task): Move? {
    val scored = search.scores(game, limits).shuffled(using = random)
    if (task.isCancelled) return null
    val noticed = scored.filter { Int.random(`in` = 0 until 100, using = random) >= level.carelessness }
    // Out of time before even one was scored, any move beats none.
    // Swift's `max(by:)` keeps the first of equals.
    var best: Search.Scored? = null
    for (move in noticed) if (best == null || best.score < move.score) best = move
    return (best ?: scored.firstOrNull())?.move
      ?: game.position.legalMoves().randomElement(using = random)
  }

  // ANDROID: the port has no `RandomNumberGenerator` to stand for either kind: what draws is a
  // `SeededGenerator`, so the Swift's `SystemRandomNumberGenerator` is one whose seed nobody knows.
  private fun systemRandom(): SeededGenerator = SeededGenerator(seed = kotlin.random.Random.nextLong().toULong())

  // MARK: - Its thread

  /// The coroutine that asked: Swift's `Task`, of which the search asks `isCancelled`.
  private class Task(private val job: Job?) {
    val isCancelled: Boolean get() = job?.isCancelled == true
  }

  /// Runs work on the player's own thread, after whatever it was asked before, and comes back with
  /// its answer whether or not the asker was cancelled meanwhile: the work is told who asked, and
  /// stops by itself when they are cancelled, as the actor's does. (`withContext` would throw the
  /// answer away and a `CancellationException` in its place.)
  private suspend fun <T> onItsThread(work: (Task) -> T): T {
    val task = Task(currentCoroutineContext()[Job])
    return suspendCoroutine { asker ->
      thread.dispatch(EmptyCoroutineContext, Runnable { asker.resumeWith(runCatching { work(task) }) })
    }
  }
}
