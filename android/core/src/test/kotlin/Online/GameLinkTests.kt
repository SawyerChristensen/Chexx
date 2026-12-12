package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/// A game's invite link (`GameLink`): what Share Code sends, and which links the app takes a code
/// from. The site's association file and its rewrite name the same addresses, `/hexchess/join/*`
/// (OwlOrchardWebsite's `tools/build.py`, `HEXCHESS_INVITE_PATH`).
class GameLinkTests {
  @Test
  fun testAGamesLinkIsOnTheStudiosSite() {
    assertEquals("https://owlorchard.com/hexchess/join/QWERTY", GameLink.url("QWERTY"))
  }

  @Test
  fun testTheCodeComesBackOutOfItsLink() {
    assertEquals("QWERTY", GameLink.code(from = GameLink.url("QWERTY")))
  }

  /// Typed or passed on by hand, a link may be in another case, or end in a slash.
  @Test
  fun testALinkIsReadInAnyCaseAndWithATrailingSlash() {
    assertEquals("QWERTY", GameLink.code(from = "https://owlorchard.com/hexchess/join/qwerty"))
    assertEquals("QWERTY", GameLink.code(from = "https://OwlOrchard.com/hexchess/join/QWERTY/"))
  }

  @Test
  fun testAnythingButAnInviteIsLeftAlone() {
    val others = listOf(
      "https://owlorchard.com/hex-chess",
      "https://owlorchard.com/hexchess",
      "https://owlorchard.com/hexchess/join",
      "https://owlorchard.com/hexchess/QWERTY",
      "https://owlorchard.com/hexchess/join/QWERTY/more",
      "https://owlorchard.com/hexchess/join/QWERT",
      "https://owlorchard.com/hexchess/join/QWERTYU",
      "https://owlorchard.com/hexchess/join/QWE2TY",
      "http://owlorchard.com/hexchess/join/QWERTY",
      "https://hexchess.owlorchard.com/hexchess/join/QWERTY",
      "https://pocketpoker.app/t/ABC234",
      "com.googleusercontent.apps.123:/oauth2redirect",
      "not a link at all",
      "",
    )
    for (other in others) {
      assertNull(other, GameLink.code(from = other))
    }
  }
}
