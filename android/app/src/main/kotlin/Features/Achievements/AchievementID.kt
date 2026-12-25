package com.owlorchard.hexchess

//
//  AchievementID.kt
//  HexChess
//
//  Unlocking an achievement meant writing two string literals that had to agree with each other —
//  the local snake_case id and Game Center's UpperCamelCase identifier — at each of twenty-odd
//  call sites. Nothing checked that a pair matched, or that either string named a real
//  achievement. One enum holds both, and `AchievementManager.unlock(_:)` does both halves.
//
//  ANDROID: Game Center's identifier gives way to Play Games', which Play Console makes up
//  ("CgkI…"), so it cannot be written here: `PlayAchievementIds` names the string resource that
//  holds each one.
//

/// Every achievement in the game.
///
/// The raw value is the local id, which is what `AchievementManager.achievements` and the
/// `ach_<id>_title` / `ach_<id>_description` string-catalog keys use, and what the server keeps.
enum class AchievementID(val rawValue: String) {
  hexceptionalWin("hexceptional_win"),
  hexMachina("hex_machina"),
  hextraPower("hextra_power"),
  hexceededHexpectations("hexceeded_hexpectations"),
  friendlyHexchange("friendly_hexchange"),
  hexcalibur("hexcalibur"),

  /// Named Hexterminator in English since December 2026. Its ids are kept: Game Center and the
  /// server know it by them.
  hexecutioner("hexecutioner"),
  hexpedition("hexpedition"),
  hextremeMeasures("hextreme_measures"),
  tacticalHexcellence("tactical_hexcellence"),
  unHexcitingFinish("un_hexciting_finish"),
  hexceptionalMorale("hexceptional_morale"),
  greatHexcape("great_hexcape"),
  hexplorer("hexplorer"),
  hexpectTheUnexpected("hexpect_the_unexpected"),
  hexhausted("hexhausted"),
  hexathon("hexathon"),
  hexperimenter("hexperimenter"),
  hexcuseMe("hexcuse_me"),
  hexcommunicated("hexcommunicated"),
  hexodus("hexodus"),
  hexistentialCrisis("hexistential_crisis"),
  closeHexcounters("close_hexcounters"),
  sixthSense("sixth_sense"),
  hextraordinary("hextraordinary"),
  seasonedHexpert("seasoned_hexpert");

  /// Whether Play Games keeps it hidden until it is earned, as Game Center does (the table in
  /// `android/tools/play_games_achievements.md`): the profile then keeps it hidden too.
  val isSecret: Boolean
    get() = when (this) {
      unHexcitingFinish, hexpectTheUnexpected, hexhausted, hexistentialCrisis, seasonedHexpert -> true
      else -> false
    }

  /// The names of the string resources that may hold Play Games' id for the same achievement
  /// (`PlayAchievementIds`), likeliest first.
  val playGamesResourceNames: List<String> get() = PlayAchievementIds.resourceNames(of = this)

  companion object {
    fun fromRaw(rawValue: String): AchievementID? = entries.firstOrNull { it.rawValue == rawValue }
  }
}

/// Where Play Games' id for each achievement is found: the NAME of a string resource, since the
/// ids themselves ("CgkI…") exist only once the achievements are made in Play Console
/// (`android/tools/play_games_achievements.md`). `PlayGamesManager` looks each up by name when it
/// reports one, and skips an achievement whose resource the app does not have, so the app builds
/// and runs without any of them.
///
/// Each is `achievement_` and the local id: `achievement_hex_machina`. Play Console's own
/// *Get resources* file names them after their English names instead, which is the same for all
/// but three, so those three are looked for under either name and the file can be pasted as it is.
object PlayAchievementIds {
  private const val prefix = "achievement_"

  /// The three whose English name is not their id, as Play Console's file would name them.
  private val consoleNames: Map<AchievementID, List<String>> = mapOf(
    AchievementID.hexecutioner to listOf("hexterminator"),
    AchievementID.greatHexcape to listOf("the_great_hexcape"),
    AchievementID.unHexcitingFinish to listOf("unhexciting_finish", "un_hexciting_finish"),
  )

  /// The resource name the table in `play_games_achievements.md` gives.
  fun resourceName(of: AchievementID): String = prefix + of.rawValue

  /// Every name the id may be under, the table's first.
  fun resourceNames(of: AchievementID): List<String> =
    (listOf(of.rawValue) + consoleNames[of].orEmpty()).distinct().map { prefix + it }
}
