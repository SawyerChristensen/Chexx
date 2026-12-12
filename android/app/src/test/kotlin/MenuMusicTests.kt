package com.owlorchard.hexchess

import android.media.AudioAttributes
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

/// The menu's music sits out while the player's own audio plays (music, a podcast, a call) and
/// comes back when it stops. Android says which with its playback callback, told here as
/// `MenuMusic` is told it; the player is a stand-in, there being no `MediaPlayer` off a phone.
/// Only a phone playing Spotify shows that Android does say so.
class MenuMusicTests {
  /// Plays nothing, and says what was asked of it.
  private class StandInPlayer(override val url: String?) : MenuMusicPlayer {
    @Volatile override var isPlaying = false
    @Volatile override var volume = 1f
    @Volatile var starts = 0
    @Volatile var isReleased = false

    override fun play() {
      isPlaying = true
      starts += 1
    }

    override fun pause() {
      isPlaying = false
    }

    override fun stop() {
      isPlaying = false
    }

    override fun release() {
      isPlaying = false
      isReleased = true
    }
  }

  private val opened = CopyOnWriteArrayList<StandInPlayer>()
  /// What the phone would say of the player's own audio, when asked.
  private val playersAudioIsOn = AtomicBoolean(false)
  private lateinit var music: MenuMusic
  private lateinit var audio: AudioManager

  @Before
  fun setUp() = runBlocking {
    music = MenuMusic(
      open = { url -> StandInPlayer(url).also { opened.add(it) } },
      playersAudio = { playersAudioIsOn.get() },
      listens = false,
    )
    audio = AudioManager(music)
    audio.playBackgroundMusic(fileName = "carmen-habanera", fileType = "mp3")
    waitUntilMusic(isPlaying = true)
  }

  @After
  fun tearDown() {
    audio.stopBackgroundMusic()
    music.close()
  }

  @Test
  fun testTheMusicStopsWhileThePlayersOwnAudioPlaysAndComesBackAfter() = runBlocking {
    playersAudio(isOn = true)
    waitUntilMusic(isPlaying = false)

    playersAudio(isOn = false)
    waitUntilMusic(isPlaying = true)
    assertEquals("it went on where it left off, on the player it had", 1, opened.size)
  }

  @Test
  fun testTheMusicStaysOffOnceAGameStoppedIt() = runBlocking {
    playersAudio(isOn = true)
    waitUntilMusic(isPlaying = false)
    audio.stopBackgroundMusic()

    playersAudio(isOn = false)
    delay(300)
    assertFalse("the music came back over a game", audio.isPlaying())
  }

  @Test
  fun testTheMusicComesBackAfterItWasTurnedOffAndOn() = runBlocking {
    audio.stopBackgroundMusic()
    waitUntilMusic(isPlaying = false)

    audio.playBackgroundMusic(fileName = "carmen-habanera", fileType = "mp3")
    waitUntilMusic(isPlaying = true)
    assertEquals("the same player, which kept its place", 1, opened.size)
    assertEquals(2, opened[0].starts)
  }

  @Test
  fun testTheHomeScreensMusicIsTheMenusTuneAmongTheAssets() = runBlocking {
    audio.stop()
    waitUntilMusic(isPlaying = false)

    audio.play()
    waitUntilMusic(isPlaying = true)
    assertEquals(listOf("apple/sounds/carmen-habanera.mp3"), opened.map { it.url })
  }

  @Test
  fun testTheMusicComesInQuietAndRisesToItsVolume() = runBlocking {
    val player = opened.single()
    for (attempt in 0 until 300) {
      if (player.volume == 0.2f) return@runBlocking
      assertTrue("never louder than its volume", player.volume <= 0.2f)
      delay(10)
    }
    fail("the music never reached its volume: ${player.volume}")
  }

  // MARK: - Android's own

