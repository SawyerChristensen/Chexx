package com.owlorchard.hexchess

import java.util.Locale

/// The app's words in the player's language: `String(localized:)` and a SwiftUI `Text`'s key.
///
///     String(localized: "Quick Play")                 L("Quick Play")
///     Text("\(count) Players Online")                 L("%lld Players Online", count)
///     String(localized: "\(name) raises to \(sum)")   L("%@ raises to %@", name, sum)
///
/// The key is the English, written as the string catalog has it: each `\(…)` is `%lld` for a whole
/// number, `%@` for anything else, and `%f`-style specifiers as the Swift gave them. The catalogs
/// are the iOS app's own, read at build time (tools/import_apple_resources.py) — nothing is
/// translated twice. Where no table is installed (a unit test), the English is what comes back.
fun L(key: String, vararg args: Any?): String = Localization.resolver?.invoke(key, args) ?: AppleFormat.format(key, args, Locale.US)

object Localization {
  /// Installed by the app at launch (`AppleStrings`).
  @Volatile
  var resolver: ((key: String, args: Array<out Any?>) -> String)? = null
}

/// Apple's format strings, filled in the way `String.localizedStringWithFormat` fills them.
object AppleFormat {
  private val specifier = Regex("""%(\d+\$)?([-+ 0#]*)(\d+)?(\.\d+)?(ll|l|h|q|z)?([@dDiuUxXofeEgGcCsS%])""")

  fun format(template: String, args: Array<out Any?>, locale: Locale): String {
    if (!template.contains('%')) return template
    var next = 0
    return specifier.replace(template) { match ->
      val (position, flags, width, precision, _, kind) = match.destructured
      if (kind == "%") return@replace "%"
      val index = if (position.isNotEmpty()) position.dropLast(1).toInt() - 1 else next++
      val value = args.getOrNull(index)
      try {
        when (kind) {
          // Whole numbers come out grouped, as a localized format does on iOS: "12,500".
          "d", "D", "i", "u", "U" -> String.format(locale, "%$flags,${width}d", (value as? Number)?.toLong() ?: value.toString().toLongOrNull() ?: 0L)
          "x", "X", "o" -> String.format(locale, "%$flags$width$kind", (value as? Number)?.toLong() ?: 0L)
          "f", "e", "E", "g", "G" -> String.format(locale, "%$flags$width$precision$kind", (value as? Number)?.toDouble() ?: 0.0)
          "c", "C" -> value?.toString() ?: ""
          else -> if (width.isEmpty()) value?.toString() ?: "" else String.format(locale, "%$flags${width}s", value?.toString() ?: "")
        }
      } catch (_: Exception) {
        value?.toString() ?: ""
      }
    }
  }
}
