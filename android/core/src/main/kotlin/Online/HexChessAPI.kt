package com.owlorchard.hexchess

import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.json.Json
import kotlinx.serialization.serializer
import okhttp3.Call
import okhttp3.Callback
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response

/// The one way the app reaches the Hex Chess server (`Backend/cloudflare`; the requests are in
/// `docs/CLOUDFLARE_PLAN.md` §4): JSON over HTTPS, and a socket for each open game and for Random
/// Match. `WorkerAccountBackend` and `WorkerServer` talk through it.
///
/// It holds the session token. A request made before there is one, or after it has run out, signs
/// in again with the device's secret first, with nothing on screen (§3.2): every account on a
/// device holds that device's secret.
///
/// Built once, by `AppComposition`, and only when the app is to reach a server: never under test,
/// unless a debug build is pointed at a server on the Mac with `-serverURL`. A request hands back
/// on the thread that asked (OkHttp does the waiting on its own); what `scope` runs, the device's
/// sign-in and a game's socket (`GameSocket`), runs on the main thread unless another is given.
class HexChessAPI(
  /// Such as `https://hexchess.owlorchard.com/v1` (`ServerAddress`).
  val base: String,
  private val urlSession: OkHttpClient = HexChessAPI.urlSession,
  // ANDROID: the keychain's by default in the Swift. The app hands in `DeviceSecret.kept(store)`.
  private val secret: DeviceSecret,
  /// `X-HexChess-Client`: the platform, the version and the build, so that the server can tell an
  /// app it no longer serves to update.
  private val client: String = HexChessAPI.client(),
  /// Where the work nobody waits for is done: the Swift's main actor.
  val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main),
) {
  private val lock = Any()
  private var session: Session? = null

  /// The device sign-in under way, which every request that needs one waits for.
  private var signingIn: Deferred<Result<Session>>? = null

  /// Counts sign-ins as they start, so that one which started earlier and finished later does not
  /// put back the account an explicit sign-in moved away from.
  private var signIns = 0

  private class Session(val token: String, val expires: Double, val player: String)

  /// Who the server knows this device as, once it has said.
  val playerID: String? get() = synchronized(lock) { session?.player }

  // MARK: - Signing in

  /// `POST /v1/session`: signs this device in with `proof`.
  // ANDROID: no `legacy`, the 1.x Firebase sign-in: there was no 1.x on Android.
  suspend fun signIn(proof: SignInProof): SignInAnswer {
    val number = synchronized(lock) { ++signIns }
    val body = SessionRequest(proof = WireProof(proof), device = SessionRequest.Device(secret = secret.current()))
    val answer = decode(SignInAnswer.serializer(), perform("POST", "session", encode(SessionRequest.serializer(), body), "application/json", signedIn = false))
    synchronized(lock) {
      if (number == signIns) session = Session(token = answer.token, expires = answer.expiry, player = answer.player.id)
    }
    return answer
  }

  /// `POST /v1/me/identities`: adds a way in to the account signed in. When it folds this account
  /// into another, the answer carries a token for that one, which is used from then on.
  suspend fun link(proof: SignInProof): LinkAnswer {
    val answer: LinkAnswer = send("POST", "me/identities", json = LinkRequest(proof = WireProof(proof)))
    val token = answer.token
    val expiry = answer.expiry
    if (token != null && expiry != null) {
      synchronized(lock) {
        signIns += 1
        session = Session(token = token, expires = expiry, player = answer.player.id)
      }
    }
    return answer
  }

  /// A new secret for this device, and no session: the device is a stranger to the account it
  /// was on, and signs in next as a new guest.
  fun forgetDevice() {
    secret.renew()
    synchronized(lock) {
      signIns += 1
      session = null
      signingIn?.cancel()
      signingIn = null
    }
  }

  // MARK: - Requests

  suspend inline fun <reified Answer> get(path: String): Answer = get(path, serializer<Answer>())

  /// Null for a 404.
  suspend inline fun <reified Answer : Any> find(path: String): Answer? = find(path, serializer<Answer>())

  /// Sends `json` and reads the answer; ask for `Unit` (`send<_, Unit>(…)`) where the answer says
  /// nothing worth reading.
  suspend inline fun <reified Body, reified Answer> send(method: String, path: String, json: Body): Answer {
    val answered = send(method, path, encode(serializer<Body>(), json), "application/json")
    return if (Unit is Answer) Unit as Answer else decode(serializer<Answer>(), answered)
  }

  suspend fun send(method: String, path: String, data: ByteArray? = null, contentType: String? = null): ByteArray =
    perform(method, path, data, contentType)

  suspend fun <Answer> get(path: String, answer: DeserializationStrategy<Answer>): Answer =
    decode(answer, perform("GET", path, null))

  suspend fun <Answer : Any> find(path: String, answer: DeserializationStrategy<Answer>): Answer? =
    try {
      get(path, answer)
    } catch (error: ServerError.refused) {
      if (error.status == 404) null else throw error
    }

  // MARK: - Sockets

  /// A socket to `path` (`games/<code>/socket`, `queue/socket`), opened, signed in as the device
  /// is.
  suspend fun socket(path: String): ServerSocket {
    val session = validSession()
    // OkHttp opens a socket at an http or https address: no turning it into ws or wss.
    val request = Request.Builder().url(url(path))
      .header("Authorization", "Bearer ${session.token}")
      .header("X-HexChess-Client", client)
      .build()
    return ServerSocket(urlSession, request)
  }

  /// A socket was turned away for want of a sign-in: the next one signs in afresh.
  fun sessionRefused() {
    synchronized(lock) { session = null }
  }

  // MARK: - Behind the requests

  /// Sends the request and hands back the answer's body. A 401 from a session that has run out
  /// signs in once more and tries again.
  private suspend fun perform(method: String, path: String, body: ByteArray?, contentType: String? = null, signedIn: Boolean = true): ByteArray {
    var triedAgain = false
    while (true) {
      val request = Request.Builder().url(url(path)).header("X-HexChess-Client", client)
      // OkHttp wants a body, if an empty one, for a POST, PUT or PATCH.
      val sent = body?.toRequestBody(contentType?.toMediaTypeOrNull())
        ?: if (method in setOf("POST", "PUT", "PATCH")) ByteArray(0).toRequestBody(null) else null
      request.method(method, sent)
      if (signedIn) request.header("Authorization", "Bearer ${validSession().token}")
      val (status, data) = try {
        urlSession.newCall(request.build()).answer()
      } catch (_: IOException) {
        throw ServerError.unreachable
      }
      if (status in 200..<300) return data
      val refusal = try { json.decodeFromString(Refusal.serializer(), data.decodeToString()).error } catch (_: Exception) { "" }
      if (status == 401 && signedIn && !triedAgain && refusal == "signIn") {
        synchronized(lock) { session = null }
        triedAgain = true
        continue
      }
      throw ServerError(status = status, error = refusal)
    }
  }

  /// The session, signed in again with the device's secret if there is none or it has run out.
  private suspend fun validSession(): Session {
    val task = synchronized(lock) {
      session?.let { if (it.expires - System.currentTimeMillis() / 1000.0 > 60) return it }
      signingIn ?: scope.async {
        // Caught here, so that a sign-in refused is the asker's to hear of and nobody else's.
        try {
          signIn(SignInProof.device)
          val session = synchronized(lock) { session } ?: throw ServerError.refused(status = 401, error = "signIn")
          Result.success(session)
        } catch (error: Exception) {
          if (error is CancellationException) throw error
          Result.failure(error)
        }
      }.also { signingIn = it }
    }
    try {
      return task.await().getOrThrow()
    } finally {
      synchronized(lock) { if (signingIn === task) signingIn = null }
    }
  }

  /// `path` under the base, with its query, as in `leaderboard?limit=100`.
  private fun url(path: String): HttpUrl {
    val parts = path.split("?", limit = 2)
    val address = base.toHttpUrl().newBuilder().addPathSegments(parts[0])
    if (parts.size == 2) address.encodedQuery(parts[1])
    return address.build()
  }

  /// Where a player's photo is: public, and never changed, since a new photo is a new version.
  fun avatarURL(of: String, version: String): String =
    base.toHttpUrl().newBuilder().addPathSegment("avatars").addPathSegment(of).addPathSegment(version).build().toString()

  @PublishedApi
  internal fun <Answer> decode(answer: DeserializationStrategy<Answer>, data: ByteArray): Answer =
    try {
      json.decodeFromString(answer, data.decodeToString())
    } catch (_: Exception) {
      // The server's answer could not be read.
      throw ServerError.unreachable
    }

  @PublishedApi
  internal fun <Body> encode(body: SerializationStrategy<Body>, value: Body): ByteArray =
    json.encodeToString(body, value).encodeToByteArray()

  // MARK: - Shared

  companion object {
    /// The server's JSON, read and written as Swift's `JSONDecoder` and `JSONEncoder` do with the
    /// app's types: a key this version does not know is passed over, a key left out and one sent
    /// as null are the same, and a null of the app's is left out.
    val json = Json {
      ignoreUnknownKeys = true
      explicitNulls = false
      encodeDefaults = true
      coerceInputValues = true
    }

    /// The Swift's names for it.
    val encoder: Json get() = json
    val decoder: Json get() = json

    /// Short timeouts: a player waits on these, and every one of them is tried again later.
    val urlSession: OkHttpClient by lazy {
      OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .writeTimeout(15, TimeUnit.SECONDS)
        .addInterceptor { chain -> chain.proceed(chain.request().newBuilder().header("Accept", "application/json").build()) }
        .build()
    }

    /// Such as `Android/2.0 (3)`: the app hands in its `BuildConfig.VERSION_NAME` and
    /// `VERSION_CODE`.
    fun client(version: String = "2.0", build: String = "0"): String = "Android/$version ($build)"
  }
}

