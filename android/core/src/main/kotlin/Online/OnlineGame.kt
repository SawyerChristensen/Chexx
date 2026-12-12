package com.owlorchard.hexchess

import kotlinx.serialization.Serializable

/// An online game as the server keeps it (`GET /v1/games/<code>`; `docs/CLOUDFLARE_PLAN.md` §4).
///
/// Whoever made the code sits as Black and whoever joins as White, who moves first, as in 1.x;
/// Random Match seats the first to come as Black.
@Serializable(with = OnlineGameSerializer::class)
data class OnlineGame(
  val code: String,
  val status: Status,
  val black: Seat,
  /// Null until someone joins.
  val white: Seat? = null,
  val moves: List<Move>,
  /// Null until the game is over.
  val end: End? = null,
  /// Whether the result counted for the ratings: false against a guest, past the day's limit
  /// for the same two players, or when the end was in dispute. Null until the server knows.
  val rated: Boolean? = null,
  /// Each side's rating before and after, for a rated game once it is over.
  val ratings: Ratings? = null,
  /// Made by Random Match, between strangers, whose photos are not shown.
  val isRandomMatch: Boolean,
  /// Who has offered a draw the other has neither answered nor moved on from.
  val drawOffer: Side? = null,
) {
  enum class Status(val rawValue: String) {
    waiting("waiting"),
    playing("playing"),
    over("over");

    companion object {
      fun fromRaw(rawValue: String): Status? = entries.firstOrNull { it.rawValue == rawValue }
    }
  }

  /// One of the two players, as the game began.
  @Serializable
  data class Seat(
    val id: String,
    val name: String = "",
    val country: String = "",
    /// The version of their photo on the server, null without one.
    val avatar: String? = null,
    /// Their rating as the game began; null for a guest.
    val rating: Int? = null,
  )

  @Serializable(with = OnlineGameEndSerializer::class)
  data class End(
    /// `checkmate`, `stalemate`, `quietMoveLimit` or `repetition` on the board; `resignation`
    /// (the winner is the other player) or `agreement`, a draw the players agreed; `abandoned`
    /// after 90 days without a move, or `disputed` when the two apps and the server disagreed.
    val kind: String,
    val winner: Side?,
    /// How many moves had been played.
    val ply: Int,
  ) {
    /// The end, where the players made it themselves: a resignation, or a draw agreed. Null
    /// for one the board gives, which the game screen sees for itself.
    val madeByPlayers: Outcome?
      get() = when (kind) {
        "resignation" -> winner?.let { Outcome.resignation(winner = it) }
        "agreement" -> Outcome.agreement
        else -> null
      }
  }

  /// As the server writes them: `{black: {before, after}, white: {before, after}}`.
  @Serializable
  data class Ratings(val black: Change, val white: Change) {
    @Serializable
    data class Change(val before: Int, val after: Int)

    operator fun get(side: Side): Change = if (side == Side.white) white else black
  }

  /// The side `playerID` plays, null if they are not playing.
  fun side(of: String): Side? = when (of) {
    black.id -> Side.black
    white?.id -> Side.white
    else -> null
  }

  /// The other player, null while nobody has joined or for someone not playing.
  fun opponent(of: String): Seat? = when (side(of)) {
    Side.black -> white
    Side.white -> black
    else -> null
  }

  companion object {
    /// After offering a draw, a player waits until this many more moves have been played to offer
    /// another: a move each (`movesBetweenOffers` in the server's `match.ts`).
    const val movesBetweenDrawOffers = 2
  }
}

/// As the server writes an end: "checkmate white", "stalemate black", "repetition",
/// "quietMoveLimit", "resignation white" (White won), "agreement".
val Outcome.wireName: String
  get() = when (this) {
    is Outcome.checkmate -> "checkmate ${winner.wireName}"
    is Outcome.stalemate -> "stalemate ${by.wireName}"
    Outcome.quietMoveLimit -> "quietMoveLimit"
    Outcome.repetition -> "repetition"
    is Outcome.resignation -> "resignation ${winner.wireName}"
    Outcome.agreement -> "agreement"
  }

/// What a player says about a draw (`POST /v1/games/<code>/draw`).
enum class DrawAction(val rawValue: String) {
  /// Offers one, which stands until the other player answers or moves. While the other's offer
  /// stands, it accepts that.
  offer("offer"),
  accept("accept"),
  decline("decline");

  companion object {
    fun fromRaw(rawValue: String): DrawAction? = entries.firstOrNull { it.rawValue == rawValue }
  }
}

/// "white" or "black", as the server and 1.x write a side.
val Side.wireName: String get() = if (this == Side.white) "white" else "black"

/// The Swift's `Side(wireName:)`: null for anything but "white" and "black".
fun Side(wireName: String): Side? = when (wireName) {
  "white" -> Side.white
  "black" -> Side.black
  else -> null
}
