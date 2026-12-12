package com.owlorchard.hexchess

import android.content.Context
import android.media.AudioPlaybackConfiguration
import android.os.Build
import android.util.Log
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ProcessLifecycleOwner
import kotlin.math.max
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/// The menu's background music.
///
/// It sits out while the player has audio of their own on (music, a podcast, a call), as Pocket
/// Poker's does: it fades out when theirs starts and back in, where it left off, when theirs stops.
/// Android says when (`AudioPlaybackCallback`), and what is playing is read again as the app comes
/// back to the front. The game's sounds (`SoundEffects`) play over theirs either way.
///
/// The player is handled on `MenuMusic`, off the main thread: opening a player reads the file
/// and readies a decoder. Every request reaches `MenuMusic` through one channel, in the order it
/// was made, so a stop right after a start still stops the music.
///
/// ANDROID: made once by `AppComposition` and handed to the home screen as its `HomeMusic`
/// (`LocalHomeMusic`), where the Swift's `HomeView` keeps its own. The music asks for no audio
/// focus, so it never stops the player's own audio: Android for the iPhone's ambient session. It
/// follows the media volume; Android has no ring switch for a game to follow. And an Android app
/// left for another goes on playing unless it stops itself, where iOS silences an ambient
/// session: the music pauses as the app leaves the front and comes back in as it returns.
class AudioManager(private val music: MenuMusic = MenuMusic()) : HomeMusic {
  fun playBackgroundMusic(fileName: String, fileType: String) {
    // Whether the file is there is found as it is opened, off the main thread (`MenuMusic`).
    music.request(MenuMusic.Request.play(MenuMusic.url(forResource = fileName, withExtension = fileType)))
  }

  fun stopBackgroundMusic() {
    music.request(MenuMusic.Request.stop)
  }

  /// Whether the music is playing and staying on, for the tests: false while it fades out.
  suspend fun isPlaying(): Boolean = music.isPlaying()

  // MARK: - HomeMusic

  /// The menu's own tune, as the Swift's `HomeView` asks for it.
  override fun play() = playBackgroundMusic(fileName = "carmen-habanera", fileType = "mp3")

  override fun stop() = stopBackgroundMusic()
}

