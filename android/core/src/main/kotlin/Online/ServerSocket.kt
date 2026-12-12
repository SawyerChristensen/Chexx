package com.owlorchard.hexchess

import java.io.IOException
import kotlinx.coroutines.channels.Channel
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString

/// When a socket last heard from the server, for `GameSocket.keepAlive`: by the clock that never
/// goes back, in nanoseconds.
class SocketLife {
  @Volatile
  var lastHeard: Long = System.nanoTime()
    private set

  fun heard() {
    lastHeard = System.nanoTime()
  }
}

// ANDROID: `URLSessionWebSocketTask` in the Swift: OkHttp's socket, with what was heard waiting
// in a channel so that it is asked for as the Swift asks, a message at a time.
/// A socket to the server, open from the moment it is made (`HexChessAPI.socket`).
class ServerSocket internal constructor(client: OkHttpClient, request: Request) {
  private val heard = Channel<String>(Channel.UNLIMITED)

  /// The HTTP status the server turned the socket away with (401, 403, 404), if it did.
  @Volatile
  var refusedStatus: Int? = null
    private set

  private val socket: WebSocket = client.newWebSocket(request, object : WebSocketListener() {
    override fun onMessage(webSocket: WebSocket, text: String) {
      heard.trySend(text)
    }

    /// The server speaks in text: anything else is heard, and read as nothing.
    override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
      heard.trySend("")
    }

    override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
      webSocket.close(code, null)
      heard.close(IOException("The server closed the socket ($code)."))
    }

    override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
      heard.close(IOException("The socket closed ($code)."))
    }

    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
      refusedStatus = response?.code
      heard.close(IOException(t))
    }
  })

  /// The next message, waiting for it. Throws an `IOException` once the socket has closed, been
  /// refused or been cancelled.
  suspend fun receive(): String = heard.receive()

  fun send(text: String): Boolean = socket.send(text)

  /// Closes the socket, with `code` for the server (1001, going away; 1000, done), and ends
  /// whatever waits in `receive()`.
  fun cancel(code: Int = 1001) {
    heard.close(IOException("The socket was cancelled."))
    if (!socket.close(code, null)) socket.cancel()
  }
}
