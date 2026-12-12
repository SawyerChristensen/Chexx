package com.owlorchard.hexchess

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// Whoever is signed in to Play Games is the player: the app sends Play Games' proof and takes the
/// server's word for whose account it is. The Swift's `GameCenterAccountTests`, with Play Games
/// where Game Center stands.
class PlayGamesAccountTests {
  private lateinit var defaults: UserDefaults
  private val player = PlayGamesPlayer(id = "g:player", alias = "Hexie")

  @Before fun setUp() {
    defaults = TestDefaults.fresh("PlayGamesAccountTests")
  }

  /// What Play Games hands the app for the server: a code, used once.
  private fun proof(alias: String = "Hexie") = SignInProof.playGames(serverAuthCode = "code-for-$alias")

  private fun account(signedIn: ServerPlayer? = null, answer: SignInResult? = null): Pair<FakeAccountBackend, Account> {
    val backend = FakeAccountBackend(player = signedIn)
    if (answer != null) backend.answer = { answer }
    defaults.set(signedIn?.let { !it.isGuest } ?: false, SettingsKey.isLoggedIn)
    return backend to Account(backend = backend, defaults = defaults, googleIDToken = { "google-token" })
  }

  private val playGames = setOf(AccountProvider.playGames)

  @Test fun testTheProofIsSentAndTheAnswerTaken() = onMain {
    val hexie = signedInPlayer("guest1", name = "Hexie", elo = 1000, providers = playGames)
    val (backend, account) = account(answer = SignInResult(player = hexie, happened = SignInHappening.linked))

    val changed = account.adoptPlayGames(player, proof = { proof() })

    assertTrue(changed)
    assertEquals(listOf(SignInProof.device, proof()), backend.proofs)
    assertEquals("guest1", account.playerID)
    assertTrue(account.isLoggedIn)
    assertFalse(account.isGuest)
    assertTrue(account.isPlayGamesAccount)
    assertEquals("Hexie", account.displayName)
    assertEquals(1000, account.elo)
    assertEquals(player.id, defaults.string(SettingsKey.gameCenterPlayerID))
    assertEquals("shown at once on the next launch", "Hexie", defaults.string(SettingsKey.displayName))
  }

  @Test fun testTheSamePlayerAgainAsksTheServerNothing() = onMain {
    val hexie = signedInPlayer("gc", name = "Hexie", providers = playGames)
    val (backend, account) = account(answer = SignInResult(player = hexie, happened = SignInHappening.linked))
    account.adoptPlayGames(player, proof = { proof() })

    var asked = false
    val changed = account.adoptPlayGames(player, proof = {
      asked = true
      proof()
    })

    assertFalse(changed)
    assertFalse("Play Games' code is not even fetched", asked)
    assertEquals(2, backend.proofs.size)
  }

  @Test fun testANewAliasSignsInAgain() = onMain {
    val (backend, account) = account(
      answer = SignInResult(player = signedInPlayer("gc", name = "Hexie", providers = playGames), happened = SignInHappening.linked))
    account.adoptPlayGames(player, proof = { proof() })

    backend.answer = { SignInResult(player = signedInPlayer("gc", name = "Hexagon", providers = playGames), happened = SignInHappening.signedIn) }
    val changed = account.adoptPlayGames(PlayGamesPlayer(id = player.id, alias = "Hexagon"), proof = { proof("Hexagon") })

    assertFalse("the same account: Play Games has heard of its achievements", changed)
    assertEquals(proof("Hexagon"), backend.proofs.last())
    assertEquals("Hexagon", account.displayName)
  }

  @Test fun testAnAccountFromAnIPhoneTakesTheServersWord() = onMain {
    val ana = signedInPlayer("apple", name = "Ana", elo = 1300, country = "PL", providers = setOf(AccountProvider.apple))
    val kept = signedInPlayer("apple", name = "Hexie", elo = 1300, country = "PL", providers = playGames)
    val (_, account) = account(ana, answer = SignInResult(player = kept, happened = SignInHappening.linked))
    var forgotten = 0
    account.onSignOut = { forgotten += 1 }

    account.adoptPlayGames(player, proof = { proof() })

    assertEquals("apple", account.playerID)
    assertEquals(playGames, account.providers)
    assertEquals(1300, account.elo)
    assertEquals("PL", account.country)
    assertEquals("Hexie", account.displayName)
    assertEquals(0, forgotten)
  }

  @Test fun testMovingOffAnotherPlayersAccountForgetsWhatWasEarnedHere() = onMain {
    val sam = signedInPlayer("sam", name = "Sam", elo = 1500, providers = playGames)
    val kim = signedInPlayer("kim", name = "Hexie", elo = 1111, providers = playGames)
    val (_, account) = account(sam, answer = SignInResult(player = kim, happened = SignInHappening.switched))
    var forgotten = 0
    account.onSignOut = { forgotten += 1 }

    val changed = account.adoptPlayGames(player, proof = { proof() })

    assertTrue(changed)
    assertEquals("kim", account.playerID)
    assertEquals(1111, account.elo)
    assertEquals("Sam's achievements leave this device with Sam", 1, forgotten)
    assertEquals("set again after forgetting", player.id, defaults.string(SettingsKey.gameCenterPlayerID))
  }

  @Test fun testAGuestMovingKeepsWhatItEarnedHere() = onMain {
    val tablet = signedInPlayer("tablet", name = "Hexie", elo = 1200, providers = playGames)
    val (_, account) = account(answer = SignInResult(player = tablet, happened = SignInHappening.switched))
    var forgotten = 0
    account.onSignOut = { forgotten += 1 }

    account.adoptPlayGames(player, proof = { proof() })

    assertEquals("tablet", account.playerID)
    assertEquals(1200, account.elo)
    assertEquals(0, forgotten)
  }

