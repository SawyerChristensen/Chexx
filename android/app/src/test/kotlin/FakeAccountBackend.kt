package com.owlorchard.hexchess

/// A server that answers each sign-in as the test says, and remembers what it was asked.
///
/// The merge rules for one player's two accounts are the server's, and its own tests cover them
/// (`Backend/cloudflare/test/unit/accounts.test.ts`); here only the app's half is under test: what it
/// sends, and what it makes of the answer.
class FakeAccountBackend(player: ServerPlayer? = null) : AccountBackend {
  override var player: ServerPlayer? = player
    private set

  /// What a sign-in with a proof other than the device's answers. The device's own signs in
  /// whoever is here, or a new guest.
  var answer: (SignInProof) -> SignInResult = { throw AccountError.other("not in this test") }
  /// What linking answers.
  var linking: (SignInProof) -> SignInResult = { throw AccountError.other("not in this test") }
  val proofs = mutableListOf<SignInProof>()
  val links = mutableListOf<SignInProof>()
  val updates = mutableListOf<Pair<String?, String?>>()
  val avatars = mutableListOf<ByteArray>()
  val reports = mutableListOf<AchievementReport>()
  /// What the server keeps of the progress after a report.
  var keeping: (AchievementProgress, AchievementReport) -> AchievementProgress = { kept, report -> kept.adding(report) }
  /// Each device told of, by token: whether it wants turn notifications. The last word.
  val devices = mutableMapOf<String, Boolean>()
  var signOuts = 0
    private set
  var deletions = 0
    private set
  private var guests = 0

  fun newGuest(): ServerPlayer {
    guests += 1
    return ServerPlayer(id = "guest$guests")
  }

  override suspend fun signIn(proof: SignInProof): SignInResult {
    proofs.add(proof)
    val result = if (proof == SignInProof.device) {
      player?.let { SignInResult(player = it, happened = SignInHappening.signedIn) }
        ?: SignInResult(player = newGuest(), happened = SignInHappening.new)
    } else {
      answer(proof)
    }
    player = result.player
    return result
  }

  override suspend fun link(proof: SignInProof): SignInResult {
    links.add(proof)
    val result = linking(proof)
    player = result.player
    return result
  }

  override suspend fun refresh(): ServerPlayer = player ?: throw AccountError.other("nobody")

  override suspend fun update(name: String?, country: String?) {
    updates.add(name to country)
    if (name != null) player = player?.copy(name = name)
    if (country != null) player = player?.copy(country = country)
  }

  override suspend fun setAvatar(jpeg: ByteArray) {
    avatars.add(jpeg)
    player = player?.copy(avatar = "v${avatars.size}")
  }

  override suspend fun report(achievements: AchievementReport): AchievementProgress {
    reports.add(achievements)
    val kept = keeping(player?.progress ?: AchievementProgress(), achievements)
    player = player?.let { it.copy(achievements = it.achievements + achievements.unlocked.associateWith { true }, progress = kept) }
    return kept
  }

  override suspend fun setDevice(token: String, turnNotifications: Boolean) {
    devices[token] = turnNotifications
  }

  override suspend fun signOut() {
    signOuts += 1
    player = newGuest()
  }

  override suspend fun deleteAccount() {
    deletions += 1
    player = newGuest()
  }
}

/// A player from an iPhone, or one signed in with Play Games: the Swift's `ServerPlayer.signedIn`.
fun signedInPlayer(
  id: String, name: String, elo: Int = 1000, country: String = "",
  providers: Set<AccountProvider>, photoURL: String? = null,
): ServerPlayer = ServerPlayer(id = id, name = name, country = country, elo = elo, providers = providers, photoURL = photoURL)

/// A server that cannot be reached.
class UnreachableAccountBackend : AccountBackend {
  override val player: ServerPlayer? = null

  private fun fail(): Nothing = throw ServerError.unreachable
  override suspend fun signIn(proof: SignInProof): SignInResult = fail()
  override suspend fun link(proof: SignInProof): SignInResult = fail()
  override suspend fun refresh(): ServerPlayer = fail()
  override suspend fun update(name: String?, country: String?) = fail()
  override suspend fun setAvatar(jpeg: ByteArray) = fail()
  override suspend fun report(achievements: AchievementReport) = fail()
  override suspend fun setDevice(token: String, turnNotifications: Boolean) = fail()
  override suspend fun signOut() = fail()
  override suspend fun deleteAccount() = fail()
}
