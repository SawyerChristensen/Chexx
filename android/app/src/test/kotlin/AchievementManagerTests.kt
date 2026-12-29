package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// Hexathon (26 wins) counts the games won on every device of the player's. The Swift's
/// `AchievementManagerTests`, without the iMessage app's wins, which Android has none of.
class AchievementManagerTests {
  private lateinit var phoneDefaults: UserDefaults
  private lateinit var tabletDefaults: UserDefaults
  private lateinit var backend: FakeAccountBackend

  @Before fun setUp() {
    phoneDefaults = TestDefaults.fresh("AchievementManagerTests")
    tabletDefaults = TestDefaults.fresh("AchievementManagerTests.tablet")
    backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.playGames)))
  }

  /// A device of the player's, on the one server.
  private fun device(defaults: UserDefaults) = AchievementManager(
    account = Account(backend = backend, defaults = defaults, googleIDToken = { "google-token" }),
    playGames = PlayGamesManager(), defaults = defaults)

  private suspend fun win(games: Int, on: AchievementManager) {
    repeat(games) {
      val heard = backend.reports.size
      on.recordWin(openingKey = null)
      waitFor("the server to hear of the win") { backend.reports.size > heard }
    }
  }

  private fun unlocked(manager: AchievementManager) = manager.achievements.filter { it.isUnlocked }.map { it.id }

  @Test fun testWinsOnTwoDevicesAddUp() = onMain {
    val phone = device(phoneDefaults)
    val tablet = device(tabletDefaults)
    win(13, on = phone)
    win(12, on = tablet)
    assertEquals(emptyList<String>(), unlocked(tablet))
    win(1, on = tablet)

    // The answer to the tablet's thirteenth win says it is the twenty-sixth.
    waitFor("Hexathon on the tablet") { unlocked(tablet) == listOf("hexathon") }
    assertEquals(26, tablet.totalWins)
    // The phone hears of the tablet's as its profile opens.
    phone.loadUserAchievements()
    waitFor("Hexathon on the phone") { unlocked(phone) == listOf("hexathon") }
    assertEquals(26, phone.totalWins)
  }

  /// Hearing of the other device's wins, and then winning, does not add those a second time.
  @Test fun testWinsHeardOfAreNotCountedAgain() = onMain {
    val phone = device(phoneDefaults)
    val tablet = device(tabletDefaults)
    win(5, on = phone)
    tablet.loadUserAchievements()
    waitFor("the phone's wins on the tablet") { tablet.totalWins == 5 }
    win(2, on = tablet)
    win(1, on = phone)

    waitFor("both devices' wins") { phone.totalWins == 8 }
    assertEquals(8, backend.player?.progress?.totalWins)
    assertEquals(listOf(2, 6), backend.player?.progress?.tallies?.values?.sorted())
  }

  /// A server that keeps only the larger count has these wins in it already, so they must not be
  /// added to it on the day it starts to add up.
  @Test fun testNothingIsCountedTwiceWhenTheServerStartsToAddUp() = onMain {
    backend.keeping = { kept, report -> kept.adding(report.copy(tally = null)) }
    val phone = device(phoneDefaults)
    win(3, on = phone)
    backend.keeping = { kept, report -> kept.adding(report) }
    win(1, on = phone)

    assertEquals(4, backend.player?.progress?.totalWins)
    assertEquals(listOf(1), backend.player?.progress?.tallies?.values?.sorted())
    assertEquals(4, phone.totalWins)
  }

  /// Another player signs in here: a tally of their own, not the last player's.
  @Test fun testTheNextPlayerStartsATallyOfTheirOwn() = onMain {
    val phone = device(phoneDefaults)
    win(2, on = phone)
    phone.resetLocalAchievements()
    win(1, on = phone)

    assertEquals(1, backend.reports.last().tally?.wins)
    assertNotEquals(backend.reports.first().tally?.id, backend.reports.last().tally?.id)
    assertTrue(unlocked(phone).isEmpty())
  }
}
