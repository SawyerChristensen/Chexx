package com.owlorchard.hexchess

import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlin.math.floor
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/// A game in progress, as kept in a file. Reads the format 2.0 writes, and writes it: the same
/// file as the iPhone's, byte for byte, so that a save could move from one to the other.
///
/// ANDROID: 1.x was never on Android, so the readers of 1.x's files are left out. A file with no
/// format number, which the iPhone reads as 1.x's, is refused here as no saved game.
///
/// `savedAt` is seconds since 1970. `SavedGame(data = …, legacyOpponent = …)` reads a file, and
/// throws as the Swift's `init(data:legacyOpponent:)` does.
data class SavedGame(
  val variant: Variant.ID,
  /// The rules the game began under. Not raised when it is continued under newer ones, because
  /// its earlier moves may not be legal under those.
  val rulesRevision: Int,
  val moves: List<Move>,
  val opponent: Opponent,
  val savedAt: Double,
) {
  sealed class Opponent {
    /// Two people sharing a device.
    data object passAndPlay : Opponent()

    data class cpu(val side: Side, val level: String) : Opponent()
  }

  /// Replays the moves. Games begun under older rules are trusted rather than checked.
  fun game(): Game {
    val variant = Variant.withID(variant) ?: throw FormatError.unknownVariant(variant.rawValue)
    return if (rulesRevision < variant.rulesRevision) Game(variant, trusting = moves) else Game(variant, replaying = moves)
  }

  // MARK: - Files

  fun data(): ByteArray {
    val variant = Variant.withID(variant) ?: throw FormatError.unknownVariant(variant.rawValue)
    return json.encodeToString(FileV2.serializer(), FileV2(this, variant)).toByteArray(Charsets.UTF_8)
  }

  @Serializable
  private class Header(val format: Int? = null)

  // MARK: - Version 2

  /// Its keys in the order of the alphabet, as the Swift's encoder sorts them, and a date as
  /// ISO 8601 in whole seconds.
  @Serializable
  private class FileV2(
    /// Missing for pass-and-play.
    val cpu: CPU? = null,
    val format: Int,
    val moves: List<String>,
    val rules: Int,
    val savedAt: String,
    val variant: String,
  ) {
    @Serializable
    class CPU(val level: String, val side: String)

    constructor(game: SavedGame, variant: Variant) : this(
      cpu = (game.opponent as? Opponent.cpu)?.let {
        CPU(level = it.level, side = if (it.side == Side.white) "white" else "black")
      },
      format = newestFormat,
      moves = game.moves.map { MoveText.text(`for` = it, `in` = variant) },
      rules = game.rulesRevision,
      savedAt = DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochSecond(floor(game.savedAt).toLong())),
      variant = game.variant.rawValue,
    )
  }

  companion object {
    /// 1.x files had no number. 2.0 writes 2.
    const val newestFormat = 2

    private val json = Json { ignoreUnknownKeys = true }

    /// - Parameter legacyOpponent: whom a 1.x file was played against, since the file does not say.
    ///   ANDROID: nothing reads it, there being no 1.x files; it is here for the Swift's callers.
    operator fun invoke(
      data: ByteArray, @Suppress("UNUSED_PARAMETER") legacyOpponent: Opponent = Opponent.passAndPlay,
    ): SavedGame {
      val text = String(data, Charsets.UTF_8)
      val header = decode(Header.serializer(), text)
      return when (val format = header.format) {
        // ANDROID: the iPhone reads a file with no number as 1.x's.
        null -> throw FormatError.notASavedGame
        2 -> readV2(text)
        else -> throw FormatError.newerFormat(format)
      }
    }

    private fun <File> decode(type: kotlinx.serialization.KSerializer<File>, text: String): File =
      try {
        json.decodeFromString(type, text)
      } catch (_: Exception) {
        throw FormatError.notASavedGame
      }

    private fun readV2(text: String): SavedGame {
      val file = decode(FileV2.serializer(), text)
      val savedAt = date(file.savedAt) ?: throw FormatError.notASavedGame
      val variant = Variant.withID(Variant.ID(rawValue = file.variant)) ?: throw FormatError.unknownVariant(file.variant)
      return SavedGame(
        variant = variant.id,
        rulesRevision = file.rules,
        moves = file.moves.map { MoveText.move(from = it, `in` = variant) },
        opponent = file.cpu?.let { Opponent.cpu(side = if (it.side == "white") Side.white else Side.black, level = it.level) }
          ?: Opponent.passAndPlay,
        savedAt = savedAt)
    }

    /// A date as the Swift's `.iso8601` reads one: the day, `T`, the time to the second or finer,
    /// and `Z` or the hours and minutes from it.
    private val stamp = Regex("""(\d{4})-(\d{2})-(\d{2})[Tt](\d{2}):(\d{2}):(\d{2})(\.\d+)?(?:[Zz]|([+-])(\d{2}):?(\d{2}))""")

    private fun date(text: String): Double? {
      val parts = stamp.matchEntire(text)?.groupValues ?: return null
      return try {
        val time = LocalDateTime.of(
          parts[1].toInt(), parts[2].toInt(), parts[3].toInt(), parts[4].toInt(), parts[5].toInt(), parts[6].toInt())
        val sign = if (parts[8] == "-") -1 else 1
        val offset = if (parts[8].isEmpty()) ZoneOffset.UTC
        else ZoneOffset.ofHoursMinutes(sign * parts[9].toInt(), sign * parts[10].toInt())
        time.toEpochSecond(offset) + (parts[7].ifEmpty { "0" }).toDouble()
      } catch (_: DateTimeException) {
        null
      }
    }
  }
}
