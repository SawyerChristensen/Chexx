package com.owlorchard.hexchess

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.text.BreakIterator
import java.util.Locale

/// A finished game as a link carries it, for whoever opens the link to step through:
///
///     https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=…&b=Ada&bi=…&m=3Nv9Tw…&e=rb
///
/// The game-over card's Share sends one (`GameShare`, in the app). The link is the game: no server
/// keeps it. It is after the `?`, where the studio's site reads it, so that the link's preview in
/// a message is a picture of that game's board (`Backend/cloudflare/src/share`, which plays the
/// moves again and draws it, and keeps nothing). So the moves and the names do reach the site,
/// whenever a preview is made or the page is opened (Sawyer, December 2026: one link with its
/// board, in place of a picture, a line and a link).
///
/// After the `?`, items joined by `&`, an item the reader does not know passed over:
///
/// - `g`: the variant's id.
/// - `w`, `b`: the players' names as the game ended, each left out for a seat known only by its
///   colour. `wi`, `bi`: their ids on the Hex Chess server, by which the app asks for their name
///   and picture as they are now (`GameReplay`, in the app).
/// - `m`: the moves (`SharedMoves`), three characters each in Gliński's game. Left out for none.
/// - `e`: how the players ended it, where the board did not: `rw` White resigned, `rb` Black did,
///   `d` a draw agreed. Last, so that a link cut short is of a game not over, and is refused.
///
/// So a link is some 40 characters and three for every move: 400 for a game of 60 moves a side,
/// 1,000 for one of 160, and each player's name and id (28 characters) besides. It ends in a
/// letter or a digit, which no message app takes for punctuation after it.
///
/// Anyone can write a link, so reading one trusts nothing: a link that is not whole is refused,
/// never trapped on, and the moves are played as 1.x's are, on trust (`Game.init(_:trusting:)`),
/// since a game begun on 1.x may hold a move 2.0 would not make. A link proves nothing about who
/// played: it is a game to look at. The server reads a link as this does (`link.ts` there, and
/// its tests): change one only with the other.
///
/// A link is a `String` here, where the Swift has a `URL`: `url()` gives one, `SharedGame(url = …)`
/// reads one and `home` is one. `SharedGame(game, white = …, black = …)` is nil where the Swift's
/// `init?` is.
data class SharedGame(
  val variant: Variant.ID,
  val moves: List<Move>,
  /// How the players ended it, a resignation or a draw agreed; nil where the board did, which
  /// the moves say.
  val ending: Outcome? = null,
  val white: Player = Player(),
  val black: Player = Player(),
) {
  /// Who sat at one side.
  ///
  /// A name is kept to one line, trimmed, and to `longestName` characters; an id that is not
  /// one of the server's (`isPlayerID` there: letters and digits) is dropped, since it is
  /// put in an address.
  class Player(name: String? = null, id: String? = null) {
    /// Their name as the game ended; nil for a seat known only by its colour.
    val name: String? = name?.let(::cleaned)

    /// Their id on the Hex Chess server; nil for the CPU, and for anyone the game did not
    /// know by one.
    val id: String? = id?.takeIf { it.length in 1..128 && it.all { letter -> SharedMoves.isDigit(letter.code) } }

    override fun equals(other: Any?): Boolean = other is Player && name == other.name && id == other.id

    override fun hashCode(): Int = 31 * name.hashCode() + id.hashCode()

    override fun toString(): String = "Player(name=$name, id=$id)"

    companion object {
      const val longestName = 40

      private fun cleaned(name: String): String? {
        // A line break, a tab or anything else unprintable is a space.
        val printable = StringBuilder()
        name.codePoints().forEach { scalar ->
          if (isControl(scalar) || isNewline(scalar)) printable.append(' ') else printable.appendCodePoint(scalar)
        }
        var start = 0
        var end = printable.length
        while (start < end && isSpace(printable.codePointAt(start))) start += Character.charCount(printable.codePointAt(start))
        while (end > start && isSpace(printable.codePointBefore(end))) end -= Character.charCount(printable.codePointBefore(end))
        val trimmed = printable.substring(start, end)
        if (trimmed.isEmpty()) return null

        // The Swift counts what a reader sees as one character: a flag is one, not two.
        val characters = BreakIterator.getCharacterInstance(Locale.ROOT)
        characters.setText(trimmed)
        var kept = 0
        repeat(longestName) {
          val next = characters.next()
          if (next == BreakIterator.DONE) return trimmed
          kept = next
        }
        return trimmed.substring(0, kept)
      }

      /// `CharacterSet.controlCharacters`: Unicode's categories Cc and Cf.
      private fun isControl(scalar: Int): Boolean {
        val type = Character.getType(scalar)
        return type == Character.CONTROL.toInt() || type == Character.FORMAT.toInt()
      }

      /// `CharacterSet.newlines`.
      private fun isNewline(scalar: Int): Boolean = scalar in 0x0A..0x0D || scalar == 0x85 || scalar == 0x2028 || scalar == 0x2029

      /// `CharacterSet.whitespaces`: Unicode's category Zs, a tab, and Apple's own zero-width space.
      private fun isSpace(scalar: Int): Boolean =
        Character.getType(scalar) == Character.SPACE_SEPARATOR.toInt() || scalar == 0x09 || scalar == 0x200B
    }
  }

  operator fun get(side: Side): Player = if (side == Side.white) white else black

  /// The game, played again from its moves and ended as its players ended it. Throws for a
  /// variant this version does not know, a move from an empty tile or the wrong side's piece,
  /// and a game that is not over.
  fun game(): Game {
    val variant = checked()
    val played = try {
      Game(variant, trusting = moves)
    } catch (error: Game.IllegalMove) {
      throw FormatError.unreadableMove(MoveText.text(`for` = error.move, `in` = variant))
    }
    val ending = ending
    if (ending == null) {
      if (played.outcome == null) throw FormatError.unfinishedGame
      return played
    }
    // Only its players end a game so, and only one the board has not ended.
    val ended = played.ended(ending) ?: throw FormatError.notASharedGame
    return ended.game
  }

  /// The variant, once every move is seen to be on its board and to promote to one of its pieces.
  private fun checked(): Variant {
    val variant = Variant.withID(variant) ?: throw FormatError.unknownVariant(variant.rawValue)
    if (moves.size > longestGame) throw FormatError.notASharedGame
    for (move in moves) {
      val isOnBoard = move.from.index in 0 until variant.board.cellCount && move.to.index in 0 until variant.board.cellCount
      val isPromotionKnown = move.promotion?.let { variant.kind(withID = it) != null } ?: true
      if (!isOnBoard || !isPromotionKnown) throw FormatError.unreadableMove("${move.from.index} ${move.to.index}")
    }
    return variant
  }

  // MARK: - Links

  fun url(): String {
    val variant = checked()
    val items = mutableListOf("g" to this.variant.rawValue)
    for ((key, player) in listOf("w" to white, "b" to black)) {
      player.name?.let { items.add(key to it) }
      player.id?.let { items.add(key + "i" to it) }
    }
    if (moves.isNotEmpty()) items.add("m" to SharedMoves(variant).text(`for` = moves))
    when (val ending = ending) {
      is Outcome.resignation -> items.add("e" to if (ending.winner == Side.white) "rb" else "rw")
      Outcome.agreement -> items.add("e" to "d")
      else -> {}
    }
    return home + "?" + items.joinToString("&") { (key, value) -> "$key=${SharedLink.escaped(value)}" }
  }

  companion object {
    /// More moves than any game has: a link with more is refused before it is played.
    const val longestGame = 1000

    /// Where the links lead: Hex Chess's part of the studio's site, beside the invites' (`GameLink`,
    /// in the app).
    const val home = "https://${SharedLink.host}/hexchess/game"

    /// `game` as its link carries it. Nil while the game goes on: only a finished one is shared.
    operator fun invoke(game: Game, white: Player = Player(), black: Player = Player()): SharedGame? {
      val outcome = game.outcome ?: return null
      return SharedGame(
        variant = game.variant.id, moves = game.moves, ending = if (outcome.isOnTheBoard) null else outcome,
        white = white, black = black)
    }

    /// The same, by a name, for a caller that writes the Swift's `init?` so.
    fun of(game: Game, white: Player = Player(), black: Player = Player()): SharedGame? = invoke(game, white, black)

    /// Throws `notASharedGame` for any other address, and for a link that is not whole.
    operator fun invoke(url: String): SharedGame {
      val items = SharedLink.items(of = url) ?: throw FormatError.notASharedGame

      val id = items["g"] ?: throw FormatError.notASharedGame
      val variant = Variant.withID(Variant.ID(rawValue = id)) ?: throw FormatError.unknownVariant(id)
      val moves = SharedMoves(variant).moves(from = items["m"] ?: "")
      if (moves.size > longestGame) throw FormatError.notASharedGame
      val ending = when (items["e"]) {
        null -> null
        "rw" -> Outcome.resignation(winner = Side.black)
        "rb" -> Outcome.resignation(winner = Side.white)
        "d" -> Outcome.agreement
        else -> throw FormatError.notASharedGame
      }
      return SharedGame(
        variant = variant.id, moves = moves, ending = ending,
        white = Player(name = items["w"], id = items["wi"]), black = Player(name = items["b"], id = items["bi"]))
    }

    operator fun invoke(url: java.net.URI): SharedGame = invoke(url = url.toString())
  }
}

