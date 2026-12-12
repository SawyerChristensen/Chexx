package com.owlorchard.hexchess

import android.media.AudioAttributes
import android.media.SoundPool
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/// The game's short sounds, played from the iOS app's own files (`apple/sounds/<name>.wav`, or
/// `.mp3` for a win and a loss).
///
/// Every sound is loaded once, when this is made, and kept for as long as this is: make one for
/// the app (`AppComposition`), never one per game.
///
/// A `SoundPool` plays a sound over itself, so a move and a check need no second voice, as the
/// iPhone's players do. It asks for no audio focus: the sounds mix with the player's own music or
/// podcast, as the iPhone's `.ambient` does.
///
/// Loading and starting a sound are done on a thread of this object's own, off the main thread:
/// `play` only queues the sound, so it returns at once, and the sounds play in the order they were
/// asked for. Nothing plays while Settings ▸ Sound Effects is off.
class SoundEffects {
  enum class Sound(val rawValue: String) {
    move("piece_move"),
    lightMove("piece_move_light"),
    check("check"),
    win("game_win"),
    loss("game_loss");

    /// Where the sound is among the app's assets.
    internal val path: String
      get() {
        val type = if (this == win || this == loss) "mp3" else "wav"
        return "apple/sounds/$rawValue.$type"
      }

    companion object {
      val allCases: List<Sound> get() = entries
      fun fromRaw(rawValue: String): Sound? = entries.firstOrNull { it.rawValue == rawValue }
    }
  }

  private val queue = Executors.newSingleThreadExecutor { work -> Thread(work, "SoundEffects").apply { isDaemon = true } }
  private var pool: SoundPool? = null
  private val loaded = ConcurrentHashMap<Sound, Int>()
  private val ready: MutableSet<Int> = ConcurrentHashMap.newKeySet()

  init {
    queue.execute { preload() }
  }

  /// Plays `sound` soon after, on this object's thread. Returns at once.
  fun play(sound: Sound) {
    if (!UserDefaults.standard.isOn(SharedSetting.soundEffectsEnabled)) return
    queue.execute { start(sound) }
  }

  /// Lets go of the sounds: for one made for a while only (a test). The app's own lives as long
  /// as the app does.
  fun release() {
    queue.execute {
      pool?.release()
      pool = null
      loaded.clear()
    }
    queue.shutdown()
  }

  private fun preload() {
    if (!Platform.isInstalled) return
    try {
      val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_GAME)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
      val pool = SoundPool.Builder().setMaxStreams(6).setAudioAttributes(attributes).build()
      pool.setOnLoadCompleteListener { _, id, status -> if (status == 0) ready.add(id) }
      for (sound in Sound.entries) {
        try {
          Platform.context.assets.openFd(sound.path).use { file -> loaded[sound] = pool.load(file, 1) }
        } catch (_: Exception) {
          // A sound whose file is not there plays nothing.
        }
      }
      this.pool = pool
    } catch (_: Exception) {
    }
  }

  private fun start(sound: Sound) {
    val id = loaded[sound] ?: return
    if (!ready.contains(id)) return
    pool?.play(id, volume, volume, 1, 0, 1f)
  }

  companion object {
    /// The iPhone's players' volume.
    private const val volume = 0.1f
  }
}
