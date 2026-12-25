package com.owlorchard.hexchess

//
//  AchievementManager.kt
//  HexChess
//
//  Created by Sawyer Christensen on 1/2/25.
//

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

@Serializable
data class Achievement(
  val id: String, // "hex_machina"
  val isUnlocked: Boolean, // false by default; set to true when unlocked
) {
  val title: String get() = L("ach_${id}_title") // "Hex Machina"
  val description: String get() = L("ach_${id}_description") // "Checkmate the CPU"

  /// A secret one not yet earned: the profile shows neither its name nor what it takes.
  val isHidden: Boolean get() = !isUnlocked && AchievementID.fromRaw(id)?.isSecret == true
}

/// What this player has earned, kept on the device, reported to Play Games (as to Game Center on
/// the iPhone), and to the server so that it survives a reinstall. `AppComposition` builds the one
/// there is. Main thread only, as the Swift is on its main actor.
///
/// It is the live `AchievementService` (`GameServices`): the Swift says so in an extension, which
/// Kotlin has to say here.
class AchievementManager(
  private val account: Account,
  private val playGames: PlayGamesManager,
) : AchievementService {
  /// Built from `AchievementID.entries`, in declaration order — which is the order the profile
  /// screen lists them in. The enum is the only source, so adding an achievement is one case.
  var achievements by mutableStateOf(AchievementID.entries.map { Achievement(id = it.rawValue, isUnlocked = false) })

  init {
    // Load achievements from UserDefaults and update the local array
    achievements = achievements.map { it.copy(isUnlocked = UserDefaults.standard.bool(forKey = it.id)) }
  }

  /// Takes what the server keeps of the player's achievements, as the profile opens.
  fun loadUserAchievements() {
    Platform.scope.launch {
      account.earnings()?.let { merge(it) }
    }
  }

  /// After a sign-in that changed the account (`Account.adoptPlayGames`): the server's
  /// achievements and this device's become one set, on both, and Play Games hears of every one.
  suspend fun syncWithPlayGames() {
    val player = account.earnings()
    if (player != null) merge(player)
    val unlocked = achievements.filter { it.isUnlocked }
    val missing = unlocked.map { it.id }.filter { player?.achievements?.get(it) != true }
    if (missing.isNotEmpty() || totalWins > 0 || winningOpenings.isNotEmpty()) {
      account.report(AchievementReport(unlocked = missing, progress = progress))
    }
    playGames.reportEarlierAchievements(achievements = unlocked.mapNotNull { AchievementID.fromRaw(it.id) })
  }

  /// Takes what the server's copy has unlocked, and whichever progress is further along.
  private fun merge(player: ServerPlayer) {
    val earned = player.achievements.filterValues { it }.keys
    for (id in earned) {
      if (achievements.any { it.id == id }) UserDefaults.standard.set(true, forKey = id)
    }
    if (achievements.any { it.id in earned && !it.isUnlocked }) {
      achievements = achievements.map { if (it.id in earned) it.copy(isUnlocked = true) else it }
    }

    // Restore cross-game progress after a reinstall. Merged rather than overwritten —
    // take whichever side is further along, so a local tally earned while offline
    // isn't thrown away by a staler remote copy.
    val remoteWins = player.progress.totalWins
    if (remoteWins != null && remoteWins > totalWins) {
      UserDefaults.standard.set(remoteWins, forKey = winCountKey)
    }
    val remoteOpenings = player.progress.winningOpenings
    if (remoteOpenings != null) {
      val merged = winningOpenings + remoteOpenings
      UserDefaults.standard.set(merged.toList(), forKey = winningOpeningsKey)
    }
  }

  /// Unlocks an achievement locally and reports it to Play Games.
  ///
  /// Prefer this over `unlockAchievement(withID:)`: the two ids were always written as a pair,
  /// and nothing checked that they agreed. See AchievementID.
  override fun unlock(achievement: AchievementID) {
    unlockAchievement(withID = achievement.rawValue)
    playGames.reportAchievement(achievement = achievement)
  }

  fun unlockAchievement(withID: String) {
    val id = withID
    // Check if the achievement is already unlocked in UserDefaults
    val isAlreadyUnlockedLocally = UserDefaults.standard.bool(forKey = id)
    if (isAlreadyUnlockedLocally) return // do nothing, it's already unlocked!

    // Mark it unlocked in the local achievements array
    if (achievements.none { it.id == id }) return
    achievements = achievements.map { if (it.id == id) it.copy(isUnlocked = true) else it }

    // Save to UserDefaults
    UserDefaults.standard.set(true, forKey = id)

    // And on the server, so that it survives a reinstall.
    account.report(AchievementReport(unlocked = listOf(id), progress = AchievementProgress()))

    // This unlock may have been the last one outstanding. Safe to call unconditionally: the
    // early return at the top of this function makes a repeat unlock a no-op, so the mutual
    // recursion between these two bottoms out immediately.
    if (id != "seasoned_hexpert") {
      unlockSeasonedHexpertIfEarned()
    }
  }

  // MARK: - Cross-game progress
  //
  // Hexathon, Hextraordinary and Hexperimenter count across games, so unlike everything else here
  // they need a running tally rather than a one-shot flag. Stored in UserDefaults for immediacy
  // and reported to the server, which keeps the larger count and every opening, so a reinstall
  // doesn't wipe 25 wins' worth of progress.

  private val winCountKey = "achievement_total_wins"
  private val winningOpeningsKey = "achievement_winning_openings"

  val totalWins: Int get() = UserDefaults.standard.integer(forKey = winCountKey)

  val winningOpenings: Set<String> get() = (UserDefaults.standard.stringArray(forKey = winningOpeningsKey) ?: emptyList()).toSet()

  /// Call once per game the local player wins. `openingKey` is that player's own first move
  /// (`EarnedAchievements.openingKey(of:in:)`); pass nil when it isn't known.
  override fun recordWin(openingKey: String?) {
    val wins = totalWins + 1
    UserDefaults.standard.set(wins, forKey = winCountKey)

    val openings = winningOpenings.toMutableSet()
    if (openingKey != null) {
      openings.add(openingKey)
      UserDefaults.standard.set(openings.toList(), forKey = winningOpeningsKey)
    }

    if (wins >= hexathonWinTarget) {
      unlock(AchievementID.hexathon)
    }

    if (wins >= hextraordinaryWinTarget) {
      unlock(AchievementID.hextraordinary)
    }

    if (openings.size >= hexperimenterOpeningTarget) {
      unlock(AchievementID.hexperimenter)
    }

    account.report(AchievementReport(unlocked = emptyList(), progress = progress))
  }

  /// The cross-game tallies, as the server keeps them.
  private val progress: AchievementProgress
    get() = AchievementProgress(totalWins = totalWins, winningOpenings = winningOpenings.sorted())

  private fun unlockSeasonedHexpertIfEarned() {
    val everythingElseUnlocked = achievements
      .filter { it.id != AchievementID.seasonedHexpert.rawValue }
      .all { it.isUnlocked }

    if (!everythingElseUnlocked) return
    unlock(AchievementID.seasonedHexpert)
  }

  fun resetLocalAchievements() {
    // Reset all achievements in the local array
    achievements = achievements.map { it.copy(isUnlocked = false) }

    // Remove achievement-related data from UserDefaults
    for (achievement in achievements) {
      UserDefaults.standard.removeObject(forKey = achievement.id)
    }
    UserDefaults.standard.removeObject(forKey = winCountKey)
    UserDefaults.standard.removeObject(forKey = winningOpeningsKey)
  }

  companion object {
    /// Threshold constants, kept next to the logic so the numbers in the achievement descriptions
    /// and the code can't drift apart.
    private const val hexathonWinTarget = 26
    private const val hextraordinaryWinTarget = 100
    private const val hexperimenterOpeningTarget = 10
  }
}

/// The app's one `AchievementManager`, as the Swift's environment object: `AppComposition` provides it.
val LocalAchievementManager = staticCompositionLocalOf<AchievementManager> { error("No AchievementManager: wrap the view in composed(by:)") }