/// The Swift's `private actor MenuMusic`: everything in it runs on `queue`, one thing at a time.
/// (Not private here, so that a test can hand it a player of its own: `MenuMusicPlayer`, in
/// Platform, with the phone's own, `AssetPlayer`.)
class MenuMusic(
  /// Opens a player for a track, or nil if it cannot be played.
  private val open: (String) -> MenuMusicPlayer? = { track -> AssetPlayer.open(track) },
  /// Whether the player's own audio is on now, as the phone says.
  private val playersAudio: () -> Boolean = { PlayersAudio.isOn },
  /// Whether to hear the phone say the player's own audio started or stopped, and the app come to
  /// the front and leave it: only where there is a phone.
  listens: Boolean = Platform.isInstalled,
) {
  sealed interface Request {
    data class play(val url: String) : Request
    data object stop : Request

    /// The player's own audio started (true) or stopped (false), as Android says.
    data class playersAudio(val isOn: Boolean) : Request

    /// The app came back to the front.
    data object cameToFront : Request

    /// ANDROID: the app was left for another, or for the home screen. iOS silences the music
    /// itself then.
    data object wentToBack : Request
  }

  /// One thing at a time, in the order it was asked: the actor's own thread.
  private val thread = Dispatchers.Default.limitedParallelism(1)
  private val queue = CoroutineScope(SupervisorJob() + thread)

  /// The music wanted, from `play` until `stop`.
  private var track: String? = null
  private var isPlayersAudioOn = false
  /// ANDROID: whether the app is in front. Where nothing listens (a test), it always is; on a
  /// phone, the process's lifecycle says so as soon as it is listened to.
  private var isInFront = !listens
  private var player: MenuMusicPlayer? = null
  /// While the music fades out, before it pauses.
  private var isFadingOut = false
  /// Counts the fades out, and anything that calls one off, so that a pause that comes due
  /// after the music came back in does nothing.
  private var fades = 0
  /// ANDROID: the volume on its way up or down. A `MediaPlayer` has no fade of its own.
  private var fading: Job? = null
  private val requests = Channel<Request>(Channel.UNLIMITED)

  private val isPlayingNow: Boolean get() = player?.isPlaying == true && !isFadingOut

  init {
    queue.launch {
      for (request in requests) handle(request)
    }
    if (listens) listen()
  }

  suspend fun isPlaying(): Boolean = withContext(thread) { isPlayingNow }

  /// Handles `request` soon after, on this object's queue. Returns at once.
  fun request(request: Request) {
    requests.trySend(request)
  }

  /// Lets go of the player and hears no more requests: for one made for a while only (a test).
  /// The app's own lives as long as the app does.
  fun close() {
    requests.close()
    queue.launch {
      player?.release()
      player = null
      queue.cancel()
    }
  }

  private fun handle(request: Request) {
    when (request) {
      is Request.play -> {
        track = request.url
        setUpSession()
      }
      Request.stop -> {
        track = null
        callOffFade()
        player?.stop()
        return
      }
      is Request.playersAudio -> isPlayersAudioOn = request.isOn
      Request.cameToFront -> {
        isInFront = true
        if (track == null) return
        // What the player listens to may have changed while the app was away.
        setUpSession()
      }
      Request.wentToBack -> {
        isInFront = false
        callOffFade()
        player?.pause()
        return
      }
    }
    val track = track ?: return
    if (!isInFront) return
    if (isPlayersAudioOn) {
      fadeOutAndPause()
    } else {
      fadeIn(track)
    }
  }

  /// Reads whether the player's own audio is on.
  ///
  /// ANDROID: there is no session to set up: a sound is mixed with the player's own audio unless
  /// it asks for audio focus, and nothing in the app does.
  private fun setUpSession() {
    isPlayersAudioOn = playersAudio()
  }

  /// Starts `track`, or brings it back in where it paused.
  private fun fadeIn(track: String) {
    if (player?.url != track) {
      player?.release()
      player = open(track)
    }
    val player = player ?: return
    if (isPlayingNow) return
    fades += 1
    isFadingOut = false
    if (!player.isPlaying) {
      player.volume = 0f
      player.play()
    }
    fade(player, to = volume, over = fadeIn)
  }

  private fun fadeOutAndPause() {
    val player = player ?: return
    if (!isPlayingNow) return
    fades += 1
    val mine = fades
    isFadingOut = true
    fade(player, to = 0f, over = fadeOut)
    queue.launch {
      delay((fadeOut * 1000).toLong())
      pause(after = mine)
    }
  }

  private fun pause(after: Int) {
    if (after != fades) return
    isFadingOut = false
    player?.pause()
  }

  /// Whatever fade is on its way stops where it is, and a pause due after it does nothing.
  private fun callOffFade() {
    fades += 1
    isFadingOut = false
    fading?.cancel()
    fading = null
  }

  /// `AVAudioPlayer.setVolume(_:fadeDuration:)`: from the volume the player is at, in even steps.
  private fun fade(player: MenuMusicPlayer, to: Float, over: Double) {
    fading?.cancel()
    val from = player.volume
    val steps = max(1, (over / fadeStep).toInt())
    fading = queue.launch {
      for (step in 1..steps) {
        delay((fadeStep * 1000).toLong())
        player.volume = if (step == steps) to else from + (to - from) * step / steps
      }
    }
  }

  /// Tells `request` each time Android says what is playing on the phone changed, and each time
  /// the app comes to the front or leaves it, for as long as the app runs.
  private fun listen() {
    // The process's lifecycle is watched from the main thread.
    Platform.scope.launch {
      try {
        ProcessLifecycleOwner.get().lifecycle.addObserver(
          LifecycleEventObserver { _, event ->
            when (event) {
              Lifecycle.Event.ON_START -> request(Request.cameToFront)
              Lifecycle.Event.ON_STOP -> request(Request.wentToBack)
              else -> {}
            }
          },
        )
        val system = Platform.context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        system.registerAudioPlaybackCallback(
          object : android.media.AudioManager.AudioPlaybackCallback() {
            override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>) {
              request(Request.playersAudio(isOn = PlayersAudio.isOn(configs) || PlayersAudio.isOnCall(system.mode)))
            }
          },
          null,
        )
        // A call that ends changes nothing that is playing: Android 12 and later say so.
        if (Build.VERSION.SDK_INT >= 31) {
          system.addOnModeChangedListener(Platform.context.mainExecutor) { request(Request.playersAudio(isOn = PlayersAudio.isOn)) }
        }
      } catch (error: Throwable) {
        // Nothing to listen to (a `@Preview`'s phone has no sound).
        Log.e("AudioManager", "Could not listen for the player's own audio: $error")
      }
    }
  }

  companion object {
    private const val volume = 0.2f

    /// Out quickly when the player's own audio starts, so the two are not heard over each other
    /// for long; back in gently when it stops.
    private const val fadeOut = 0.6
    private const val fadeIn = 1.2

    /// ANDROID: how often the volume moves as it fades.
    private const val fadeStep = 0.03

    /// Where a sound of the iOS project's is among the app's assets, by its name there
    /// (`Bundle.main.url(forResource:withExtension:)`; tools/import_apple_resources.py).
    fun url(forResource: String, withExtension: String): String = "apple/sounds/$forResource.$withExtension"
  }
}
