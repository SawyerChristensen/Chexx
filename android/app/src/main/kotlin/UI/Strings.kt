package com.owlorchard.hexchess

/// In the player's language. A new piece needs a string called `piece_` and its name.
val PieceKind.localizedName: String get() = packageString("piece_$name")

val Side.localizedName: String get() = packageString(name)

/// In the player's language. A new variant needs a string called `variant_` and its id.
val Variant.localizedName: String get() = packageString("variant_${id.rawValue}")

/// The winner as the app's string catalog names a side, or nil for a draw, by the scoring of
/// `variant`.
fun Outcome.winnerName(`in`: Variant): String? =
  `in`.winner(of = this)?.let { if (it == Side.white) "white" else "black" }

/// How the game ended, as the app's string catalog names it.
val Outcome.methodName: String
  get() = when (this) {
    is Outcome.checkmate -> "Checkmate"
    is Outcome.stalemate -> "Stalemate"
    Outcome.quietMoveLimit -> "Fifty-Move Rule"
    Outcome.repetition -> "Threefold Repetition"
    is Outcome.resignation -> "Resignation"
    Outcome.agreement -> "Agreement"
  }

/// How the game ended, in the player's language, as it stands alone beside "You won" or "You
/// lost": "Checkmate", "Resignation". The app's own catalogue words `methodName` to fit inside
/// "White wins by …!", which in many languages is another form.
val Outcome.localizedEnding: String get() = packageString(methodName)

/// From the package's own strings (`HexChessKit/UI/Resources/Localizable.xcstrings`).
/// ANDROID: the app's catalog and the package's are read as one table (`AppleStrings`), the app's
/// first; a key both hold would take the app's wording.
fun packageString(key: String): String = L(key)

/// Korean writes a particle one way after a word that ends in a consonant and another after one
/// that ends in a vowel: 비숍이 but 나이트가, 룩을 but 나이트를, f10으로 but h8로. A string that has a
/// word put into it can only write both, "이(가)", "을(를)", "(으)로", which reads as a machine's;
/// this keeps the one the word before it takes. A pair after something it cannot read stays as
/// written, and other languages have no such pairs.
object KoreanParticles {
  private enum class Ending {
    vowel, consonant,

    /// ㄹ, a consonant before 이 and 을 but a vowel before 로.
    rieul,
  }

  private class Pair(val written: String, val afterConsonant: String, val afterVowel: String)

  /// Each pair as a translator writes it, and the particle after a consonant and after a vowel.
  private val pairs = listOf(
    Pair("이(가)", "이", "가"), Pair("가(이)", "이", "가"),
    Pair("을(를)", "을", "를"), Pair("를(을)", "을", "를"),
    Pair("은(는)", "은", "는"), Pair("는(은)", "은", "는"),
    Pair("과(와)", "과", "와"), Pair("와(과)", "과", "와"),
    Pair("(으)로", "으로", "로"),
  )

  /// The digits as Korean reads a tile's number: 일, 이, 삼, 사, 오, 육, 칠, 팔, 구, and a 0 is
  /// the end of 십.
  private val digits = listOf(
    Ending.consonant, Ending.rieul, Ending.vowel, Ending.consonant, Ending.vowel,
    Ending.vowel, Ending.consonant, Ending.rieul, Ending.rieul, Ending.vowel,
  )

  fun resolved(text: String): String {
    if (!text.contains("(")) return text
    val out = StringBuilder()
    var index = 0
    next@ while (index < text.length) {
      for (pair in pairs) {
        if (!text.startsWith(pair.written, index)) continue
        val ending = out.lastOrNull()?.let { ending(of = it) } ?: break
        val consonant = if (pair.written == "(으)로") ending == Ending.consonant else ending != Ending.vowel
        out.append(if (consonant) pair.afterConsonant else pair.afterVowel)
        index += pair.written.length
        continue@next
      }
      out.append(text[index])
      index += 1
    }
    return out.toString()
  }

  private fun ending(of: Char): Ending? = when (val value = of.code) {
    in 0xAC00..0xD7A3 -> {
      // A syllable's final consonant, if any, is its offset from 가 modulo 28; ㄹ is 8.
      when ((value - 0xAC00) % 28) {
        0 -> Ending.vowel
        8 -> Ending.rieul
        else -> Ending.consonant
      }
    }
    in 0x30..0x39 -> digits[value - 0x30]
    else -> null
  }
}