/// A link's address taken apart, and its items written, as Foundation's `URL` does both for the
/// Swift.
private object SharedLink {
  const val host = "owlorchard.com"
  private val path = listOf("hexchess", "game")

  /// What follows the `?` of a link to `SharedGame.home`, item by item, a later one of a name
  /// taking an earlier one's place. Nil for any other address, and for one with no `?`.
  fun items(of: String): Map<String, String>? {
    val query = query(of) ?: return null
    // `URL` takes a query that is not written as an address's is (a space, a `%` that begins no
    // two digits) as it stands; one that is, it reads `%` and two digits from.
    val isWritten = written.matches(query)
    val items = mutableMapOf<String, String>()
    for (item in query.split("&")) {
      val equals = item.indexOf('=')
      if (equals < 0) continue
      val value = item.substring(equals + 1)
      items[item.substring(0, equals)] = (if (isWritten) unescaped(value) else value) ?: continue
    }
    return items
  }

  private val written = Regex("""(?:[A-Za-z0-9\-._~!$&'()*+,;=:@/?]|%[0-9A-Fa-f]{2})*""")

  private fun query(link: String): String? {
    val address = link.substringBefore('#')
    val scheme = address.substringBefore(':', missingDelimiterValue = "")
    val rest = address.substring(minOf(scheme.length + 1, address.length))
    if (!scheme.equals("https", ignoreCase = true) || !rest.startsWith("//")) return null

    val authority = rest.substring(2).takeWhile { it != '/' && it != '?' }
    val named = authority.substringAfterLast('@').replace(Regex(""":\d*$"""), "")
    if (named.lowercase() != host) return null

    val after = rest.substring(2 + authority.length)
    val mark = after.indexOf('?')
    if (mark < 0) return null
    // A slash too many, before the `?` or between the two words, is passed over.
    val folders = after.substring(0, mark).split("/").filter { it.isNotEmpty() }.map { unescaped(it) }
    return if (folders == path) after.substring(mark + 1) else null
  }

