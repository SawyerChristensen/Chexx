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
import java.util.UUID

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
  private val defaults: UserDefaults = UserDefaults.standard,
) : AchievementService {
  /// Built from `AchievementID.entries`, in declaration order — which is the order the profile
  /// screen lists them in. The enum is the only source, so adding an achievement is one case.
  var achievements by mutableStateOf(AchievementID.entries.map { Achievement(id = it.rawValue, isUnlocked = false) })

  init {
    // Load achievements from UserDefaults and update the local array
    achievements = achievements.map { it.copy(isUnlocked = defaults.bool(forKey = it.id)) }
  }

  /// Takes what the server keeps of the player's achievements, as the profile opens.
  fun loadUserAchievements() {
    Platform.scope.launch {
      val player = account.earnings() ?: return@launch
      merge(player)
      // Wins the server never heard of, for want of a network, which it adds to the others'.
      val own = tally
      if (own != null && player.progress.tallies?.get(own.id) != own.wins) reportProgress()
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
      reportProgress(unlocked = missing)
    }
    playGames.reportEarlierAchievements(achievements = unlocked.mapNotNull { AchievementID.fromRaw(it.id) })
  }

  /// Takes what the server's copy has unlocked, and the progress it has of every device's.
  private fun merge(player: ServerPlayer) {
    val earned = player.achievements.filterValues { it }.keys
    for (id in earned) {
      if (achievements.any { it.id == id }) defaults.set(true, forKey = id)
    }
    if (achievements.any { it.id in earned && !it.isUnlocked }) {
      achievements = achievements.map { if (it.id in earned) it.copy(isUnlocked = true) else it }
    }

    // Restore cross-game progress after a reinstall. Merged rather than overwritten, so that
    // a win earned while offline isn't thrown away by a staler remote copy.
    takeWins(from = player.progress)
    val remoteOpenings = player.progress.winningOpenings
    if (remoteOpenings != null) {
      val merged = winningOpenings + remoteOpenings
      defaults.set(merged.toList(), forKey = winningOpeningsKey)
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
    val isAlreadyUnlockedLocally = defaults.bool(forKey = id)
    if (isAlreadyUnlockedLocally) return // do nothing, it's already unlocked!

    // Mark it unlocked in the local achievements array
    if (achievements.none { it.id == id }) return
    achievements = achievements.map { if (it.id == id) it.copy(isUnlocked = true) else it }

    // Save to UserDefaults
    defaults.set(true, forKey = id)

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
  // and reported to the server, which keeps every opening and adds up the wins of the player's
  // devices, so a reinstall doesn't wipe 25 wins' worth of progress and 13 wins on each of two
  // devices are 26 (Sawyer, December 2026).
  //
  // Two counts, for that: every win the device knows of, wherever it was won, which is what the
  // achievements go by, and the device's own (`tally`), which is what the server adds up. Adding
  // up the first would count a win once for each device that had heard of it.

  private val winCountKey = "achievement_total_wins"
  private val tallyKey = "achievement_win_tally"
  private val tallyIDKey = "achievement_win_tally_id"
  private val winningOpeningsKey = "achievement_winning_openings"

  val totalWins: Int get() = defaults.integer(forKey = winCountKey)

  /// The games won on this device since the server last started counting them apart. Null before
  /// the first.
  private val tally: WinTally?
    get() = defaults.string(forKey = tallyIDKey)?.let { WinTally(id = it, wins = defaults.integer(forKey = tallyKey)) }

  val winningOpenings: Set<String> get() = (defaults.stringArray(forKey = winningOpeningsKey) ?: emptyList()).toSet()

  /// Call once per game the local player wins. `openingKey` is that player's own first move
  /// (`EarnedAchievements.openingKey(of:in:)`); pass nil when it isn't known.
  override fun recordWin(openingKey: String?) {
    countWins(1)

    val openings = winningOpenings.toMutableSet()
    if (openingKey != null) {
      openings.add(openingKey)
      defaults.set(openings.toList(), forKey = winningOpeningsKey)
    }

    if (openings.size >= hexperimenterOpeningTarget) {
      unlock(AchievementID.hexperimenter)
    }

    reportProgress()
  }

  /// Counts games just won on this device.
  private fun countWins(number: Int) {
    val own = tally
    defaults.set((own?.wins ?: 0) + number, forKey = tallyKey)
    if (own == null) defaults.set(UUID.randomUUID().toString().uppercase(), forKey = tallyIDKey)
    setTotalWins(totalWins + number)
  }

  private fun setTotalWins(wins: Int) {
    defaults.set(wins, forKey = winCountKey)

    if (wins >= hexathonWinTarget) {
      unlock(AchievementID.hexathon)
    }

    if (wins >= hextraordinaryWinTarget) {
      unlock(AchievementID.hextraordinary)
    }
  }

  /// Tells the server the tallies, with any achievements it lacks, and takes its count, which has
  /// the other devices' wins in it: this win may be the one that makes 26 with theirs.
  private fun reportProgress(unlocked: List<String> = emptyList()) {
    val sent = tally
    account.report(AchievementReport(unlocked = unlocked, progress = progress, tally = sent)) { kept ->
      // Not if the device has started counting again meanwhile, for another player.
      if (tally?.id == sent?.id) {
        takeWins(from = kept)
        // A server that does not keep devices apart has these wins in its larger count, so they
        // are not to be added to it once it does.
        if (sent != null && kept.tallies?.get(sent.id) == null) forgetTally()
      }
    }
  }

  /// Takes the server's count of the wins, and those won here since it last heard.
  private fun takeWins(from: AchievementProgress) {
    val wins = from.totalWins ?: return
    val unheard = tally?.let { own -> from.tallies?.get(own.id)?.let { maxOf(0, own.wins - it) } } ?: 0
    if (wins + unheard > totalWins) setTotalWins(wins + unheard)
  }

  /// The next win starts another, under another id.
  private fun forgetTally() {
    defaults.removeObject(forKey = tallyKey)
    defaults.removeObject(forKey = tallyIDKey)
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
      defaults.removeObject(forKey = achievement.id)
    }
    defaults.removeObject(forKey = winCountKey)
    defaults.removeObject(forKey = winningOpeningsKey)
    forgetTally()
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
