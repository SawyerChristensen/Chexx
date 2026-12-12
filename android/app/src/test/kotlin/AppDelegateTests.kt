package com.owlorchard.hexchess

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// A tap that opens the app: a shortcut on the launcher's icon, the daily puzzle's reminder, a
/// notification about an online game. Each leaves the home screen what the iPhone's leaves it
/// (`QuickActionManager`), and the shortcuts are the iPhone's own quick actions.
class AppDelegateTests {
  private fun opened(action: String?, userInfo: Map<String, Any?> = emptyMap()): QuickActionManager =
    QuickActionManager().also { AppDelegate.open(action = action, userInfo = userInfo, quickActions = it) }

  @Test
  fun testEachShortcutAsksForItsOwnAction() {
    for (item in AppShortcuts.items) {
      val quickActions = opened(action = item.action.rawValue)
      assertEquals(item.action, quickActions.pendingAction)
      assertNull(quickActions.pendingGame)
    }
    assertEquals(
      listOf(QuickAction.vsCPU, QuickAction.passAndPlay, QuickAction.online), AppShortcuts.items.map { it.action },
    )
  }

  /// The iPhone's `Info.plist` lists its quick actions: the same types and titles, in its order.
  @Test
  fun testTheShortcutsAreTheIPhonesQuickActions() {
    val plist = File(repository, "HexChess/Resources/Info.plist").readText()
    val items = plist.substringAfter("<key>UIApplicationShortcutItems</key>").substringBefore("</array>")
    fun strings(key: String): List<String> =
      Regex("<key>$key</key>\\s*<string>(.*?)</string>").findAll(items).map { it.groupValues[1].replace("&amp;", "&") }.toList()

    val types = strings("UIApplicationShortcutItemType")
    assertEquals(3, types.size)
    assertEquals(types, AppShortcuts.items.map { it.action.rawValue })
    assertEquals(strings("UIApplicationShortcutItemTitle"), AppShortcuts.items.map { it.title })
    val icons = strings("UIApplicationShortcutItemIconType").map { it.removePrefix("UIApplicationShortcutIconType").lowercase() }
    assertEquals(icons, AppShortcuts.items.map { it.icon.name })
  }

  /// A title is shown in the app's language: each is a key of the catalog the iPhone's are in.
  @Test
  fun testEveryShortcutsTitleIsInTheCatalog() {
    val catalog = File(repository, "HexChess/Resources/InfoPlist.xcstrings").readText()
    for (item in AppShortcuts.items) {
      val key = "\"" + item.title.replace("&", "&") + "\" : {"
      assertTrue("${item.title} is not in InfoPlist.xcstrings", catalog.contains(key))
    }
  }

  @Test
  fun testThePuzzleRemindersTapOpensThePuzzlesTab() {
    val quickActions = opened(action = QuickAction.dailyPuzzle.rawValue)
    assertEquals(QuickAction.dailyPuzzle, quickActions.pendingAction)
    assertNull(quickActions.pendingGame)
  }

  @Test
  fun testAGamesNotificationOpensItsGame() {
    val quickActions = opened(action = GameNotification.action, userInfo = mapOf("gameId" to "ABCDEF"))
    assertEquals("ABCDEF", quickActions.pendingGame)
    assertNull(quickActions.pendingAction)
  }

  /// As the iPhone's `AppDelegate` has it: the game first, whatever else the tap says.
  @Test
  fun testAGameComesBeforeAnAction() {
    val quickActions = opened(action = QuickAction.dailyPuzzle.rawValue, userInfo = mapOf("gameId" to "ABCDEF"))
    assertEquals("ABCDEF", quickActions.pendingGame)
    assertNull(quickActions.pendingAction)
  }

  @Test
  fun testANotificationWithNoGameOpensNothing() {
    for (userInfo in listOf(mapOf("gameId" to ""), mapOf("gameId" to null), mapOf("gameId" to 7), emptyMap())) {
      val quickActions = opened(action = GameNotification.action, userInfo = userInfo)
      assertNull(quickActions.pendingGame)
      assertNull(quickActions.pendingAction)
    }
  }

  /// The launcher's own tap on the icon, and a link (`AppLinks`'s), ask nothing of the menu.
  @Test
  fun testAnyOtherIntentAsksForNothing() {
    for (action in listOf("android.intent.action.MAIN", "android.intent.action.VIEW", null, "")) {
      val quickActions = opened(action = action)
      assertNull(quickActions.pendingAction)
      assertNull(quickActions.pendingGame)
    }
  }

  @Test
  fun testEveryShortcutHasAnIconToDraw() {
    for (glyph in AppShortcuts.Glyph.entries) {
      assertTrue(glyph.name, glyph.path.startsWith("M") && glyph.path.endsWith("z"))
    }
    assertNotNull(AppShortcuts.items.firstOrNull { it.icon == AppShortcuts.Glyph.cloud })
  }

  companion object {
    /// The iOS project: four folders over its puzzles' file.
    val repository: File get() = PuzzleRemindersTests.shippedFile().absoluteFile.parentFile.parentFile.parentFile.parentFile
  }
}
