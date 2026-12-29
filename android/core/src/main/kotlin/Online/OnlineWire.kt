package com.owlorchard.hexchess

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

// The games, frames and players as the server writes them (`docs/CLOUDFLARE_PLAN.md` §4;
// `Backend/cloudflare/src/games/match.ts`, `src/durable/game-object.ts`). `Tests/Support/Wire`
// holds an example of each, which the iPhone's tests, these and the server's all read.

/// A game as the server writes one: its moves pairs of numbers, its sides in words.
@Serializable
private data class WireGame(
  val code: String,
  val status: String,
  val black: OnlineGame.Seat,
  val white: OnlineGame.Seat? = null,
  val moves: List<List<Int>>,
  val end: OnlineGame.End? = null,
  val rated: Boolean? = null,
  val ratings: OnlineGame.Ratings? = null,
  val random: Boolean? = null,
  val drawOffer: String? = null,
)

internal object OnlineGameSerializer : KSerializer<OnlineGame> {
  override val descriptor: SerialDescriptor = WireGame.serializer().descriptor

  override fun deserialize(decoder: Decoder): OnlineGame {
    val wire = decoder.decodeSerializableValue(WireGame.serializer())
    val moves = try {
      wire.moves.mapIndexed { ply, pair -> OnlineMoves.move(from = pair, ply = ply) }
    } catch (error: Exception) {
      throw SerializationException("moves: $error")
    }
    return OnlineGame(
      code = wire.code,
      status = OnlineGame.Status.fromRaw(wire.status) ?: throw SerializationException("status"),
      black = wire.black,
      white = wire.white,
      moves = moves,
      end = wire.end,
      rated = wire.rated,
      ratings = wire.ratings,
      isRandomMatch = wire.random ?: false,
      drawOffer = wire.drawOffer?.let { Side(wireName = it) },
    )
  }

  /// The app never sends a game; written as the server writes one, for a test that wants it.
  override fun serialize(encoder: Encoder, value: OnlineGame) {
    encoder.encodeSerializableValue(
      WireGame.serializer(),
      WireGame(
        code = value.code, status = value.status.rawValue, black = value.black, white = value.white,
        moves = value.moves.map { OnlineMoves.pair(it) }, end = value.end, rated = value.rated,
        ratings = value.ratings, random = value.isRandomMatch, drawOffer = value.drawOffer?.wireName,
      ),
    )
  }
}

@Serializable
private data class WireEnd(val kind: String, val winner: String? = null, val ply: Int)

internal object OnlineGameEndSerializer : KSerializer<OnlineGame.End> {
  override val descriptor: SerialDescriptor = WireEnd.serializer().descriptor

  override fun deserialize(decoder: Decoder): OnlineGame.End {
    val wire = decoder.decodeSerializableValue(WireEnd.serializer())
    return OnlineGame.End(kind = wire.kind, winner = wire.winner?.let { Side(wireName = it) }, ply = wire.ply)
  }

  override fun serialize(encoder: Encoder, value: OnlineGame.End) {
    encoder.encodeSerializableValue(WireEnd.serializer(), WireEnd(kind = value.kind, winner = value.winner?.wireName, ply = value.ply))
  }
}

/// What the server sends down a game's socket.
@Serializable(with = GameFrameSerializer::class)
sealed interface GameFrame {
  /// The game as it stands, first thing, and again after every reconnection.
  data class game(val game: OnlineGame) : GameFrame

  /// White's seat is taken: the game has begun.
  data class joined(val white: OnlineGame.Seat, val black: OnlineGame.Seat) : GameFrame

  /// A move, the `ply`th, counted from 0, as two numbers.
  data class move(val ply: Int, val move: List<Int>) : GameFrame

  /// A draw was offered by that side; or with nobody, the offer is gone: declined, or left
  /// behind by a move.
  data class draw(val by: Side?) : GameFrame

  /// The game is over, and whether it counted.
  data class over(val end: OnlineGame.End?, val rated: Boolean, val ratings: OnlineGame.Ratings?) : GameFrame

  /// A move or report this device sent was turned down.
  data class refused(val ply: Int?, val reason: String) : GameFrame

  /// Anything this version does not know.
  data object other : GameFrame
}

internal object GameFrameSerializer : KSerializer<GameFrame> {
  override val descriptor: SerialDescriptor = JsonObject.serializer().descriptor

