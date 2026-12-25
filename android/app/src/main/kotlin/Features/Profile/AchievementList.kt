package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp

/// The space above the Play Games button, and below it to the account's buttons (`ProfileView`).
val achievementButtonSpacing = 16.dp

/// The achievements on the profile page, under their heading (`AchievementHeading`), which stays
/// in place as they scroll (`ProfileView`): each in one card, earned first, with its badge beside
/// the ones earned. Under them, a Play Games player can open them in Play Games; a player with an
/// account but signed out of Play Games can sign in to it instead. A guest is asked to at the top
/// of the page, which stays in place (`GuestProfile`), so not here again.
@Composable
fun AchievementList(modifier: Modifier = Modifier) {
  val achievementManager = LocalAchievementManager.current
  val playGames = LocalPlayGamesManager.current
  val account = LocalAccount.current
  val dark = isSystemInDarkTheme()

  /// Earned first, each half in `AchievementID`'s order.
  val ordered = achievementManager.achievements.filter { it.isUnlocked } + achievementManager.achievements.filter { !it.isUnlocked }
  val earned = achievementManager.achievements.count { it.isUnlocked }

  Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(achievementButtonSpacing), horizontalAlignment = Alignment.CenterHorizontally) {
    Column(Modifier.fillMaxWidth().profileCard()) {
      ordered.forEachIndexed { index, achievement ->
        if (index > 0) {
          // Level with the titles, clear of the badges.
          ProfileDivider(Modifier.padding(start = 72.dp))
        }
        val id = AchievementID.fromRaw(achievement.id)
        AchievementRow(achievement = achievement, badge = if (achievement.isUnlocked && id != null) playGames.achievementBadges[id] else null)
      }
    }
    if (account.isPlayGamesAccount && !playGames.isSignedOut) {
      ProfileButton(
        LPlayGames("View in Game Center"), onClick = { playGames.showAchievements() },
        systemImage = "gamecontroller.fill",
      )
    } else if (account.isLoggedIn) {
      ProfileButton(
        LPlayGames("Sign In to Game Center"), onClick = { playGames.signIn() },
        systemImage = "gamecontroller.fill", modifier = Modifier.testTag(A11y.Profile.gameCenterSignIn),
      )
    }
  }
  LaunchedEffect(Unit) { achievementManager.loadUserAchievements() }
  LaunchedEffect(earned) {
    playGames.loadAchievementBadges(
      `for` = achievementManager.achievements.filter { it.isUnlocked }.mapNotNull { AchievementID.fromRaw(it.id) })
  }
}

/// The medal's gold, lit from above: SwiftUI's `Medal.color(forPlace: 1).gradient`.
private val GoldGradient: Brush
  get() {
    val gold = Medal.color(forPlace = 1)
    return Brush.verticalGradient(listOf(gold.mix(with = Color.White, by = 0.22), gold))
  }

/// Over the achievements: their title, how many are earned, and a bar that fills as they are.
@Composable
fun AchievementHeading(modifier: Modifier = Modifier) {
  val achievementManager = LocalAchievementManager.current
  val dark = isSystemInDarkTheme()
  val earned = achievementManager.achievements.count { it.isUnlocked }
  val total = achievementManager.achievements.size
  Column(modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Row {
      ProfileText(
        L("Achievements"), Font.title2, modifier = Modifier.weight(1f).alignByBaseline(),
        design = Font.Design.serif, weight = Font.Weight.semibold, lineLimit = 1, minimumScaleFactor = 0.7,
      )
      ProfileText(
        "$earned/$total", Font.subheadline, modifier = Modifier.alignByBaseline(), weight = Font.Weight.semibold,
        color = SystemColors.secondaryLabel(dark), lineLimit = 1, monospacedDigit = true,
      )
    }
    // The iPhone's `ProgressView`: a thin round-ended line, filled so far in gold.
    val done = earned.toFloat() / maxOf(total, 1)
    Box(Modifier.fillMaxWidth().height(4.dp).clip(Capsule).background(SystemColors.systemFill(dark)).clearAndSetSemantics {}) {
      if (done > 0) Box(Modifier.fillMaxWidth(done).fillMaxHeight().background(Medal.color(forPlace = 1), Capsule))
    }
  }
}

