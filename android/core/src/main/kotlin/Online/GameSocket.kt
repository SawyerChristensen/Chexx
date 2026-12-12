package com.owlorchard.hexchess

import kotlin.coroutines.coroutineContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/// One open game's socket (`GET /v1/games/<code>/socket`), kept open until cancelled.
///
/// The server sends the game as it stands first, and then each change (`GameFrame`). A socket that
/// drops, as one does when the app goes to the background or the network changes, is opened again,
/// sooner at first and then less often; the game it sends first mends whatever was missed. Every
/// 25 seconds it asks the server for a pong, and one that does not come within 10 means the
/// connection is gone though nobody said so (`keepAlive`).
///
/// It runs on `api.scope`, the main thread's unless the API was given another, and calls
/// `onChange` there.
class GameSocket(
  private val api: HexChessAPI,
  private val code: String,
  private val onChange: (OnlineGame) -> Unit,
) : OnlineWatch {
  private var game: OnlineGame? = null
  private var task: Job? = api.scope.launch { run() }

  override fun cancel() {
    task?.cancel()
    task = null
  }

  private suspend fun run() {
    var pause = 1_000L
    while (coroutineContext.isActive) {
      if (listen()) pause = 1_000L
      coroutineContext.ensureActive()
      // Gone, or never this player's: nothing more will come.
      if (lastEnding == Ending.stop) return
      delay(pause)
      pause = minOf(pause * 2, 30_000L)
    }
  }

  private enum class Ending { tryAgain, stop }

  private var lastEnding = Ending.tryAgain

  /// Listens until the socket closes. True if it got as far as hearing from the server.
  private suspend fun listen(): Boolean {
    val socket = try {
      api.socket("games/$code/socket")
    } catch (_: Exception) {
      coroutineContext.ensureActive()
      lastEnding = Ending.tryAgain
      return false
    }
    val life = SocketLife()
    val keepingAlive = keepAlive(socket, life, api.scope)
    var heard = false
    try {
      while (true) {
        val text = socket.receive()
        life.heard()
        heard = true
        val frame = try { HexChessAPI.json.decodeFromString(GameFrame.serializer(), text) } catch (_: Exception) { continue }
        received(frame)
      }
    } catch (_: Exception) {
      // Cancelled, and not the socket's doing: nothing more to say.
      coroutineContext.ensureActive()
      lastEnding = when (socket.refusedStatus) {
        401 -> {
          api.sessionRefused()
          Ending.tryAgain
        }
        403, 404 -> Ending.stop
        else -> Ending.tryAgain
      }
    } finally {
      keepingAlive.cancel()
      socket.cancel()
    }
    return heard
  }

  private suspend fun received(frame: GameFrame) {
    val game = game
    if (frame is GameFrame.game) {
      show(frame.game)
      return
    }
    val newer = game?.applying(frame)
    if (newer != null) {
      show(newer)
    } else if (frame is GameFrame.move) {
      // A move this device cannot place: the game as it stands puts it right.
      val fresh = try {
        api.find<OnlineGame>("games/$code")
      } catch (_: Exception) {
        coroutineContext.ensureActive()
        null
      }
      if (fresh != null) show(fresh)
    }
  }

  private fun show(newer: OnlineGame) {
    game = newer
    onChange(newer)
  }

  companion object {
    /// Pings the server every 25 seconds (`{"t":"ping"}`, which it answers with a pong without
    /// waking the game), and closes the socket if nothing at all comes back within 10: `receive()`
    /// then throws, and the socket is opened again.
    fun keepAlive(socket: ServerSocket, life: SocketLife, scope: CoroutineScope): Job = scope.launch {
      while (isActive) {
        delay(25_000)
        val asked = System.nanoTime()
        socket.send("""{"t":"ping"}""")
        delay(10_000)
        if (life.lastHeard - asked < 0) {
          socket.cancel()
          return@launch
        }
      }
    }
  }
}
