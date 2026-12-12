package com.owlorchard.hexchess

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

// The account requests and answers as the server writes them (`docs/CLOUDFLARE_PLAN.md` §4.1;
// `Backend/cloudflare/src/accounts/routes.ts`). `Tests/Support/Wire` holds an example of each,
// which the iPhone's tests, these and the server's all read.
//
// Read and written with `HexChessAPI.json`: a key the server leaves out and one it sends as null
// are the same, and a null of ours is left out, as Swift's `Codable` has them.

/// `POST /v1/session`.
@Serializable
data class SessionRequest(
  val proof: WireProof,
  val device: Device,
  /// The 1.x Firebase sign-in, an iPhone's alone: Android never sends one.
  val legacy: Legacy? = null,
) {
  @Serializable
  data class Device(
    /// 43 characters, base64url.
    val secret: String,
  )

  @Serializable
  data class Legacy(val firebaseIdToken: String)
}

/// `POST /v1/me/identities`.
@Serializable
data class LinkRequest(val proof: WireProof)

/// A proof as the server reads it: `{kind: "playgames", serverAuthCode}`
/// (`Backend/cloudflare/src/auth/proofs.ts`).
@Serializable(with = WireProofSerializer::class)
data class WireProof(val proof: SignInProof) {
  internal fun json(): JsonObject = buildJsonObject {
    when (proof) {
      SignInProof.device -> put("kind", "device")
      is SignInProof.gameCenter -> {
        put("kind", "gamecenter")
        put("publicKeyURL", proof.proof.publicKeyURL)
        put("signature", proof.proof.signature)
        put("salt", proof.proof.salt)
        put("timestamp", proof.proof.timestamp)
        put("teamPlayerID", proof.proof.teamPlayerID)
        put("bundleID", proof.proof.bundleID)
        put("displayName", proof.proof.displayName)
      }
      is SignInProof.apple -> {
        put("kind", "apple")
        put("identityToken", proof.identityToken)
        put("nonce", proof.nonce)
      }
      is SignInProof.google -> {
        put("kind", "google")
        put("idToken", proof.idToken)
      }
      is SignInProof.playGames -> {
        put("kind", "playgames")
        put("serverAuthCode", proof.serverAuthCode)
      }
      is SignInProof.dev -> {
        put("kind", "dev")
        put("name", proof.name)
      }
    }
  }
}

internal object WireProofSerializer : KSerializer<WireProof> {
  override val descriptor: SerialDescriptor = JsonObject.serializer().descriptor

  override fun serialize(encoder: Encoder, value: WireProof) {
    (encoder as JsonEncoder).encodeJsonElement(value.json())
  }

  override fun deserialize(decoder: Decoder): WireProof = error("A proof is only ever sent.")
}

/// `POST /v1/session`'s answer.
@Serializable
data class SignInAnswer(
  val token: String,
  /// Milliseconds since 1970.
  val expires: Double,
  val player: ServerPlayer,
  val happened: SignInHappening,
  val legacy: LegacyClaim? = null,
) {
  /// Seconds since 1970.
  val expiry: Double get() = expires / 1000
}

/// `POST /v1/me/identities`'s answer: a token only when the account signed in is another now.
@Serializable
data class LinkAnswer(
  val player: ServerPlayer,
  val happened: SignInHappening,
  val token: String? = null,
  val expires: Double? = null,
) {
  /// Seconds since 1970.
  val expiry: Double? get() = expires?.let { it / 1000 }
}

/// `{version}`, for a photo put up.
@Serializable
data class AvatarAnswer(val version: String)

/// `POST /v1/me/achievements`'s answer: everything the server keeps now.
@Serializable
data class AchievementsAnswer(
  val achievements: Map<String, Boolean>,
  val progress: AchievementProgress,
)

/// `PATCH /v1/me`.
@Serializable
data class ProfileChange(
  val name: String?,
  val country: String?,
)

/// `PUT /v1/me/devices/<token>`.
@Serializable
data class DeviceRequest(
  /// `fcm` from Android, whose push token is Firebase Cloud Messaging's; `apns` from an iPhone.
  val kind: String,
  /// An iPhone build run from Xcode, whose token only APNs' sandbox knows. FCM has no sandbox:
  /// false from Android.
  val sandbox: Boolean,
  val turns: Boolean,
) {
  companion object {
    /// What Android's push tokens are.
    const val fcm = "fcm"

    // ANDROID: true for a Debug build in the Swift, whose tokens are APNs' sandbox's. An FCM token
    // is the same in every build.
    const val isSandbox = false
  }
}

/// A player as the server writes one: `{id, name, country, elo, guest, avatar, photoURL,
/// achievements, progress, identities, created}`.
@Serializable
private data class WirePlayer(
  val id: String,
  val name: String? = null,
  val country: String? = null,
  val elo: Int? = null,
  val guest: Boolean? = null,
  val avatar: String? = null,
  val photoURL: String? = null,
  val achievements: Map<String, Boolean>? = null,
  val progress: AchievementProgress? = null,
  val identities: List<String>? = null,
  /// Milliseconds since 1970.
  val created: Double? = null,
)

internal object ServerPlayerSerializer : KSerializer<ServerPlayer> {
  override val descriptor: SerialDescriptor = WirePlayer.serializer().descriptor

  override fun deserialize(decoder: Decoder): ServerPlayer {
    val wire = decoder.decodeSerializableValue(WirePlayer.serializer())
    val guest = wire.guest ?: false
    return ServerPlayer(
      id = wire.id,
      name = wire.name ?: "",
      country = wire.country ?: "",
      // A guest's `elo` is the server's starting figure, which counts for nothing.
      elo = if (guest) null else wire.elo,
      providers = wire.identities?.mapNotNull(AccountProvider::fromRaw)?.toSet() ?: emptySet(),
      avatar = wire.avatar,
      photoURL = wire.photoURL?.takeIf { it.isNotEmpty() },
      achievements = wire.achievements ?: emptyMap(),
      progress = wire.progress ?: AchievementProgress(),
      created = wire.created?.let { it / 1000 },
    )
  }

  /// The app never sends a player; written as the server writes one, for a test that wants it.
  override fun serialize(encoder: Encoder, value: ServerPlayer) {
    encoder.encodeSerializableValue(
      WirePlayer.serializer(),
      WirePlayer(
        id = value.id, name = value.name, country = value.country, elo = value.elo, guest = value.isGuest,
        avatar = value.avatar, photoURL = value.photoURL, achievements = value.achievements,
        progress = value.progress, identities = value.providers.map { it.rawValue },
        created = value.created?.let { it * 1000 },
      ),
    )
  }
}