  @Test fun testWithoutAProofNothingChanges() = onMain {
    val (backend, account) = account()

    val changed = account.adoptPlayGames(player, proof = { throw AccountError.other("Play Games said no") })

    assertFalse(changed)
    assertEquals(listOf<SignInProof>(SignInProof.device), backend.proofs)
    assertTrue(account.isGuest)
    assertNull(defaults.string(SettingsKey.gameCenterPlayerID))
  }

  @Test fun testADevPlayerSignsInAsPlayGamesWould() = onMain {
    val alice = signedInPlayer("alice", name = "alice", providers = setOf(AccountProvider.dev))
    val (backend, account) = account(answer = SignInResult(player = alice, happened = SignInHappening.new))

    account.adoptDevPlayer(named = "alice")

    assertEquals(SignInProof.dev(name = "alice"), backend.proofs.last())
    assertTrue(account.isPlayGamesAccount)
    assertFalse(account.isGuest)
  }

  // MARK: - The photo for games nearby

  @Test fun testThePhotoKeptIsTheAccountsPlayGamesPlayers() = onMain {
    val hexie = signedInPlayer("gc", name = "Hexie", providers = playGames)
    val (_, account) = account(answer = SignInResult(player = hexie, happened = SignInHappening.linked))
    val photo = byteArrayOf(1, 2, 3)

    account.keepNearbyPhoto(photo, of = player)
    assertNull("a guest shows no photo", account.nearbyPhoto)

    account.adoptPlayGames(player, proof = { proof() })
    assertArrayEquals(photo, account.nearbyPhoto)

    account.keepNearbyPhoto(byteArrayOf(4), of = PlayGamesPlayer(id = "g:other", alias = "Other"))
    assertNull("someone else's is never shown", account.nearbyPhoto)
  }

  @Test fun testTheGooglePictureIsSentAheadOfPlayGames() = onMain {
    val google = "https://lh3.googleusercontent.com/a/hexie=s96-c"
    val hexie = signedInPlayer("gc", name = "Hexie", providers = setOf(AccountProvider.playGames, AccountProvider.google), photoURL = google)
    val backend = FakeAccountBackend()
    backend.answer = { SignInResult(player = hexie, happened = SignInHappening.linked) }
    val asked = mutableListOf<String>()
    val account = Account(backend = backend, defaults = defaults, smallPicture = { url ->
      asked.add(url)
      byteArrayOf(9)
    })
    account.keepNearbyPhoto(byteArrayOf(1, 2, 3), of = player)

    account.adoptPlayGames(player, proof = { proof() })
    waitFor("the Google picture kept") { account.nearbyPhoto?.contentEquals(byteArrayOf(9)) == true }
    account.loadFromServer()
    assertEquals("once for each picture", listOf(google), asked)
    assertEquals("the same picture as the player's own seat shows", PlayerPhoto.url(google), account.picture)

    account.signOut()
    waitFor("a guest again") { !account.isLoggedIn }
    assertNull(account.nearbyPhoto)
    assertNull("the next player never sends it", defaults.data(SettingsKey.nearbyGooglePhoto))
  }

  @Test fun testThePhotoIsThereOffline() = onMain {
    defaults.set(true, SettingsKey.isLoggedIn)
    defaults.set(player.id, SettingsKey.gameCenterPlayerID)
    defaults.set(byteArrayOf(1, 2, 3), SettingsKey.nearbyPhoto)
    defaults.set(player.id, SettingsKey.nearbyPhotoPlayerID)

    val account = Account(backend = UnreachableAccountBackend(), defaults = defaults)

    assertArrayEquals(byteArrayOf(1, 2, 3), account.nearbyPhoto)
  }

  // MARK: - Google, for a player coming from an iPhone

  @Test fun testLinkingGoogle() = onMain {
    val (backend, account) = account(signedInPlayer("gc", name = "Hexie", providers = playGames))
    account.signedIn()
    backend.linking = {
      SignInResult(player = signedInPlayer("gc", name = "Hexie", providers = setOf(AccountProvider.playGames, AccountProvider.google)),
                   happened = SignInHappening.linked)
    }

    account.linkGoogle()

    assertEquals(listOf<SignInProof>(SignInProof.google(idToken = "google-token")), backend.links)
    assertTrue(account.hasGoogle)
    assertEquals("", account.errorMessage)
  }

  @Test fun testLinkingAGoogleAccountWithItsOwnAccountTakesTheMerge() = onMain {
    val (backend, account) = account(signedInPlayer("gc", name = "Hexie", elo = 1000, providers = playGames))
    account.signedIn()
    backend.linking = {
      SignInResult(player = signedInPlayer("old", name = "Hexie", elo = 1300, providers = setOf(AccountProvider.playGames, AccountProvider.google)),
                   happened = SignInHappening.merged)
    }

    account.linkGoogle()

    assertEquals("old", account.playerID)
    assertEquals(1300, account.elo)
  }

  @Test fun testAGoogleAccountWithAnotherPlayGamesPlayerIsNotLinked() = onMain {
    val (backend, account) = account(signedInPlayer("gc", name = "Hexie", providers = playGames))
    account.signedIn()
    backend.linking = { throw AccountError.anotherPlayer }

    account.linkGoogle()

    assertFalse(account.hasGoogle)
    assertEquals(AccountError.anotherPlayer.message, account.errorMessage)
  }
}
