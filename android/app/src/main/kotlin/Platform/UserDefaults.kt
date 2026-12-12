package com.owlorchard.hexchess

import android.content.SharedPreferences
import android.util.Base64

/// `UserDefaults`, over the app's preferences, under the keys the iOS app keeps things under.
///
///     UserDefaults.standard.set(value, forKey: "selectedLeague")    UserDefaults.standard.set(value, forKey = "selectedLeague")
///     UserDefaults.standard.string(forKey: "selectedLeague")        UserDefaults.standard.string(forKey = "selectedLeague")
///
/// As on iOS, a number or a flag that was never set reads as 0 or false; `object(forKey:)` is nil.
class UserDefaults private constructor(private val name: String) {
  private val preferences: SharedPreferences by lazy { Platform.context.getSharedPreferences(name, 0) }

  /// Everything kept, or nothing where the system hands back no table at all (a `@Preview`'s does).
  private val all: Map<String, *> get() = preferences.all ?: emptyMap<String, Any?>()

  fun set(value: Any?, forKey: String) {
    val edit = preferences.edit()
    when (value) {
      null -> edit.remove(forKey)
      is String -> edit.putString(forKey, value)
      is Boolean -> edit.putBoolean(forKey, value)
      is Int -> edit.putLong(forKey, value.toLong())
      is Long -> edit.putLong(forKey, value)
      is Float -> edit.putString(forKey, doublePrefix + value.toDouble())
      is Double -> edit.putString(forKey, doublePrefix + value)
      is ByteArray -> edit.putString(forKey, dataPrefix + Base64.encodeToString(value, Base64.NO_WRAP))
      is Collection<*> -> edit.putStringSet(forKey, value.map { it.toString() }.toSet()).putString(forKey + orderSuffix, value.joinToString(separator) { it.toString() })
      else -> edit.putString(forKey, value.toString())
    }
    edit.apply()
  }

  fun removeObject(forKey: String) {
    preferences.edit().remove(forKey).remove(forKey + orderSuffix).apply()
  }

  fun `object`(forKey: String): Any? = all[forKey]

  fun has(forKey: String): Boolean = preferences.contains(forKey)

  fun string(forKey: String): String? = (all[forKey] as? String)?.takeUnless { it.startsWith(dataPrefix) || it.startsWith(doublePrefix) }

  fun integer(forKey: String): Int = when (val value = all[forKey]) {
    is Long -> value.toInt()
    is Int -> value
    is Boolean -> if (value) 1 else 0
    is String -> (if (value.startsWith(doublePrefix)) value.removePrefix(doublePrefix).toDoubleOrNull()?.toInt() else value.toIntOrNull()) ?: 0
    else -> 0
  }

  fun long(forKey: String): Long = when (val value = all[forKey]) {
    is Long -> value
    is Int -> value.toLong()
    is String -> (if (value.startsWith(doublePrefix)) value.removePrefix(doublePrefix).toDoubleOrNull()?.toLong() else value.toLongOrNull()) ?: 0
    else -> 0
  }

  fun double(forKey: String): Double = when (val value = all[forKey]) {
    is Long -> value.toDouble()
    is Int -> value.toDouble()
    is String -> value.removePrefix(doublePrefix).toDoubleOrNull() ?: 0.0
    else -> 0.0
  }

  fun bool(forKey: String): Boolean = when (val value = all[forKey]) {
    is Boolean -> value
    is Long -> value != 0L
    is String -> value == "true" || value == "1" || value == "YES"
    else -> false
  }

  fun data(forKey: String): ByteArray? =
    (all[forKey] as? String)?.takeIf { it.startsWith(dataPrefix) }?.let { Base64.decode(it.removePrefix(dataPrefix), Base64.NO_WRAP) }

  fun stringArray(forKey: String): List<String>? {
    if (!preferences.contains(forKey + orderSuffix)) return null
    val joined = preferences.getString(forKey + orderSuffix, "") ?: ""
    return if (joined.isEmpty()) emptyList() else joined.split(separator)
  }

  companion object {
    val standard = UserDefaults("UserDefaults")

    /// An app group's defaults, on iOS shared with the Messages extension. Here, the app's own,
    /// kept apart under the group's name.
    fun suite(suiteName: String) = UserDefaults(suiteName)

    private const val doublePrefix = "\u0001d:"
    private const val dataPrefix = "\u0001b:"
    private const val orderSuffix = "\u0001order"
    private const val separator = "\u0002"
  }
}
