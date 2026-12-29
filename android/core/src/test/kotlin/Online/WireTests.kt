package com.owlorchard.hexchess

import java.io.File
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.serializer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// The examples in `Tests/Support/Wire`, read where they are (PORTING.md §2).
internal object WireExamples {
  /// The repository's root: `hexchess.repo`, or the first folder up from here that holds
  /// `Package.swift`.
  val repo: File by lazy {
    System.getProperty("hexchess.repo")?.let(::File)?.takeIf { File(it, "Package.swift").exists() }
      ?: generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "Package.swift").exists() }
  }

  val folder: File get() = File(repo, "Tests/Support/Wire")

  fun example(name: String): String = File(folder, "$name.json").readText()

  inline fun <reified T> decode(from: String): T = HexChessAPI.decoder.decodeFromString(serializer<T>(), example(from))

  /// `value` encoded as the app sends it, compared with the example as JSON, not as text.
  inline fun <reified T> assertSends(value: T, named: String) {
    val sent = HexChessAPI.json.parseToJsonElement(HexChessAPI.encoder.encodeToString(serializer<T>(), value))
    assertEquals(named, HexChessAPI.json.parseToJsonElement(example(named)), sent)
  }
}

/// What the app sends the Hex Chess server and reads back, against the examples in
/// `Tests/Support/Wire`, which the iPhone's tests (`Tests/App/WireTests.swift`) and the server's
/// own (`test/worker/wire.test.ts`) read too. A request the app makes must be the example, key for
/// key; an answer must read.
///
/// The examples are one game, recorded from `npm run dev`: Alice makes IIEHEI, Bob joins as White,
/// and Alice mates at the 16th move; both were 1000. The resignation and the draws are two games
/// more, of another alice and bob (`Tests/Support/Wire/README.md`).
class WireTests {
  private inline fun <reified T> decode(from: String): T = WireExamples.decode(from)

  private inline fun <reified T> assertSends(value: T, named: String) = WireExamples.assertSends(value, named)

  private inline fun <reified T> sent(value: T): JsonObject =
    HexChessAPI.json.parseToJsonElement(HexChessAPI.encoder.encodeToString(serializer<T>(), value)).jsonObject

  // MARK: - Accounts

  @Test
  fun testASignInIsSentAsTheServerReadsIt() {
    val request = SessionRequest(
      proof = WireProof(SignInProof.dev(name = "alice")), device = SessionRequest.Device(secret = "A".repeat(43)), legacy = null,
    )
    assertSends(request, "session-request")
  }

  /// The fields `src/auth/gamecenter.ts` reads: an iPhone's proof, which the wire here still knows.
  @Test
  fun testAGameCenterProofCarriesWhatTheServerChecks() {
    val proof = GameCenterProof(
      publicKeyURL = "https://static.gc.apple.com/public-key/gc-prod-12.cer",
      signature = "c2ln", salt = "c2FsdA==", timestamp = 1_790_000_000_000,
      teamPlayerID = "T:1", bundleID = "SawyerChristensen.Chexx", displayName = "Hexie",
    )
    val fields = sent(WireProof(SignInProof.gameCenter(proof)))

    assertEquals(setOf("kind", "publicKeyURL", "signature", "salt", "timestamp", "teamPlayerID", "bundleID", "displayName"), fields.keys)
    assertEquals("gamecenter", fields["kind"]?.jsonPrimitive?.content)
    assertEquals(1_790_000_000_000, fields["timestamp"]?.jsonPrimitive?.long)
    assertFalse("a number, not words", fields["timestamp"]!!.jsonPrimitive.isString)
  }

