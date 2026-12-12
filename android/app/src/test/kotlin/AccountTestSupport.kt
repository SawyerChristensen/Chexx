package com.owlorchard.hexchess

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences

/// A `UserDefaults` of a test's own, as the Swift's tests have (`UserDefaults(suiteName:)`): kept
/// in memory, since a test on this Mac's JVM has no phone to keep it. `Platform.context` is a
/// stand-in only for as long as it takes to make one, and is as it was after.
object TestDefaults {
  /// A suite, emptied first: the Swift's `removePersistentDomain(forName:)` and `UserDefaults(suiteName:)`.
  fun fresh(suiteName: String): UserDefaults {
    val field = Platform::class.java.getDeclaredField("context").apply { isAccessible = true }
    val before = field.get(null)
    field.set(null, MemoryContext)
    try {
      MemoryContext.tables.remove(suiteName)
      // Asked once, so that it has its table before the stand-in goes.
      return UserDefaults.suite(suiteName).also { it.has(forKey = "") }
    } finally {
      field.set(null, before)
    }
  }
}

private object MemoryContext : ContextWrapper(null) {
  val tables = HashMap<String, MemoryPreferences>()

  override fun getApplicationContext(): Context = this
  override fun getSharedPreferences(name: String, mode: Int): SharedPreferences = tables.getOrPut(name) { MemoryPreferences() }
}

private class MemoryPreferences : SharedPreferences {
  private val values = HashMap<String, Any?>()

  override fun getAll(): MutableMap<String, *> = synchronized(values) { HashMap(values) }
  override fun getString(key: String, defValue: String?): String? = synchronized(values) { values[key] as? String ?: defValue }
  @Suppress("UNCHECKED_CAST")
  override fun getStringSet(key: String, defValues: MutableSet<String>?): MutableSet<String>? =
    synchronized(values) { values[key] as? MutableSet<String> ?: defValues }
  override fun getInt(key: String, defValue: Int): Int = synchronized(values) { values[key] as? Int ?: defValue }
  override fun getLong(key: String, defValue: Long): Long = synchronized(values) { values[key] as? Long ?: defValue }
  override fun getFloat(key: String, defValue: Float): Float = synchronized(values) { values[key] as? Float ?: defValue }
  override fun getBoolean(key: String, defValue: Boolean): Boolean = synchronized(values) { values[key] as? Boolean ?: defValue }
  override fun contains(key: String): Boolean = synchronized(values) { values.containsKey(key) }
  override fun edit(): SharedPreferences.Editor = Edit()
  override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
  override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

  private inner class Edit : SharedPreferences.Editor {
    private val changes = ArrayList<(HashMap<String, Any?>) -> Unit>()

    private fun put(key: String, value: Any?): SharedPreferences.Editor {
      changes.add { if (value == null) it.remove(key) else it[key] = value }
      return this
    }

    override fun putString(key: String, value: String?) = put(key, value)
    override fun putStringSet(key: String, values: MutableSet<String>?) = put(key, values?.toMutableSet())
    override fun putInt(key: String, value: Int) = put(key, value)
    override fun putLong(key: String, value: Long) = put(key, value)
    override fun putFloat(key: String, value: Float) = put(key, value)
    override fun putBoolean(key: String, value: Boolean) = put(key, value)
    override fun remove(key: String) = put(key, null)
    override fun clear(): SharedPreferences.Editor {
      changes.add { it.clear() }
      return this
    }

    override fun commit(): Boolean {
      synchronized(values) { for (change in changes) change(values) }
      changes.clear()
      return true
    }

    override fun apply() {
      commit()
    }
  }
}
