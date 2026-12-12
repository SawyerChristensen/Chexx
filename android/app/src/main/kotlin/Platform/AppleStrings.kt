package com.owlorchard.hexchess

import android.content.Context
import android.icu.text.PluralRules
import android.icu.util.ULocale
import java.util.Locale
import org.json.JSONObject

/// The iOS app's string catalogs, as the build wrote them out (assets/apple/strings), read for the
/// language the phone is in: what `L` looks its keys up in.
///
/// An entry is one of three things, as an `.xcstrings` file has them: a string; a plural, chosen by
/// the number that goes into it; or a string with plurals substituted into it by name (`%#@count@`),
/// each chosen by one of the arguments.
///
/// ANDROID: a few of the app's words are Android's own (assets/android-strings.json, a key to its
/// wording in each language): what the catalogs lack ("Share", where to sign in to Play Games),
/// and what they word for an iPhone ("Turn it on in Control Center", which here names Quick
/// Settings). Those are read first, by the catalog's key, so a view asks as the Swift does.
object AppleStrings {
  private var context: Context? = null
  private var loaded: Table? = null
  private var own: Map<String, JSONObject>? = null

  private class Table(val locale: Locale, val language: String, val entries: Map<String, Any>, val fallback: Map<String, Any>, val plurals: PluralRules)

  fun install(context: Context) {
    this.context = context.applicationContext
    Localization.resolver = { key, args -> string(key, args) }
  }

  /// The catalog's language the app is showing: "de", "pt-BR", "zh-Hans".
  val language: String get() = table()?.language ?: "en"

  /// The locale numbers and dates are written in: the phone's own.
  val locale: Locale get() = table()?.locale ?: Locale.getDefault()

  /// Whether that language reads right to left.
  val isRightToLeft: Boolean get() = language == "ar" || language == "he"

  private fun table(): Table? {
    val context = context ?: return null
    val locale = context.resources.configuration.locales[0]
    loaded?.let { if (it.locale == locale) return it }
    synchronized(this) {
      loaded?.let { if (it.locale == locale) return it }
      val available = try {
        val names = org.json.JSONArray(read(context, "languages.json") ?: "[]")
        (0 until names.length()).map { names.getString(it) }.toSet()
      } catch (_: Exception) {
        emptySet()
      }
      val language = candidates(locale).firstOrNull { it in available } ?: "en"
      // A regional catalog only holds what differs: de-CH falls back on de.
      val base = language.substringBefore('-')
      val table = Table(
        locale, language, load(context, language),
        if (base != language && base in available) load(context, base) else emptyMap(),
        PluralRules.forLocale(ULocale.forLocale(locale)),
      )
      loaded = table
      return table
    }
  }

  /// The catalog languages a phone's locale could be shown in, best first.
  private fun candidates(locale: Locale): List<String> {
    val language = when (locale.language) {
      "iw" -> "he"
      "in" -> "id"
      "no" -> "nb"
      else -> locale.language
    }
    val region = locale.country
    val list = mutableListOf<String>()
    when (language) {
      "zh" -> {
        val traditional = locale.script == "Hant" || (locale.script.isEmpty() && region in setOf("TW", "HK", "MO"))
        list += if (traditional) "zh-Hant" else "zh-Hans"
      }
      "pt" -> list += if (region == "BR" || region.isEmpty()) "pt-BR" else "pt-PT"
      else -> {
        if (region.isNotEmpty()) list += "$language-$region"
        list += language
      }
    }
    return list
  }

  private fun read(context: Context, name: String): String? = try {
    context.assets.open("apple/strings/$name").bufferedReader().use { it.readText() }
  } catch (_: Exception) {
    null
  }

  private fun load(context: Context, language: String): Map<String, Any> {
    val text = read(context, "$language.json") ?: return emptyMap()
    val json = JSONObject(text)
    val entries = HashMap<String, Any>(json.length() * 2)
    for (key in json.keys()) entries[key] = json.get(key)
    return entries
  }

  /// Android's own wording of `key` in `language`, else in its base language ("pt" for "pt-BR"),
  /// else in English; nil for a key the catalogs word well enough.
  private fun own(key: String, language: String): String? {
    val context = context ?: return null
    val table = own ?: synchronized(this) {
      own ?: try {
        val json = JSONObject(context.assets.open("android-strings.json").bufferedReader().use { it.readText() })
        json.keys().asSequence().associateWith { json.getJSONObject(it) }
      } catch (_: Exception) {
        emptyMap()
      }.also { own = it }
    }
    val wordings = table[key] ?: return null
    for (name in listOf(language, language.substringBefore('-'), "en")) {
      val wording = wordings.optString(name, "")
      if (wording.isNotEmpty()) return wording
    }
    return null
  }

  fun string(key: String, args: Array<out Any?>): String {
    val table = table() ?: return AppleFormat.format(key, args, Locale.US)
    val entry = own(key, table.language) ?: table.entries[key] ?: table.fallback[key]
    val template = when (entry) {
      null -> key
      is String -> entry
      is JSONObject -> template(entry, args, table.plurals) ?: key
      else -> key
    }
    return AppleFormat.format(template, args, table.locale)
  }

  private fun template(entry: JSONObject, args: Array<out Any?>, rules: PluralRules): String? {
    var template = entry.optJSONObject("p")?.let { forms ->
      // A plural on its own goes by the first number among the arguments.
      choose(forms, args.firstOrNull { it is Number } as? Number, rules)
    } ?: entry.optString("v").ifEmpty { null } ?: return null
    val substitutions = entry.optJSONObject("s") ?: return template
    for (name in substitutions.keys()) {
      val substitution = substitutions.getJSONObject(name)
      val position = substitution.optInt("n", 1)
      val chosen = choose(substitution.getJSONObject("p"), args.getOrNull(position - 1) as? Number, rules) ?: continue
      val specifier = "%$position$" + substitution.optString("f", "lld")
      template = template!!.replace("%#@$name@", chosen.replace("%arg", specifier))
    }
    return template
  }

  private fun choose(forms: JSONObject, number: Number?, rules: PluralRules): String? {
    val category = number?.let { rules.select(it.toDouble()) } ?: "other"
    return forms.optString(category).ifEmpty { forms.optString("other").ifEmpty { null } }
  }
}
