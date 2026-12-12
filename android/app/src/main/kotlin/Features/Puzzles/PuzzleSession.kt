package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.time.Instant
import java.util.Calendar
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.delay

/// One puzzle being solved: the board as it stands, and how far into the solution the player is.
///
/// The player makes the solver's moves. A right one stays and the defender's reply follows a
/// moment later; a wrong one is shown, then taken back. Stuck, they may be pointed to the piece
/// to move (`showHint()`), or shown the move itself (`showNextMove()`), one at a time, and find
/// the rest themselves.
///
/// A puzzle already solved or shown today opens finished, as it was left.
class PuzzleSession(
  val puzzle: DailyPuzzle,
  /// The day this puzzle is set for, as `DailyPuzzles.day(for:)` counts them.
  val day: Int = 0,
  /// How long a reply or a wrong move stays before the board changes again.
  private val pause: Duration = 600.milliseconds,
  private val sounds: SoundEffects? = null,
  /// Where Settings ▸ Sound Effects is kept.
  private val settings: UserDefaults = UserDefaults.appGroup,
  /// Where the streak is kept, or nil to keep it only while the session lasts.
  private val streakStore: PuzzleStreakStore? = null,
  /// Told of a streak that earns something (Sixth Sense), or nil to tell nobody.
  private val achievements: AchievementService? = null,
  /// Asked for a review as the streak reaches two days, or nil to ask nobody.
  private val reviews: ReviewPrompting? = null,
) {
  enum class Feedback { right, wrong }

  var game: Game by mutableStateOf(puzzle.start)
    private set

  /// Moves of the solution played so far, replies included.
  var played: Int by mutableIntStateOf(0)
    private set

  /// What the player's last move was.
  var feedback: Feedback? by mutableStateOf(null)
    private set

  /// A reply, or a wrong move being taken back, is on its way.
  var isBusy: Boolean by mutableStateOf(false)
    private set

  /// The player was shown the solution's last move: seen, not solved.
  var isRevealed: Boolean by mutableStateOf(false)
    private set

  /// The piece the player was pointed to, which wiggles on the board; gone once a move is made.
  var hint: BoardHint? by mutableStateOf(null)
    private set

  /// Days in a row solved, today's included once it is.
  var streak: PuzzleStreak by mutableStateOf(streakStore?.puzzleStreak ?: PuzzleStreak())
    private set

  init {
    val result = streak.result(on = day)
    if (result != null) {
      var game = puzzle.start
      for (move in puzzle.solution) {
        runCatching { game.playing(move).game }.getOrNull()?.let { game = it }
      }
      this.game = game
      played = puzzle.solution.size
      isRevealed = result == PuzzleStreak.Result.revealed
    }
  }

  /// The whole solution has been played, by the player or by asking to see it.
  val isOver: Boolean get() = played == puzzle.solution.size

  /// The player made the last move themselves, whatever they were shown before it.
  val isSolved: Boolean get() = isOver && !isRevealed
  val canMove: Boolean get() = !isOver && !isBusy

  /// The solver's moves still to make: a mate in three is a mate in two once its first move is
  /// made, by the player or for them.
  val movesLeft: Int get() = (puzzle.solution.size - played + 1) / 2

  suspend fun play(move: Move) {
    if (!canMove) return
    val next = runCatching { game.playing(move).game }.getOrNull() ?: return
    val before = game
    show(next)
    // Any mate is a right answer to a mate puzzle; otherwise only the solution's move is.
    val mates = next.outcome == Outcome.checkmate(winner = puzzle.solver)
    if (!(move == puzzle.solution[played] || mates)) {
      feedback = Feedback.wrong
      isBusy = true
      delay(pause)
      game = before
      isBusy = false
      return
    }
    feedback = Feedback.right
    played = if (mates) puzzle.solution.size else played + 1
    if (isOver) {
      record { it.solve(on = day) }
      for (achievement in EarnedAchievements.forPuzzleStreak(streak.count(on = day))) {
        achievements?.unlock(achievement)
      }
      if (streak.count(on = day) == 2) reviews?.requestReview(showing = game.outcome)
      playSound(SoundEffects.Sound.win)
    } else {
      playReply()
    }
  }

  /// Points the player to the piece the solution moves next, and moves nothing: it wiggles where
  /// it stands, again at each press. Not the move, so the day still counts.
  fun showHint() {
    if (!canMove) return
    hint = BoardHint(cell = puzzle.solution[played].from, count = (hint?.count ?: 0) + 1)
  }

  /// Makes the solver's next move for the player, and the defender's reply follows as it does
  /// a move of their own: a mate in three becomes a mate in two, still theirs to find. Asked
  /// again and again it plays the whole solution; shown its last move, the puzzle is seen and
  /// not solved, and only then is the day lost.
  suspend fun showNextMove() {
    if (!canMove) return
    feedback = null
    playNext()
    if (isOver) {
      isRevealed = true
      record { it.reveal(on = day) }
    } else {
      playReply()
    }
  }

  private fun record(change: (PuzzleStreak) -> PuzzleStreak) {
    streak = change(streak)
    streakStore?.puzzleStreak = streak
  }

  private suspend fun playReply() {
    isBusy = true
    delay(pause)
    playNext()
    isBusy = false
  }

  /// The solution's next move, on the board.
  private fun playNext() {
    runCatching { game.playing(puzzle.solution[played]).game }.getOrNull()?.let { show(it) }
    played += 1
  }

  private fun show(next: Game) {
    game = next
    hint = null
    playSound(if (next.lastMove?.isCheck == true) SoundEffects.Sound.check else SoundEffects.Sound.move)
  }

  /// Unless the player turned sounds off. Read each time, as the game's sounds are.
  private fun playSound(sound: SoundEffects.Sound) {
    val sounds = sounds ?: return
    if (!settings.isOn(SharedSetting.soundEffectsEnabled)) return
    sounds.play(sound)
  }

  companion object {
    /// Today's puzzle from the ones the app ships, or nil if there are none.
    ///
    /// They are all Gliński's game: puzzles in more than one variant were confusing. The other
    /// variant's puzzles wait in `docs/`, outside the app.
    ///
    /// ANDROID: no bundle to name. `puzzles` are the app's own, the asset the build copies from
    /// the iOS project; a test on this Mac hands in the file's.
    ///
    /// - Parameter sounds: the app's, which outlives each day's session (`SoundEffects`); nil
    ///   plays nothing.
    fun today(
      on: Double = System.currentTimeMillis() / 1000.0,
      puzzles: List<DailyPuzzle> = shipped(),
      streakStore: PuzzleStreakStore? = UserDefaults.standard.streakStore,
      achievements: AchievementService? = null,
      reviews: ReviewPrompting? = null,
      sounds: SoundEffects? = null,
    ): PuzzleSession? {
      if (puzzles.isEmpty()) return null
      val index = DailyPuzzles.index(on, count = puzzles.size)
      return PuzzleSession(
        puzzle = puzzles[index], day = DailyPuzzles.day(on), sounds = sounds, streakStore = streakStore,
        achievements = achievements, reviews = reviews,
      )
    }

    /// Midnight on the player's clock, when the next day's puzzle is set.
    fun nextPuzzleTime(after: Double = System.currentTimeMillis() / 1000.0, calendar: Calendar = Calendar.getInstance()): Double {
      val zone = calendar.timeZone.toZoneId()
      val today = Instant.ofEpochMilli(Math.round(after * 1000)).atZone(zone).toLocalDate()
      // The start of today and a day on, as `Calendar.startOfDay(for:)` and `date(byAdding:)` find
      // them: where the clocks change at midnight, the first moment the day has.
      return today.atStartOfDay(zone).plusDays(1).toInstant().toEpochMilli() / 1000.0
    }

    /// The puzzles the app ships, a year of them; none if the file is missing or unreadable. Read
    /// on any thread: the puzzle reminders read them off the main one (`PuzzleReminders`).
    ///
    /// ANDROID: the file is read and its puzzles proved once, and kept: a year of them is asked
    /// for each time the tab comes up.
    fun shipped(): List<DailyPuzzle> = shippedPuzzles

    /// The puzzles in a file's bytes; none if it is unreadable.
    fun shipped(data: ByteArray?): List<DailyPuzzle> {
      data ?: return emptyList()
      return runCatching { DailyPuzzles.puzzles(from = data) }.getOrNull() ?: emptyList()
    }

    private val shippedPuzzles: List<DailyPuzzle> by lazy {
      shipped(data = runCatching { Platform.context.assets.open("apple/files/DailyPuzzles.json").use { it.readBytes() } }.getOrNull())
    }
  }
}