  /// What `src/auth/proofs.ts` reads of each other way in: Play Games' server auth code where an
  /// iPhone sends Game Center's proof, the device's secret alone for a guest, and Google's and
  /// Apple's tokens.
  @Test
  fun testEveryOtherProofIsSentAsTheServerReadsIt() {
    val json = HexChessAPI.json
    assertEquals(json.parseToJsonElement("""{"kind": "playgames", "serverAuthCode": "4/0Ab-code"}"""), sent(WireProof(SignInProof.playGames(serverAuthCode = "4/0Ab-code"))))
    assertEquals(json.parseToJsonElement("""{"kind": "device"}"""), sent(WireProof(SignInProof.device)))
    assertEquals(json.parseToJsonElement("""{"kind": "google", "idToken": "g"}"""), sent(WireProof(SignInProof.google(idToken = "g"))))
    assertEquals(json.parseToJsonElement("""{"kind": "apple", "identityToken": "a", "nonce": "n"}"""), sent(WireProof(SignInProof.apple(identityToken = "a", nonce = "n"))))
    assertEquals(
      json.parseToJsonElement("""{"proof": {"kind": "playgames", "serverAuthCode": "c"}}"""),
      sent(LinkRequest(proof = WireProof(SignInProof.playGames(serverAuthCode = "c")))),
    )
    // A guest's sign-in: the proof that proves nothing, beside the secret.
    val guest = sent(SessionRequest(proof = WireProof(SignInProof.device), device = SessionRequest.Device(secret = "s")))
    assertEquals(setOf("proof", "device"), guest.keys)
  }

  @Test
  fun testTheSignInAnswerIsRead() {
    val answer = decode<SignInAnswer>("session-answer")

    assertEquals(SignInHappening.new, answer.happened)
    assertNull(answer.legacy)
    assertFalse(answer.token.isEmpty())
    assertEquals(1_796_526_395.0, answer.expiry, 0.0)
    assertEquals("08jR8Sj5jzGuBX5Xa7s4Aem7SfJB", answer.player.id)
    assertEquals("alice", answer.player.name)
    assertEquals(1000, answer.player.elo)
    assertFalse(answer.player.isGuest)
    assertEquals(setOf(AccountProvider.dev), answer.player.providers)
    assertEquals(1_796_483_195.871, answer.player.created ?: 0.0, 0.001)
  }

  @Test
  fun testAProfileChangeAndThePlayerAfter() {
    assertSends(ProfileChange(name = "Alice", country = "PL"), "profile-change")
    assertEquals("a null is left out", setOf("country"), sent(ProfileChange(name = null, country = "PL")).keys)

    val player = decode<ServerPlayer>("me")
    assertEquals("Alice", player.name)
    assertEquals("PL", player.country)
    assertNull(player.avatar)
    assertNull(player.photoURL)
  }

  @Test
  fun testAchievementsReportedAndKept() {
    val report = AchievementReport(
      unlocked = listOf("hexceptional_win"),
      progress = AchievementProgress(totalWins = 1, winningOpenings = listOf("f5f6")),
    )
    assertSends(report, "achievements-report")

    val kept = decode<AchievementsAnswer>("achievements-answer")
    assertEquals(mapOf("hexceptional_win" to true), kept.achievements)
    assertEquals(report.progress, kept.progress)
  }

  @Test
  fun testTheWinsOfThisDeviceReportedAndAddedUp() {
    val phone = "6F2C1C52-8A0B-4D0E-9B37-52C1D1B0A7E4"
    val report = AchievementReport(
      unlocked = emptyList(),
      progress = AchievementProgress(totalWins = 3, winningOpenings = listOf("f5f6")),
      tally = WinTally(id = phone, wins = 2),
    )
    assertSends(report, "tally-report")

    val kept = decode<AchievementsAnswer>("tally-answer")
    assertEquals(AchievementProgress(totalWins = 3, winningOpenings = listOf("f5f6"), tallies = mapOf(phone to 2)), kept.progress)
    // What stands in for the server offline keeps the same.
    assertEquals(kept.progress, AchievementProgress(totalWins = 1, winningOpenings = listOf("f5f6")).adding(report))
  }

