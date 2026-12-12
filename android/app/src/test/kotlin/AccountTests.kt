package com.owlorchard.hexchess

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// The app's half of an account: what it sends the server, and what it makes of the answer. The
/// rules for whose account a sign-in lands on are the server's, and its tests cover them.
class AccountTests {
  private lateinit var defaults: UserDefaults

  @Before fun setUp() {
    defaults = TestDefaults.fresh("AccountTests")
  }

  private fun account(on: FakeAccountBackend, google: String = "google-token"): Account =
    Account(backend = on, defaults = defaults, googleIDToken = { google })

  @Test fun testSomeoneWhoHasNotSignedInPlaysAsAGuest() = onMain {
    val backend = FakeAccountBackend()
    val account = account(on = backend)

    val playerID = account.signedIn()

    assertEquals("guest1", playerID)
    assertEquals(listOf<SignInProof>(SignInProof.device), backend.proofs)
    assertTrue(account.isGuest)
    assertFalse(account.isLoggedIn)
  }

  @Test fun testSigningInWithGoogleTakesTheServersProfile() = onMain {
    val backend = FakeAccountBackend()
    backend.answer = {
      SignInResult(
        player = signedInPlayer("ana", name = "Anka", elo = 1100, country = "PL", providers = setOf(AccountProvider.google),
                                photoURL = "https://example.com/ana.png"),
        happened = SignInHappening.switched)
    }
    val account = account(on = backend)

    val signedIn = account.signInWithGoogle()

    assertTrue(signedIn)
    assertEquals(listOf(SignInProof.device, SignInProof.google(idToken = "google-token")), backend.proofs)
    assertTrue(account.isLoggedIn)
    assertFalse(account.isGuest)
    assertEquals("ana", account.playerID)
    assertEquals("Anka", account.displayName)
    assertEquals("PL", account.country)
    assertEquals(1100, account.elo)
    assertTrue(account.hasGoogle)
    // Kept on the device under 1.x's keys, for the next launch.
    assertTrue(defaults.bool(SettingsKey.isLoggedIn))
    assertEquals("Anka", defaults.string(SettingsKey.displayName))
    assertEquals(1100, defaults.integer(SettingsKey.eloScore))
    assertEquals("https://example.com/ana.png", defaults.string(SettingsKey.profileImageURL))
    assertEquals(PlayerPhoto.url("https://example.com/ana.png"), account.picture)
  }

  /// 2.0 makes no new accounts with Apple or Google: the server says so, and the profile shows why.
  @Test fun testGoogleWithoutAnAccountSaysToUseGameCenter() = onMain {
    val backend = FakeAccountBackend()
    backend.answer = { throw AccountError.noAccount }
    val account = account(on = backend)

    val signedIn = account.signInWithGoogle()

    assertFalse(signedIn)
    assertFalse(account.isLoggedIn)
    assertEquals(AccountError.noAccount.message, account.errorMessage)
  }

  @Test fun testARatingChangeIsKeptAndSigningOutForgetsThePlayer() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", elo = 1000, providers = setOf(AccountProvider.google)))
    defaults.set(true, SettingsKey.isLoggedIn)
    val account = account(on = backend)
    var forgotten = 0
    account.onSignOut = { forgotten += 1 }
    account.signedIn()

    account.ratingChanged(to = 1032)
    assertEquals(1032, account.elo)
    assertEquals(1032, defaults.integer(SettingsKey.eloScore))

    account.signOut()
    waitFor("a guest again") { account.playerID == "guest1" }