  /// An Android app left for another goes on playing unless it stops itself.
  @Test
  fun testTheMusicPausesWhileTheAppIsAwayAndComesBackWithIt() = runBlocking {
    music.request(MenuMusic.Request.wentToBack)
    waitUntilMusic(isPlaying = false)
    assertFalse("paused at once, not faded out", opened.single().isPlaying)

    // Whatever the player's own audio does meanwhile, nothing plays behind another app.
    playersAudio(isOn = false)
    delay(300)
    assertFalse("the music came back while the app was away", audio.isPlaying())

    music.request(MenuMusic.Request.cameToFront)
    waitUntilMusic(isPlaying = true)
    assertEquals(1, opened.size)
  }

  @Test
  fun testTheMusicSitsOutIfThePlayersAudioStartedWhileTheAppWasAway() = runBlocking {
    music.request(MenuMusic.Request.wentToBack)
    waitUntilMusic(isPlaying = false)
    playersAudioIsOn.set(true)

    music.request(MenuMusic.Request.cameToFront)
    delay(300)
    assertFalse("the music came back over the player's own", audio.isPlaying())

    playersAudioIsOn.set(false)
    playersAudio(isOn = false)
    waitUntilMusic(isPlaying = true)
  }

  @Test
  fun testAGameStartedWhileTheAppWasAwayKeepsTheMusicOff() = runBlocking {
    music.request(MenuMusic.Request.wentToBack)
    audio.stopBackgroundMusic()
    music.request(MenuMusic.Request.cameToFront)
    delay(300)
    assertFalse(audio.isPlaying())
  }

  @Test
  fun testAPlayerThatFailedIsReplaced() = runBlocking {
    music.close()
    opened.clear()
    var fails = true
    music = MenuMusic(
      // The first has no track to its name: the media server went.
      open = { url -> StandInPlayer(if (fails) null else url).also { opened.add(it); fails = false } },
      playersAudio = { false }, listens = false,
    )
    audio = AudioManager(music)
    audio.play()
    waitUntilMusic(isPlaying = true)

    audio.stop()
    audio.play()
    waitUntilMusic(isPlaying = true)
    assertEquals(2, opened.size)
    assertTrue("the one that failed was let go of", opened[0].isReleased)
    assertTrue(opened[1].isPlaying)
  }

  /// What is the player's own and what is the game's, by what Android says a sound is for.
  @Test
  fun testOnlyThePlayersOwnAudioSilencesTheMusic() {
    for (usage in listOf(
      AudioAttributes.USAGE_MEDIA, AudioAttributes.USAGE_VOICE_COMMUNICATION, AudioAttributes.USAGE_ALARM,
      AudioAttributes.USAGE_NOTIFICATION_RINGTONE,
    )) {
      assertTrue("usage $usage", PlayersAudio.isPlayers(usage = usage))
    }
    // The app's own sounds and music, a notification's ping, a key's click.
    for (usage in listOf(
      AudioAttributes.USAGE_GAME, AudioAttributes.USAGE_NOTIFICATION, AudioAttributes.USAGE_ASSISTANCE_SONIFICATION,
      AudioAttributes.USAGE_UNKNOWN,
    )) {
      assertFalse("usage $usage", PlayersAudio.isPlayers(usage = usage))
    }
    assertTrue(PlayersAudio.isOnCall(mode = android.media.AudioManager.MODE_IN_CALL))
    assertTrue(PlayersAudio.isOnCall(mode = android.media.AudioManager.MODE_RINGTONE))
    assertTrue(PlayersAudio.isOnCall(mode = android.media.AudioManager.MODE_IN_COMMUNICATION))
    assertFalse(PlayersAudio.isOnCall(mode = android.media.AudioManager.MODE_NORMAL))
  }

  private fun playersAudio(isOn: Boolean) {
    music.request(MenuMusic.Request.playersAudio(isOn = isOn))
  }

  /// Waits up to three seconds, longer than the music takes to fade out.
  private suspend fun waitUntilMusic(isPlaying: Boolean) {
    for (attempt in 0 until 300) {
      if (audio.isPlaying() == isPlaying) return
      delay(10)
    }
    fail("the music never ${if (isPlaying) "started" else "stopped"}")
  }
}