  /// An iPhone's is the example; Android's differs in its kind alone, and has no sandbox.
  @Test
  fun testTurnNotificationsForThisDevice() {
    assertSends(DeviceRequest(kind = "apns", sandbox = true, turns = true), "device-request")

    val android = sent(DeviceRequest(kind = DeviceRequest.fcm, sandbox = DeviceRequest.isSandbox, turns = false))
    assertEquals(HexChessAPI.json.parseToJsonElement("""{"kind": "fcm", "sandbox": false, "turns": false}"""), android)
  }

  // MARK: - The Lock Screen

  /// An iPhone's request; nothing on Android sends it.
  @Test
  fun testALiveActivityIsFollowedAsTheServerReadsIt() {
    val token = "80" + "a1b2c3d4e5f60718293a4b5c6d7e8f90".repeat(4) + "a1b2c3d4e5f60718293a4b5c6d7e8f"
    assertSends(LiveActivityRequest(token = token, sandbox = true, opponentName = "Alice"), "live-activity-request")
  }

  /// A guest's `elo` is the server's starting figure, which counts for nothing.
  @Test
  fun testAGuestHasNoRating() {
    val guest = HexChessAPI.decoder.decodeFromString(
      ServerPlayer.serializer(), """{"id": "g", "name": "", "country": "", "elo": 1000, "guest": true, "identities": []}""",
    )
    assertTrue(guest.isGuest)
    assertNull(guest.elo)
  }

  // MARK: - Games

  @Test
  fun testAWaitingGameIsRead() {
    val game = decode<OnlineGame>("game-waiting")

    assertEquals("IIEHEI", game.code)
    assertEquals(OnlineGame.Status.waiting, game.status)
    assertEquals("Alice", game.black.name)
    assertEquals("PL", game.black.country)
    assertEquals(1000, game.black.rating)
    assertNull(game.white)
    assertEquals(emptyList<Move>(), game.moves)
    assertFalse(game.isRandomMatch)
    assertNull(game.rated)
  }

