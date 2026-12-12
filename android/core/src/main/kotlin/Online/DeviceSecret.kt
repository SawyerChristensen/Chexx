package com.owlorchard.hexchess

import java.security.SecureRandom
import java.util.Base64

/// Where this device's secret is kept: on an iPhone the keychain, on Android whatever the app
/// gives (`:app` writes the keeper; `:core` has no Android in it). It must outlive an update of
/// the app and stay on this device: a phone that is not this one is another device, and finds its
/// player through Play Games.
interface DeviceSecretStore {
  /// The secret kept, or null if none has been. Throws if the store cannot be read just now:
  /// nothing is made then, since a new secret would be a new guest.
  fun read(): String?

  /// Keeps `secret` in place of whatever was there.
  fun write(secret: String)
}

/// This device's way into its account (`docs/CLOUDFLARE_PLAN.md` §3.1): 32 random bytes, made the
/// first time they are asked for and kept in a `DeviceSecretStore`. The server keeps only a hash.
/// Every account signed in on this device holds it, so it alone signs the app in again when a
/// session runs out.
class DeviceSecret(
  /// The secret, made now if there is none.
  val current: () -> String,
  /// A new secret in place of the old: the device is a stranger to its account from now on.
  val renew: () -> String,
) {
  companion object {
    // ANDROID: `DeviceSecret.keychain` in the Swift. The keeper is the app's, so it is handed in.
    /// The secret kept in `store`.
    fun kept(store: DeviceSecretStore): DeviceSecret {
      val lock = Any()
      return DeviceSecret(
        current = { synchronized(lock) { store.read() ?: random().also(store::write) } },
        renew = { synchronized(lock) { random().also(store::write) } },
      )
    }

    /// Kept in memory only: for tests.
    fun inMemory(initial: String = random()): DeviceSecret {
      var value = initial
      return DeviceSecret(current = { value }, renew = {
        value = random()
        value
      })
    }

    /// 32 random bytes, base64url without padding: 43 characters, as the server expects.
    fun random(): String {
      val bytes = ByteArray(32).also(SecureRandom()::nextBytes)
      return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
    }
  }
}