/// The answer to a call, its status and its body, or an `IOException` where none came.
private suspend fun Call.answer(): Pair<Int, ByteArray> = suspendCancellableCoroutine { waiting ->
  waiting.invokeOnCancellation { cancel() }
  enqueue(object : Callback {
    override fun onFailure(call: Call, e: IOException) {
      if (waiting.isActive) waiting.resumeWithException(e)
    }

    override fun onResponse(call: Call, response: Response) {
      val answer = try {
        response.use { it.code to it.body.bytes() }
      } catch (error: IOException) {
        if (waiting.isActive) waiting.resumeWithException(error)
        return
      }
      if (waiting.isActive) waiting.resume(answer)
    }
  })
}

/// What the server said no with, or that it could not be reached.
sealed class ServerError : Exception() {
  /// No network, the server down, or an answer that could not be read.
  data object unreachable : ServerError()

  /// The server no longer serves this version of the app (HTTP 426).
  data object updateRequired : ServerError()

  /// The server's own refusal: the HTTP status, and its `error`.
  data class refused(val status: Int, val error: String) : ServerError()

  /// What the online pages say for it (`docs/CLOUDFLARE_PLAN.md` §4.3); null for a refusal, which
  /// the page explains in its own words.
  override val message: String?
    get() = when (this) {
      unreachable -> L("Online play isn't available right now. Try again later.")
      updateRequired -> L("Update Hex Chess to play online.")
      is refused -> null
    }

  companion object {
    /// The error for an answer of that status: `ServerError(status = 409, error = "refused")`.
    operator fun invoke(status: Int, error: String): ServerError = when {
      status == 426 -> updateRequired
      status >= 500 -> unreachable
      else -> refused(status = status, error = error)
    }
  }
}

/// The body of a refusal: `{error: "notFound"}`.
@Serializable
private data class Refusal(val error: String)