  /// The whole game, read from the server's numbers, is legal here and ends as the server said.
  @Test
  fun testAFinishedGameIsReadAndItsMovesPlayHere() {
    val game = decode<OnlineGame>("game-over")

    assertEquals(OnlineGame.Status.over, game.status)
    assertEquals("bob", game.white?.name)
    assertEquals(16, game.moves.size)
    assertEquals(OnlineGame.End(kind = "checkmate", winner = Side.black, ply = 16), game.end)
    assertEquals(true, game.rated)
    assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 1016), game.ratings?.get(Side.black))
    assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 984), game.ratings?.get(Side.white))
    val board = OnlineTestGames.replay(game.moves)
    assertEquals(Outcome.checkmate(winner = Side.black), board.outcome)
  }

  @Test
  fun testAMoveAndTheEndAreSentAsTheServerReadsThem() {
    val game = decode<OnlineGame>("game-over")

    assertSends(MoveRequest(ply = 0, move = OnlineMoves.pair(game.moves[0])), "move-request")
    assertSends(EndReport(ply = 16, outcome = Outcome.checkmate(winner = Side.black).wireName), "end-report")
  }

  @Test
  fun testTheGameSocketsFramesAreReadAndApplied() {
    val frames = HexChessAPI.decoder.decodeFromString(ListSerializer(GameFrame.serializer()), WireExamples.example("game-frames"))
    assertEquals(6, frames.size)
    var game = (frames[0] as GameFrame.game).game

    assertEquals(OnlineGame.Status.waiting, game.status)
    game = game.applying(frames[1])!!
    assertEquals(OnlineGame.Status.playing, game.status)
    assertEquals("bob", game.white?.name)
    game = game.applying(frames[2])!!
    assertEquals(1, game.moves.size)
    assertEquals(listOf(41, 64), OnlineMoves.pair(game.moves[0]))
    assertNull("a move out of turn waits for the next game frame", game.applying(frames[2]))
    assertNull(game.drawOffer)
    game = game.applying(frames[3])!!
    assertEquals(Side.white, game.drawOffer)
    assertEquals("an offer ends nothing", OnlineGame.Status.playing, game.status)
    game = game.applying(frames[4])!!
    assertEquals(OnlineGame.Status.over, game.status)
    assertEquals(Side.black, game.end?.winner)
    assertEquals(true, game.rated)
    assertEquals(1016, game.ratings?.get(Side.black)?.after)
    assertNull("no offer outlives the game", game.drawOffer)
    assertEquals(GameFrame.refused(ply = 0, reason = "notYourTurn"), frames[5])
    assertNull(game.applying(frames[5]))
  }

  /// An offer gone, declined or left behind by a move, is the same frame with nobody's name.
  @Test
  fun testADrawFrameWithNobodyPutsTheOfferAway() {
    var game = decode<OnlineGame>("game-draw-offered")
    val frame = HexChessAPI.decoder.decodeFromString(GameFrame.serializer(), """{"t": "draw", "by": null}""")

    assertEquals(GameFrame.draw(by = null), frame)
    game = game.applying(frame)!!
    assertNull(game.drawOffer)
  }

  /// A frame of a kind a later server sends is passed over, not tripped on.
  @Test
  fun testAFrameThisVersionDoesNotKnowIsPassedOver() {
    val frame = HexChessAPI.decoder.decodeFromString(GameFrame.serializer(), """{"t": "pong"}""")
    assertEquals(GameFrame.other, frame)
    assertNull(decode<OnlineGame>("game-waiting").applying(frame))
  }

  // MARK: - Giving a game up, and agreeing a draw

  @Test
  fun testAResignationAndADrawOfferAreSentAsTheServerReadsThem() {
    assertSends(EmptyRequest(), "resign-request")
    assertSends(DrawRequest(action = DrawAction.offer.rawValue), "draw-request")
    assertEquals(listOf("offer", "accept", "decline"), DrawAction.entries.map { it.rawValue })
  }

  @Test
  fun testAGameWithADrawOnOfferIsRead() {
    val game = decode<OnlineGame>("game-draw-offered")

    assertEquals(OnlineGame.Status.playing, game.status)
    assertEquals(Side.white, game.drawOffer)
    assertEquals(2, game.moves.size)
    assertNull(game.end)
    assertNull(decode<OnlineGame>("game-over").drawOffer)
  }

  /// The ends only the server says: the app waits for them, and never reports one.
  @Test
  fun testAGameResignedAndAGameDrawnByAgreementAreRead() {
    val resigned = decode<OnlineGame>("game-resigned")
    assertEquals(OnlineGame.Status.over, resigned.status)
    assertEquals(OnlineGame.End(kind = "resignation", winner = Side.white, ply = 2), resigned.end)
    assertEquals(Outcome.resignation(winner = Side.white), resigned.end?.madeByPlayers)
    assertEquals(true, resigned.rated)
    assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 1016), resigned.ratings?.get(Side.white))

    val drawn = decode<OnlineGame>("game-drawn")
    assertEquals(OnlineGame.End(kind = "agreement", winner = null, ply = 0), drawn.end)
    assertEquals(Outcome.agreement, drawn.end?.madeByPlayers)
    assertEquals(OnlineGame.Ratings.Change(before = 984, after = 985), drawn.ratings?.get(Side.black))

    assertNull("the board ended that one", decode<OnlineGame>("game-over").end?.madeByPlayers)
  }

  /// An offer too soon after the last comes back as a move refused does: 409, `refused`.
  @Test
  fun testADrawOfferRefusedIsARefusal() {
    val body = HexChessAPI.json.parseToJsonElement(WireExamples.example("draw-refused")).jsonObject

    assertEquals("tooSoon", body["reason"]?.jsonPrimitive?.content)
    assertEquals(
      ServerError.refused(status = 409, error = "refused"),
      ServerError(status = 409, error = body["error"]!!.jsonPrimitive.content),
    )
    assertEquals(ServerError.updateRequired, ServerError(status = 426, error = ""))
    assertEquals(ServerError.unreachable, ServerError(status = 503, error = ""))
  }

  @Test
  fun testRandomMatchsFramesAreRead() {
    val frames = HexChessAPI.decoder.decodeFromString(ListSerializer(QueueFrame.serializer()), WireExamples.example("queue-frames"))

    assertEquals(listOf("waiting", "matched"), frames.map { it.t })
    assertEquals(38, frames.first().players)
    assertEquals(95.0, frames.first().wait)
    assertEquals("ADCKOY", frames.last().code)
  }

  // MARK: - Players

  @Test
  fun testTheLeaderboardAndAPlayerAreRead() {
    val board = decode<LeaderboardAnswer>("leaderboard")
    assertEquals(listOf("Alice", "bob"), board.rows.map { it.name })
    assertEquals(listOf(1016, 984), board.rows.map { it.elo })
    assertEquals(listOf(1, 2), board.rows.map { it.rank })

    val player = decode<PublicPlayer>("player")
    assertEquals("bob", player.name)
    assertNull(player.avatar)
  }

  /// A photo is at the same address for everyone, and a new version at a new one.
  @Test
  fun testAPhotosAddress() {
    val api = HexChessAPI(base = "http://127.0.0.1:8787/v1", secret = DeviceSecret.inMemory())
    assertEquals("http://127.0.0.1:8787/v1/avatars/abc/v2", api.avatarURL(of = "abc", version = "v2"))
  }

  // MARK: - Every example

  /// Every file in `Tests/Support/Wire` is one this port reads or sends: an example added there
  /// fails here until Android knows it too. The pushes are APNs' own, an iPhone's, and only
  /// looked at as JSON.
  @Test
  fun testEveryExampleIsKnownAndReads() {
    val reads: Map<String, (String) -> Any?> = mapOf(
      "session-request" to { assertNotNull(it) },
      "session-answer" to { decode<SignInAnswer>(it) },
      "profile-change" to { assertNotNull(it) },
      "me" to { decode<ServerPlayer>(it) },
      "achievements-report" to { decode<AchievementReport>(it) },
      "achievements-answer" to { decode<AchievementsAnswer>(it) },
      "tally-report" to { decode<AchievementReport>(it) },
      "tally-answer" to { decode<AchievementsAnswer>(it) },
      "device-request" to { decode<DeviceRequest>(it) },
      "game-waiting" to { decode<OnlineGame>(it) },
      "move-request" to { decode<MoveRequest>(it) },
      "end-report" to { decode<EndReport>(it) },
      "game-frames" to { decode<List<GameFrame>>(it) },
      "game-over" to { decode<OnlineGame>(it) },
      "resign-request" to { decode<EmptyRequest>(it) },
      "game-resigned" to { decode<OnlineGame>(it) },
      "draw-request" to { decode<DrawRequest>(it) },
      "game-draw-offered" to { decode<OnlineGame>(it) },
      "game-drawn" to { decode<OnlineGame>(it) },
      "draw-refused" to { decode<JsonElement>(it) },
      "queue-frames" to { decode<List<QueueFrame>>(it) },
      "leaderboard" to { decode<LeaderboardAnswer>(it) },
      "player" to { decode<PublicPlayer>(it) },
      "live-activity-request" to { decode<LiveActivityRequest>(it) },
      "live-activity-pushes" to { decode<JsonElement>(it) },
      "pushes" to { decode<JsonElement>(it) },
    )
    val files = WireExamples.folder.listFiles { file -> file.extension == "json" }!!.map { it.nameWithoutExtension }.sorted()
    assertTrue("the examples are there", files.size >= 24)
    for (name in files) {
      val read = reads[name] ?: throw AssertionError("Tests/Support/Wire/$name.json is new: this port neither reads nor sends it")
      read(name)
    }
  }
}
