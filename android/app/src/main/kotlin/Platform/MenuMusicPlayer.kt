package com.owlorchard.hexchess

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioPlaybackConfiguration
import android.media.MediaPlayer
import android.util.Log

// ANDROID: the phone's side of the menu's music (`AudioManager`, in Services): what plays its
// track, and how the phone says the player has audio of their own on. On the iPhone both are
// AVFoundation's (`AVAudioPlayer`, the audio session's hint), used where they are needed.

/// What plays a track: the phone's `MediaPlayer` (`AssetPlayer`), or a test's stand-in. As much of
/// `AVAudioPlayer` as the music asks of one.
interface MenuMusicPlayer {
  /// The track it plays; nil once it can play no more (the phone's media server went), so that
  /// the next fade in opens another.
  val url: String?
  val isPlaying: Boolean
  var volume: Float

  /// Starts, or goes on from where it paused or stopped.
  fun play()
  fun pause()

  /// Stops, keeping its place, as `AVAudioPlayer.stop()` does.
  fun stop()

  /// Lets go of the player for good.
  fun release()
}

/// A track among the app's assets, on a `MediaPlayer` that plays it round and round.
class AssetPlayer private constructor(private val track: String, private val player: MediaPlayer) : MenuMusicPlayer {
  @Volatile private var hasFailed = false
  /// A `MediaPlayer` may only be paused once it has started.
  private var hasStarted = false

  init {
    // Called on the main thread, the media server gone: this player is done for.
    player.setOnErrorListener { _, _, _ ->
      hasFailed = true
      true
    }
  }

  override val url: String? get() = if (hasFailed) null else track

  override val isPlaying: Boolean
    get() = !hasFailed && try {
      player.isPlaying
    } catch (_: IllegalStateException) {
      false
    }

  override var volume: Float = 1f
    set(value) {
      field = value
      try {
        player.setVolume(value, value)
      } catch (_: IllegalStateException) {
      }
    }

  override fun play() {
    try {
      player.start()
      hasStarted = true
    } catch (_: IllegalStateException) {
      hasFailed = true
    }
  }

  override fun pause() {
    if (!hasStarted || hasFailed) return
    try {
      if (player.isPlaying) player.pause()
    } catch (_: IllegalStateException) {
      hasFailed = true
    }
  }

  /// ANDROID: a `MediaPlayer` stopped must be made ready again and starts from the top, where an
  /// `AVAudioPlayer` keeps its place: so a pause, and the music goes on from where a game cut it.
  override fun stop() = pause()

  override fun release() {
    try {
      player.release()
    } catch (_: Exception) {
    }
  }

  companion object {
    fun open(track: String): MenuMusicPlayer? {
      if (!Platform.isInstalled) return null
      val player = MediaPlayer()
      return try {
        // A game's sound, as `SoundEffects`'s are: by that the app tells its own from the player's.
        player.setAudioAttributes(
          AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build(),
        )
        Platform.context.assets.openFd(track).use { player.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
        player.isLooping = true
        player.prepare()
        AssetPlayer(track, player)
      } catch (error: Exception) {
        Log.e("AudioManager", "Could not load background music file $track: $error")
        player.release()
        null
      }
    }
  }
}

/// Whether the player has audio of their own on (music, a podcast, a call), which the menu's music
/// sits out: the iPhone's `secondaryAudioShouldBeSilencedHint`.
///
/// ANDROID: the phone's list of what is playing says what each sound is for. All of the app's own
/// are a game's (`USAGE_GAME`), so anything there that is media, a call, a ringtone or an alarm is
/// the player's. (`AudioManager.isMusicActive` would say so of the app's own music too.)
object PlayersAudio {
  val isOn: Boolean
    get() = try {
      val system = Platform.context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
      isOn(system.activePlaybackConfigurations) || isOnCall(system.mode)
    } catch (_: Throwable) {
      false
    }

  fun isOn(playing: List<AudioPlaybackConfiguration>): Boolean = playing.any { isPlayers(usage = it.audioAttributes.usage) }

  /// Whether a sound with this `AudioAttributes` usage is the player's own, not a game's.
  fun isPlayers(usage: Int): Boolean = when (usage) {
    AudioAttributes.USAGE_MEDIA, AudioAttributes.USAGE_VOICE_COMMUNICATION,
    AudioAttributes.USAGE_VOICE_COMMUNICATION_SIGNALLING, AudioAttributes.USAGE_NOTIFICATION_RINGTONE,
    AudioAttributes.USAGE_ALARM -> true
    else -> false
  }

  /// Whether the phone is ringing or on a call, by its audio mode (`AudioManager.getMode()`).
  fun isOnCall(mode: Int): Boolean = when (mode) {
    android.media.AudioManager.MODE_RINGTONE, android.media.AudioManager.MODE_IN_CALL,
    android.media.AudioManager.MODE_IN_COMMUNICATION -> true
    else -> false
  }
}