/// One achievement: its badge, its name and what it takes, and a seal once it is earned. A secret
/// one says "???" for both until then, as Play Games hides it (Sawyer, December 2026).
@Composable
private fun AchievementRow(
  achievement: Achievement,
  /// Play Games' artwork, for one earned; nil without Play Games, or until it loads.
  badge: PlatformImage?,
) {
  val dark = isSystemInDarkTheme()
  val badgeSide = 44.0
  val state = L(if (achievement.isUnlocked) "Unlocked" else "Locked")
  Row(
    Modifier
      .fillMaxWidth()
      .semantics(mergeDescendants = true) { stateDescription = state }
      .testTag(A11y.Profile.achievement(achievement.id))
      .padding(horizontal = 14.dp, vertical = 11.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    AchievementBadge(achievement = achievement, badge = badge, side = badgeSide)
    Spacer(Modifier.width(14.dp))

    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
      ProfileText(if (achievement.isHidden) "???" else achievement.title, Font.body, design = Font.Design.serif, weight = Font.Weight.semibold)
      ProfileText(if (achievement.isHidden) "???" else achievement.description, Font.footnote, color = SystemColors.secondaryLabel(dark))
    }

    if (achievement.isUnlocked) {
      Spacer(Modifier.width(8.dp))
      // In the same gold as the trophy's disc beside it.
      Symbol("checkmark.seal.fill", size = Font.title3.size, color = Medal.color(forPlace = 1))
    }
  }
}

/// The badge's own art once earned: the app's, where the asset catalogs hold it (`AppleImages`),
/// else Play Games'; a trophy on gold while neither has come; a lock on a faint disc until it is
/// earned.
@Composable
private fun AchievementBadge(achievement: Achievement, badge: PlatformImage?, side: Double) {
  val dark = isSystemInDarkTheme()
  val art = if (achievement.isUnlocked && Platform.isInstalled) {
    AchievementID.fromRaw(achievement.id)?.badgeArt?.firstOrNull { AppleImages.has(it) }
  } else {
    null
  }
  Box(Modifier.size(side.dp).clip(CircleShape), contentAlignment = Alignment.Center) {
    when {
      art != null -> Image(art, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
      badge != null -> Image(platformImage = badge, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
      achievement.isUnlocked -> {
        Box(Modifier.fillMaxSize().background(GoldGradient))
        Symbol("trophy.fill", size = side * 0.4, color = Color.White, weight = Font.Weight.semibold)
      }
      else -> {
        Box(Modifier.fillMaxSize().background(SystemColors.quaternaryLabel(dark)))
        Symbol("lock.fill", size = side * 0.34, color = SystemColors.secondaryLabel(dark), weight = Font.Weight.semibold)
      }
    }
  }
}

/// The names the app's pictures may hold this achievement's badge under: the Game Center
/// document's own (`AchievementImage-HexMachina`, its identifiers the ids in capitals but for the
/// Great Hexcape's), or the id alone.
// ANDROID: the build brings no badges in yet (`tools/import_apple_resources.py` reads the asset
// catalogs, and the badges are in `GameCenterResources.gamekit`): until it does, Play Games'
// artwork or the trophy stands in.
private val AchievementID.badgeArt: List<String>
  get() {
    val identifier = if (this == AchievementID.greatHexcape) {
      "TheGreatHexcape"
    } else {
      rawValue.split("_").joinToString("") { part -> part.replaceFirstChar { it.uppercase() } }
    }
    return listOf("AchievementImage-$identifier", rawValue)
  }
