package com.owlorchard.hexchess

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext

/// What the game-over card's Share sends: the game's link, alone (`SharedGame`). In a message the
/// link is one bubble, with a picture of the finished board and how the game ended for its title:
/// the link's own preview, which the studio's site draws from the link
/// (`Backend/cloudflare/src/share`), as it shows one card for every invitation. Before that the
/// app sent a picture of its own, a line of words and the link, which arrived as three things
/// (Sawyer, December 2026: "why dont we just send a link that has a picture built in").
///
/// A link, so that it opens the app wherever the app is, and a page of the site anywhere else.
///
/// ANDROID: the system's share sheet is `Intent.ACTION_SEND` through `Intent.createChooser`, with
/// the link as its text and `subject` for a mail. The sheet leaves nothing out (`unwanted`), and
/// needs nowhere to open from, so `ShareAnchor` only holds what starts it and has no `Marker`.
data class GameShare(
  val link: String,
  /// The app's name and the variant's: a mail's subject.
  val subject: String,
) {
  /// The intent the share sheet is opened with.
  fun intent(): Intent = Intent.createChooser(
    Intent(Intent.ACTION_SEND).apply {
      type = "text/plain"
      putExtra(Intent.EXTRA_TEXT, link)
      putExtra(Intent.EXTRA_SUBJECT, subject)
    },
    null,
  )
}

/// Opens the share sheet: from the activity the card's Share is in.
class ShareAnchor(private val context: Context) {
  fun open(share: GameShare) {
    val sheet = share.intent()
    if (context !is Activity) sheet.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
      context.startActivity(sheet)
    } catch (_: Exception) {
      // Nothing on the phone takes a link: nothing to open.
    }
  }
}

@Composable
fun rememberShareAnchor(): ShareAnchor {
  val context = LocalContext.current
  // The card is in a dialog, whose context is a wrapper round the activity's.
  return remember(context) { ShareAnchor(context.activity() ?: context) }
}

/// The activity a view is in, if it is in one.
private tailrec fun Context.activity(): Activity? = when (this) {
  is Activity -> this
  is ContextWrapper -> baseContext.activity()
  else -> null
}
