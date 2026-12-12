@file:JvmName("DeviceSecretAndroid")

package com.owlorchard.hexchess

import android.content.Context

/// Where Android keeps this device's way into its account (`DeviceSecret`, in `:core`;
/// `docs/CLOUDFLARE_PLAN.md` §3.1): a preferences file of its own, `HexChess.device`, which an
/// update of the app keeps.
///
/// ANDROID: the iPhone keeps it in the keychain. Here the file is one of the few the app's backup
/// rules name (`res/xml/backup_rules.xml`, `data_extraction_rules.xml`), so that it reaches a new
/// phone with the rest of the player's own, and a guest there is the same guest.
class DeviceSecretPreferences(private val context: Context = Platform.context) : DeviceSecretStore {
  private val preferences get() = context.getSharedPreferences(file, Context.MODE_PRIVATE)

  /// Throws while the phone has not been unlocked since it started, when the file cannot be read:
  /// nothing is made then, since a new secret would be a new guest.
  override fun read(): String? = preferences.getString(key, null)?.takeIf { it.isNotEmpty() }

  /// Written before it is used: the server must never hear of a secret the phone then loses.
  override fun write(secret: String) {
    check(preferences.edit().putString(key, secret).commit()) { "The device's secret could not be kept." }
  }

  companion object {
    /// The file's name, which the backup rules spell out too (`HexChess.device.xml`).
    const val file = "HexChess.device"
    private const val key = "secret"
  }
}

/// The Swift's `DeviceSecret.keychain`: the secret this phone keeps.
val DeviceSecret.Companion.keychain: DeviceSecret get() = kept(store = DeviceSecretPreferences())
