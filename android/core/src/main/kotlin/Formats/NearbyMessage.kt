package com.owlorchard.hexchess

import java.io.ByteArrayOutputStream
import java.util.Base64
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/// What two devices playing nearby, over Bluetooth, say to each other (`NearbyMatch` in the app).
///
/// JSON, so that a later version can add to it and this one skips whatever it does not know. 1.x
/// never plays nearby, so nothing here has to be as 1.x wrote it.
///
/// The JSON is the iPhone's, key for key: a field that is nil is left out, and a photo is its
/// bytes in base64. (An iPhone writes its keys in no fixed order and a `/` as `\/`; both read
/// either.) `Data` is a `ByteArray`. The sender is given as `from`, as in the Swift:
/// `NearbyMessage(NearbyMessage.Kind.bye, from = token)`; `NearbyMessage(data)` is nil for what is
/// no message.
class NearbyMessage(
  val kind: Kind,
  from: String,
  /// In a hello: its place among the sender's hellos, counting from 1, so that one heard late,
  /// or twice, is known for what it is.
  val number: Int? = null,
  /// In a hello, the device the sender has chosen to play, if any; otherwise the one it is for.
  val partner: String? = null,
  /// In a hello: the `number` of the partner's last hello the sender has heard, if that hello
  /// chose the sender too.
  val seen: Int? = null,
  /// In a hello: the sender and its partner are playing, so the others leave them out.
  val paired: Boolean? = null,
  /// In a hello: the name the sender goes by, if they have one, ending in their flag where they
  /// have one (`Country.name` in the app).
  val name: String? = null,
  /// In a hello: the variant the sender would play (`Variant.ID`), and every variant they can.
  val variant: String? = null,
  val variants: List<String>? = null,
  /// In `moves` and `resign`, as `MoveText` writes them, in the game's variant.
  val moves: List<String>? = null,
  /// In `photo`, a small JPEG of the sender, of `photoLimit` bytes at most.
  val photo: ByteArray? = null,
) {
  @Serializable
  enum class Kind(val rawValue: String) {
    /// Who the sender is and whom they have chosen to play, said to everyone in reach.
    hello("hello"),

    /// Every move of the game so far, for the sender's partner.
    moves("moves"),

    /// The sender's photo, for their partner.
    photo("photo"),

    /// The sender gives the game up, after every move of the game so far, which it carries
    /// as `moves` does.
    resign("resign"),

    /// The sender has stopped looking, or left the game.
    bye("bye");

    companion object {
      fun fromRaw(rawValue: String): Kind? = entries.firstOrNull { it.rawValue == rawValue }
    }
  }

  /// The sender's token: random, and new each time they look for someone.
  val sender: String = from

  val data: ByteArray
    get() {
      // Strings, numbers and data, which always encode.
      val wire = Wire(
        kind = kind, sender = sender, number = number, partner = partner, seen = seen, paired = paired, name = name,
        variant = variant, variants = variants, moves = moves, photo = photo?.let { Base64.getEncoder().encodeToString(it) })
      return json.encodeToString(Wire.serializer(), wire).toByteArray(Charsets.UTF_8)
    }

  fun copy(
    kind: Kind = this.kind, from: String = this.sender, number: Int? = this.number, partner: String? = this.partner,
    seen: Int? = this.seen, paired: Boolean? = this.paired, name: String? = this.name, variant: String? = this.variant,
    variants: List<String>? = this.variants, moves: List<String>? = this.moves, photo: ByteArray? = this.photo,
  ): NearbyMessage = NearbyMessage(
    kind, from = from, number = number, partner = partner, seen = seen, paired = paired, name = name, variant = variant,
    variants = variants, moves = moves, photo = photo)

  override fun equals(other: Any?): Boolean =
    other is NearbyMessage && kind == other.kind && sender == other.sender && number == other.number &&
      partner == other.partner && seen == other.seen && paired == other.paired && name == other.name &&
      variant == other.variant && variants == other.variants && moves == other.moves &&
      (photo?.contentEquals(other.photo) ?: (other.photo == null))

  override fun hashCode(): Int =
    listOf(kind, sender, number, partner, seen, paired, name, variant, variants, moves, photo?.contentHashCode()).hashCode()

  override fun toString(): String =
    "NearbyMessage(kind=$kind, sender=$sender, number=$number, partner=$partner, seen=$seen, paired=$paired, " +
      "name=$name, variant=$variant, variants=$variants, moves=$moves, photo=${photo?.size?.let { "$it bytes" }})"

  /// The message as JSON has it: the Swift's own fields, a photo in base64 as `JSONEncoder` puts
  /// `Data`.
  @Serializable
  private class Wire(
    val kind: Kind,
    val sender: String,
    val number: Int? = null,
    val partner: String? = null,
    val seen: Int? = null,
    val paired: Boolean? = null,
    val name: String? = null,
    val variant: String? = null,
    val variants: List<String>? = null,
    val moves: List<String>? = null,
    val photo: String? = null,
  )

  companion object {
    /// The most a photo may be. A phone's are about 3 KB, a couple of dozen pieces.
    const val photoLimit = 8 * 1024

    private val json = Json { ignoreUnknownKeys = true }

    /// Nil if it is not a message, or of a kind this version does not know.
    operator fun invoke(data: ByteArray): NearbyMessage? {
      val wire = try {
        json.decodeFromString(Wire.serializer(), String(data, Charsets.UTF_8))
      } catch (_: Exception) {
        return null
      }
      // As `Data(base64Encoded:)` reads it: whole groups of four, and nothing but base64's own.
      val photo = wire.photo?.let { text ->
        if (text.length % 4 != 0) return null
        try {
          Base64.getDecoder().decode(text)
        } catch (_: IllegalArgumentException) {
          return null
        }
      }
      return NearbyMessage(
        wire.kind, from = wire.sender, number = wire.number, partner = wire.partner, seen = wire.seen,
        paired = wire.paired, name = wire.name, variant = wire.variant, variants = wire.variants, moves = wire.moves,
        photo = photo)
    }
  }
}