  /// `removingPercentEncoding`: nil for a `%` that begins no two digits, and for bytes that are
  /// no text. A `+` stays a `+`.
  private fun unescaped(text: String): String? {
    if ('%' !in text) return text
    val bytes = ByteArrayOutputStream()
    var at = 0
    while (at < text.length) {
      if (text[at] == '%') {
        val high = text.getOrNull(at + 1)?.let(::hex) ?: return null
        val low = text.getOrNull(at + 2)?.let(::hex) ?: return null
        bytes.write(high * 16 + low)
        at += 3
      } else {
        val next = text.indexOf('%', at).let { if (it < 0) text.length else it }
        bytes.write(text.substring(at, next).toByteArray(Charsets.UTF_8))
        at = next
      }
    }
    val decoder = Charsets.UTF_8.newDecoder()
      .onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT)
    return try {
      decoder.decode(ByteBuffer.wrap(bytes.toByteArray())).toString()
    } catch (_: CharacterCodingException) {
      null
    }
  }

  private fun hex(digit: Char): Int? = when (digit) {
    in '0'..'9' -> digit - '0'
    in 'A'..'F' -> digit - 'A' + 10
    in 'a'..'f' -> digit - 'a' + 10
    else -> null
  }

  /// Everything but letters, digits and `-._~` as `%` and two digits, so that no message app
  /// ends the link early at a space or a bracket in a name, and no server reads a `+` as a space.
  fun escaped(value: String): String {
    val text = StringBuilder()
    for (byte in value.toByteArray(Charsets.UTF_8)) {
      val character = (byte.toInt() and 0xFF).toChar()
      if (character in unreserved) text.append(character) else text.append('%').append("%02X".format(byte.toInt() and 0xFF))
    }
    return text.toString()
  }

  private const val unreserved = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._~"
}