    assertEquals(1, backend.signOuts)
    assertFalse(account.isLoggedIn)
    assertTrue(account.isGuest)
    assertEquals("", account.displayName)
    assertNull(defaults.string(SettingsKey.profileImageURL))
    assertEquals("what was earned here goes with the player", 1, forgotten)
  }

  @Test fun testDeletingTheAccountForgetsThePlayer() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.apple)))
    defaults.set(true, SettingsKey.isLoggedIn)
    val account = account(on = backend)
    var forgotten = 0
    account.onSignOut = { forgotten += 1 }
    account.signedIn()

    account.deleteAccount()
    waitFor("a guest again") { account.playerID == "guest1" }

    assertEquals(1, backend.deletions)
    assertFalse(account.isLoggedIn)
    assertEquals(1, forgotten)
  }

  @Test fun testTheProfileShowsAtOnceFromTheDeviceOnTheNextLaunch() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Anka", elo = 1090, providers = setOf(AccountProvider.google)))
    defaults.set(true, SettingsKey.isLoggedIn)
    defaults.set("Ana", SettingsKey.displayName)
    defaults.set(1080, SettingsKey.eloScore)

    val account = account(on = backend)
    assertTrue(account.isLoggedIn)
    assertEquals("Ana", account.displayName)
    assertEquals(1080, account.elo)

    account.signedIn()
    assertEquals("the server's copy wins when it comes", "Anka", account.displayName)
    assertEquals(1090, account.elo)
  }

  /// Offline at launch: the profile kept on the device stands.
  @Test fun testWithoutANetworkTheProfileOnTheDeviceStands() = onMain {
    val backend = UnreachableAccountBackend()
    defaults.set(true, SettingsKey.isLoggedIn)
    defaults.set("Ana", SettingsKey.displayName)

    val account = Account(backend = backend, defaults = defaults)
    val playerID = account.signedIn()

    assertNull(playerID)
    assertTrue(account.isLoggedIn)
    assertEquals("Ana", account.displayName)
  }

  @Test fun testRenamingAndTheFlagReachTheServer() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.apple)))
    val account = account(on = backend)
    account.signedIn()

    account.rename(to = "Anka")
    account.setCountry("PL")
    waitFor("both changes") { backend.updates.size == 2 }

    assertEquals("Anka", backend.player?.name)
    assertEquals("PL", backend.player?.country)
    assertEquals("Anka", account.displayName)
    assertEquals("PL", defaults.string(SettingsKey.country))
  }

  @Test fun testAPlayerWithNoFlagStartsWithTheDevices() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.playGames)))
    val account = Account(backend = backend, defaults = defaults, deviceCountry = "NZ")
    account.signedIn()

    assertEquals("NZ", account.country)
    waitFor("the flag") { backend.player?.country == "NZ" }
    assertEquals("NZ", defaults.string(SettingsKey.country))
  }

  @Test fun testAChosenFlagIsKeptWhereverTheDeviceIs() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", country = "PL", providers = setOf(AccountProvider.playGames)))
    val account = Account(backend = backend, defaults = defaults, deviceCountry = "NZ")
    account.signedIn()

    assertEquals("PL", account.country)
    assertTrue(backend.updates.isEmpty())
  }

  /// Someone nearby, over Bluetooth, is sent the name with the flag at its end: the hello has no
  /// country of its own.
  @Test fun testSomeoneNearbyIsSentTheNameWithItsFlag() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", country = "PL", providers = setOf(AccountProvider.playGames)))
    val account = Account(backend = backend, defaults = defaults)
    account.signedIn()

    assertEquals("Ana 🇵🇱", NearbyLobby.name(of = account))
  }

  /// "None" is a choice like any other: the device's country does not come back over it.
  @Test fun testChoosingNoFlagStays() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.playGames)))
    val account = Account(backend = backend, defaults = defaults, deviceCountry = "NZ")
    account.signedIn()
    waitFor("the device's") { backend.updates.size == 1 }

    account.setCountry(Country.noFlag.code)
    waitFor("none") { backend.player?.country == Country.noFlag.code }
    account.loadFromServer()

    assertEquals(Country.noFlag.code, account.country)
    assertEquals(2, backend.updates.size)
    assertNull(Country.flagEmoji(forCode = account.country))
  }

  /// A guest's profile has nowhere to change a flag, so a guest is given none.
  @Test fun testAGuestIsGivenNoFlag() = onMain {
    val backend = FakeAccountBackend()
    val account = Account(backend = backend, defaults = defaults, deviceCountry = "NZ")
    account.signedIn()

    assertEquals("", account.country)
    assertTrue(backend.updates.isEmpty())
  }

  // MARK: - Turn notifications

  /// Each device has its own row on the server (`PUT /v1/me/devices/<token>`), so the switch in
  /// Settings speaks for this device alone, and another of the player's phones keeps its choice.
  @Test fun testTheTurnNotificationSwitchIsSentForThisDevice() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.playGames)))
    val account = account(on = backend)

    // Off, as it starts: the token at launch is sent with notifications off.
    account.setDeviceToken("ab12")
    waitFor("the device") { backend.devices["ab12"] != null }
    assertEquals(mapOf("ab12" to false), backend.devices)

    defaults.set(true, SettingsKey.playerTurnNotifEnabled)
    account.syncTurnNotifications()?.join()
    assertEquals(mapOf("ab12" to true), backend.devices)

    defaults.set(false, SettingsKey.playerTurnNotifEnabled)
    account.syncTurnNotifications()?.join()
    assertEquals("off must stop the notifications", mapOf("ab12" to false), backend.devices)
  }

  /// The device's row belongs to whoever is signed in on it: a sign-in says so again.
  @Test fun testSigningInTellsTheServerOfThisDeviceAgain() = onMain {
    val backend = FakeAccountBackend()
    backend.answer = {
      SignInResult(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.google)), happened = SignInHappening.switched)
    }
    defaults.set("ab12", SettingsKey.deviceToken)
    defaults.set(true, SettingsKey.playerTurnNotifEnabled)
    val account = account(on = backend)
    waitFor("the launch's") { backend.devices["ab12"] == true }

    account.signInWithGoogle()
    account.syncTurnNotifications()?.join()
    assertEquals(mapOf("ab12" to true), backend.devices)
  }

  @Test fun testWithoutATokenNothingIsSent() = onMain {
    val backend = FakeAccountBackend()
    val account = account(on = backend)
    account.signedIn()

    assertNull(account.syncTurnNotifications())
    assertTrue(backend.devices.isEmpty())
  }

  // MARK: - The photo

  /// The Play Games photo goes up once, and again only when it changes.
  @Test fun testThePhotoGoesUpOnlyWhenItChanges() = onMain {
    val backend = FakeAccountBackend(player = signedInPlayer("ana", name = "Ana", providers = setOf(AccountProvider.playGames)))
    val account = account(on = backend)

    account.setAvatar(byteArrayOf(1, 2, 3))
    waitFor("the photo") { backend.avatars.size == 1 }
    account.setAvatar(byteArrayOf(1, 2, 3))
    account.setAvatar(byteArrayOf(4, 5, 6))
    waitFor("the new photo") { backend.avatars.size == 2 }

    assertArrayEquals(byteArrayOf(1, 2, 3), backend.avatars[0])
    assertArrayEquals(byteArrayOf(4, 5, 6), backend.avatars[1])
  }
}