  override fun deserialize(decoder: Decoder): GameFrame {
    val json = (decoder as JsonDecoder).json
    val frame = decoder.decodeJsonElement() as? JsonObject ?: throw SerializationException("a frame is an object")
    /// The value under `key`, null where it is left out or null.
    fun present(key: String): JsonElement? = frame[key]?.takeUnless { it is JsonNull }
    fun needed(key: String): JsonElement = present(key) ?: throw SerializationException(key)
    return when (needed("t").jsonPrimitive.content) {
      "game" -> GameFrame.game(json.decodeFromJsonElement(OnlineGame.serializer(), needed("game")))
      "joined" -> GameFrame.joined(
        white = json.decodeFromJsonElement(OnlineGame.Seat.serializer(), needed("seat")),
        black = json.decodeFromJsonElement(OnlineGame.Seat.serializer(), needed("black")),
      )
      "move" -> GameFrame.move(
        ply = needed("ply").jsonPrimitive.intOrNull ?: throw SerializationException("ply"),
        move = json.decodeFromJsonElement(MoveRequest.pair, needed("move")),
      )
      "draw" -> GameFrame.draw(by = present("by")?.let { Side(wireName = it.jsonPrimitive.content) })
      "over" -> GameFrame.over(
        end = present("outcome")?.let { json.decodeFromJsonElement(OnlineGame.End.serializer(), it) },
        rated = present("rated")?.jsonPrimitive?.booleanOrNull ?: false,
        ratings = present("ratings")?.let { json.decodeFromJsonElement(OnlineGame.Ratings.serializer(), it) },
      )
      "refused" -> GameFrame.refused(
        ply = present("ply")?.jsonPrimitive?.intOrNull,
        reason = present("reason")?.jsonPrimitive?.content ?: "",
      )
      else -> GameFrame.other
    }
  }

  override fun serialize(encoder: Encoder, value: GameFrame): Unit = error("A frame is only ever read.")
}

/// The game after `frame`. Null for a frame that does not change it, or a move out of turn,
/// which the next `game` frame mends.
fun OnlineGame.applying(frame: GameFrame): OnlineGame? = when (frame) {
  is GameFrame.game -> frame.game
  is GameFrame.joined -> copy(white = frame.white, black = frame.black, status = OnlineGame.Status.playing)
  is GameFrame.move -> {
    val move = if (frame.ply == moves.size) try { OnlineMoves.move(from = frame.move, ply = frame.ply) } catch (_: Exception) { null } else null
    move?.let { copy(moves = moves + it) }
  }
  is GameFrame.draw -> copy(drawOffer = frame.by)
  is GameFrame.over -> copy(status = OnlineGame.Status.over, end = frame.end ?: end, rated = frame.rated, ratings = frame.ratings, drawOffer = null)
  is GameFrame.refused, GameFrame.other -> null
}

/// What the server sends down the Random Match socket.
@Serializable
data class QueueFrame(
  /// `waiting` unless someone is there at once, then `matched` with the game's code, after which
  /// the server closes the socket.
  val t: String,
  val code: String? = null,
  /// With `waiting`: how many played in the last day, and how many seconds a search usually takes.
  /// Null where the server cannot tell, and absent from one older than December 2026.
  val players: Int? = null,
  val wait: Double? = null,
)

/// `POST /v1/games/<code>/moves`.
@Serializable
data class MoveRequest(val ply: Int, val move: List<Int>) {
  companion object {
    /// A move's two numbers.
    internal val pair: KSerializer<List<Int>> = ListSerializer(Int.serializer())
  }
}

/// `POST /v1/games/<code>/end`.
@Serializable
data class EndReport(val ply: Int, val outcome: String)

/// An empty JSON body, `{}`: `POST /v1/games`, `…/join` and `…/resign`.
@Serializable
class EmptyRequest

/// `POST /v1/games/<code>/draw`: `offer`, `accept` or `decline`.
@Serializable
data class DrawRequest(val action: String)

/// `PUT /v1/games/<code>/live-activity`: where the Lock Screen's activity of the game is reached.
// ANDROID: an iPhone's request, which nothing here sends: kept so that the wire is whole.
@Serializable
data class LiveActivityRequest(
  /// The activity's push token, in hex.
  val token: String,
  /// A build run from Xcode, whose token only APNs' sandbox knows.
  val sandbox: Boolean,
  /// The opponent as the activity names them: the server's pushes name them so too.
  val opponentName: String,
)

/// `GET /v1/players/<id>`.
@Serializable
data class PublicPlayer(
  val id: String,
  val name: String? = null,
  val country: String? = null,
  val avatar: String? = null,
  val photoURL: String? = null,
)

/// `GET /v1/leaderboard`.
@Serializable
data class LeaderboardAnswer(val rows: List<Row>) {
  @Serializable
  data class Row(
    val rank: Int,
    val id: String,
    val name: String? = null,
    val country: String? = null,
    val elo: Int,
    val avatar: String? = null,
    val photoURL: String? = null,
  )
}