// MARK: - Moves

/// A game's moves as a link carries them: each a number, written with the digits 0-9, A-Z and a-z,
/// as many of them as the variant's largest number needs: three in Gliński's game. The number is
/// `(from × tiles + to) × (pieces + 1) + promotion`: the tiles by their index on the variant's
/// board, the promotion 0 for none or else the piece's place among the variant's, counted from 1.
///
/// Every tile and any promotion exactly, whichever moves are legal, so that fixing a rule cannot
/// change what an old link says. It does hold a variant to its board's tiles and its pieces' order
/// for good, as `Variant.id` is for good: `SharedGameTests` has a link written out to say so.
internal class SharedMoves(variant: Variant) {
  private val cells: Int = variant.board.cellCount
  private val kinds: List<PieceKind.ID> = variant.pieces.map { it.id }

  /// One more than the largest number a move can be.
  private val limit: Int = cells * cells * (kinds.size + 1)

  /// How many digits a move takes.
  val width: Int

  init {
    var width = 1
    var reach = digits.length
    while (reach < limit) {
      width += 1
      reach *= digits.length
    }
    this.width = width
  }

  /// The moves must be on the variant's board, and promote only to its pieces (`SharedGame.checked`).
  fun text(`for`: List<Move>): String {
    val moves = `for`
    val text = StringBuilder(moves.size * width)
    for (move in moves) {
      val promotion = move.promotion?.let { kinds.indexOf(it) + 1 } ?: 0
      var number = (move.from.index * cells + move.to.index) * (kinds.size + 1) + promotion
      val written = CharArray(width) { digits[0] }
      for (place in width - 1 downTo 0) {
        written[place] = digits[number % digits.length]
        number /= digits.length
      }
      text.append(written)
    }
    return text.toString()
  }

  fun moves(from: String): List<Move> {
    val text = from
    val characters = text.toByteArray(Charsets.UTF_8)
    if (characters.size % width != 0) throw FormatError.unreadableMove(text.takeLast(width))
    val moves = ArrayList<Move>(characters.size / width)
    for (start in characters.indices step width) {
      var number = 0
      for (place in start until start + width) {
        val value = value(of = characters[place].toInt() and 0xFF)
          ?: throw FormatError.unreadableMove(String(characters, start, width, Charsets.UTF_8))
        number = number * digits.length + value
      }
      if (number >= limit) throw FormatError.unreadableMove(String(characters, start, width, Charsets.UTF_8))
      val promotion = number % (kinds.size + 1)
      val tiles = number / (kinds.size + 1)
      moves.add(
        Move(
          from = Cell(index = tiles / cells), to = Cell(index = tiles % cells),
          promotion = if (promotion == 0) null else kinds[promotion - 1]))
    }
    return moves
  }

  companion object {
    private const val digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

    /// A letter or a digit: all a move is written with, and all a player's id may hold.
    fun isDigit(character: Int): Boolean = value(of = character) != null

    private fun value(of: Int): Int? = when (of) {
      in '0'.code..'9'.code -> of - '0'.code
      in 'A'.code..'Z'.code -> of - 'A'.code + 10
      in 'a'.code..'z'.code -> of - 'a'.code + 36
      else -> null
    }
  }
}
