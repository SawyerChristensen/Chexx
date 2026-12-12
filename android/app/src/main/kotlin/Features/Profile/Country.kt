package com.owlorchard.hexchess

import java.util.Locale
import kotlinx.serialization.json.Json

/// A country a player can represent, by its ISO region code.
data class Country(
  val code: String, // "US", "DE", "FR"
) {
  val emoji: String get() = flagEmoji(forCode = code) ?: ""

  /// Its name in the player's language, from the system: none is translated here.
  val localizedName: String
    get() = Locale("", code).getDisplayCountry(Locale.getDefault()).ifEmpty { code }

  companion object {
    /// What a player who chose to show no flag has: "ZZ", which ISO gives no country, and which the
    /// server keeps like any other code. An empty code is a player who has not chosen, and who is
    /// given the device's.
    val noFlag = Country(code = "ZZ")

    /// Reads `Countries.json` as the iOS app's bundle has it: here an asset, `apple/files/Countries.json`,
    /// copied in at build time (`tools/import_apple_resources.py`). A unit test, which has no
    /// assets, reads the iOS project's own file instead.
    var read: () -> String = {
      Platform.context.assets.open("apple/files/Countries.json").bufferedReader().use { it.readText() }
    }

    private var loaded: List<Country>? = null

    /// Every country in the picker, from `Countries.json` beside the Swift file, read once. A
    /// country is added there by its code alone: its flag and its name in every language come from
    /// the code.
    val all: List<Country>
      get() {
        loaded?.let { return it }
        val codes = try {
          Json.decodeFromString<List<String>>(read())
        } catch (_: Exception) {
          // Countries.json is missing from the app (or this is a `@Preview`, with no assets).
          return emptyList()
        }
        return codes.map { Country(code = it) }.also { loaded = it }
      }

    /// In the order the picker lists them: by name, in the player's language.
    val sortedByName: List<Country> get() = all.sortedBy { it.localizedName }

    fun withCode(code: String): Country? = all.firstOrNull { it.code == code }

    /// The country in the device's Region setting, if the picker lists it: what a player represents
    /// until they choose. A setting anyone may read, with no permission, and nothing to do with
    /// where the device is.
    fun ofDevice(locale: Locale = Locale.getDefault()): Country? =
      locale.country.takeIf { it.isNotEmpty() }?.let { withCode(it) }

    /// A player's name as everyone else sees it: "Sam 🇳🇿", their name, a space and their flag, or
    /// the name alone where there is no flag. One string, so the flag is the name's size wherever
    /// it is shown, is cut short with it, and goes wherever the name goes: over Bluetooth, where
    /// nothing else carries it, and in a game's link. Put together once, where the name is read
    /// from the account or the server (Sawyer, December 2026: the flag was a view of its own
    /// beside the name, a size smaller, and a game nearby had none).
    fun name(name: String, withFlagOf: String): String {
      val flag = flagEmoji(forCode = withFlagOf) ?: return name
      return "$name $flag"
    }

    /// A name and the flag taken off its end, if it had one: what `split` answers (the Swift's
    /// tuple).
    data class Split(val name: String, val flag: String?)

    /// `name(_:withFlagOf:)` taken apart again: "Sam 🇳🇿" is "Sam" and "🇳🇿", and a name that does
    /// not end in a space and a flag is itself, with none. For the game-over card, which names the
    /// winner without the flag and puts it on the player's picture, not after the name (Sawyer,
    /// December 2026: the flag was there three times over, and the names minuscule).
    fun split(name: String): Split {
      // A flag is two regional indicators, each two UTF-16 units; before it a space, and before
      // that something of a name.
      val isIndicator = { scalar: Int -> scalar in 0x1F1E6..0x1F1FF }
      if (name.length < 6) return Split(name, null)
      val second = name.codePointBefore(name.length)
      val first = name.codePointBefore(name.length - 2)
      val flagStart = name.length - 4
      if (!isIndicator(second) || !isIndicator(first) || name[flagStart - 1] != ' ') return Split(name, null)
      // A third indicator before the space would pair with it differently on an iPhone; none does
      // in a name the app puts together.
      return Split(name.substring(0, flagStart - 1), name.substring(flagStart))
    }

    /// An ISO region code's flag (e.g. "US"), without needing the whole list. Nil where there is
    /// none to draw: no code, or `noFlag`'s.
    fun flagEmoji(forCode: String): String? {
      if (forCode.isEmpty() || forCode == noFlag.code) return null
      val base = 127397
      val emoji = StringBuilder()
      for (scalar in forCode.uppercase().codePoints().toArray()) {
        val flagScalar = base + scalar
        if (Character.isValidCodePoint(flagScalar)) emoji.appendCodePoint(flagScalar)
      }
      return emoji.toString()
    }
  }
}
