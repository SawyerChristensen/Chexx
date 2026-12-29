package com.owlorchard.hexchess

/// The live `AccountBackend`: the Hex Chess server, through `HexChessAPI`
/// (`docs/CLOUDFLARE_PLAN.md` §3 and §4.1).
// ANDROID: no `legacy`, the 1.x Firebase sign-in the Swift's first sign-in of a launch carries:
// there was no 1.x on Android, so nothing is claimed.
class WorkerAccountBackend(private val api: HexChessAPI) : AccountBackend {
  @Volatile
  override var player: ServerPlayer? = null
    private set

  override suspend fun signIn(proof: SignInProof): SignInResult {
    val answer = try {
      api.signIn(proof)
    } catch (error: ServerError.refused) {
      throw when {
        error.status == 404 && error.error == "noAccount" -> AccountError.noAccount
        error.status == 401 -> AccountError.other(L("That sign-in could not be checked. Try again."))
        else -> error
      }
    }
    player = answer.player
    return SignInResult(player = answer.player, happened = answer.happened, legacy = answer.legacy)
  }

  override suspend fun link(proof: SignInProof): SignInResult {
    val answer = try {
      api.link(proof)
    } catch (error: ServerError.refused) {
      throw when {
        error.status == 409 && error.error == "anotherPlayer" -> AccountError.anotherPlayer
        error.status == 401 && error.error == "badProof" -> AccountError.other(L("That sign-in could not be checked. Try again."))
        else -> error
      }
    }
    player = answer.player
    return SignInResult(player = answer.player, happened = answer.happened)
  }

  override suspend fun refresh(): ServerPlayer {
    val fresh: ServerPlayer = api.get("me")
    player = fresh
    return fresh
  }

  override suspend fun update(name: String?, country: String?) {
    player = api.send<ProfileChange, ServerPlayer>("PATCH", "me", json = ProfileChange(name = name, country = country))
  }

  override suspend fun setAvatar(jpeg: ByteArray) {
    api.send("PUT", "me/avatar", data = jpeg, contentType = "image/jpeg")
    refresh()
  }

  override suspend fun report(achievements: AchievementReport): AchievementProgress {
    val kept: AchievementsAnswer = api.send("POST", "me/achievements", json = achievements)
    player = player?.copy(achievements = kept.achievements, progress = kept.progress)
    return kept.progress
  }

  /// `token` is Firebase Cloud Messaging's for this device.
  override suspend fun setDevice(token: String, turnNotifications: Boolean) {
    api.send<DeviceRequest, Unit>(
      "PUT", "me/devices/$token",
      json = DeviceRequest(kind = DeviceRequest.fcm, sandbox = DeviceRequest.isSandbox, turns = turnNotifications),
    )
  }

  override suspend fun signOut() {
    api.forgetDevice()
    player = null
    signIn(SignInProof.device)
  }

  override suspend fun deleteAccount() {
    api.send("DELETE", "me")
    api.forgetDevice()
    player = null
    signIn(SignInProof.device)
  }
}