/// A message cut into pieces small enough for one Bluetooth write or notification, and put back
/// together where it lands. Each piece starts with three bytes: the message's number, which wraps
/// round, the piece's place in it, and how many pieces it has.
object NearbyPieces {
  internal const val headerLength = 3

  /// - Parameter number: the message's number; its low eight bits are sent, so one that is counted
  ///   up past 255 wraps round as the Swift's `UInt8` does.
  /// - Parameter limit: the most bytes a piece may have, its header included.
  fun split(data: ByteArray, number: Int, limit: Int): List<ByteArray> {
    val room = maxOf(1, limit - headerLength)
    val chunks = (0 until maxOf(data.size, 1) step room).map { start ->
      data.copyOfRange(start, minOf(start + room, data.size))
    }
    if (chunks.size > 255) return emptyList()
    return chunks.mapIndexed { index, chunk ->
      byteArrayOf(number.toByte(), index.toByte(), chunks.size.toByte()) + chunk
    }
  }

  fun split(data: ByteArray, number: UByte, limit: Int): List<ByteArray> = split(data, number = number.toInt(), limit = limit)

  /// The pieces heard from one device so far, put back together as they complete a message.
  class Assembly {
    private var number: Int? = null
    private val pieces = mutableMapOf<Int, ByteArray>()
    private var count = 0

    /// The whole message, once this was its last missing piece. A piece of a new message
    /// drops whatever was left of the one before.
    fun add(piece: ByteArray): ByteArray? {
      if (piece.size < headerLength) return null
      val bytes = IntArray(headerLength) { piece[it].toInt() and 0xFF }
      if (bytes[1] >= bytes[2]) return null
      if (number != bytes[0] || count != bytes[2]) {
        number = bytes[0]
        count = bytes[2]
        pieces.clear()
      }
      pieces[bytes[1]] = piece.copyOfRange(headerLength, piece.size)
      if (pieces.size != count) return null
      val message = ByteArrayOutputStream()
      for (index in 0 until count) message.write(pieces[index] ?: ByteArray(0))
      number = null
      pieces.clear()
      return message.toByteArray()
    }
  }
}
