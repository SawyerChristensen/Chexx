package com.owlorchard.hexchess

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp

// The launcher's shortcuts and a notification's icon, to look at:
// `tools/preview.sh AppShortcutsPreviewKt.AppShortcutsPreview /tmp/shortcuts.png 900`.

/// Each shortcut's icon as a launcher shows it, under a circle over the middle 72 dp of its 108,
/// at a launcher's size, in each theme; and under them the king a notification has in the
/// status bar, on a dark bar and a light one.
@Preview
@Composable
fun AppShortcutsPreview() {
  val context = LocalContext.current
  val density = LocalDensity.current.density
  HexChessTheme {
    Column(
      Modifier.background(MaterialTheme.colorScheme.background).padding(24.dp),
      verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
      for (theme in AppTheme.all) {
        Row(horizontalArrangement = Arrangement.spacedBy(28.dp), verticalAlignment = Alignment.CenterVertically) {
          for (item in AppShortcuts.items) {
            val icon = remember(theme, item) { AppShortcuts.icon(item.icon, theme = theme, density = density).asImageBitmap() }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
              // What a round launcher shows of it: the middle two thirds.
              Box(Modifier.size(48.dp).clip(CircleShape), contentAlignment = Alignment.Center) {
                Image(icon, contentDescription = null, modifier = Modifier.requiredSize(72.dp))
              }
              Text(item.title, style = MaterialTheme.typography.labelMedium)
            }
          }
        }
      }
      val king = remember { NotificationIcon.king(context)?.asImageBitmap() }
      Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        for (bar in listOf(Color.Black, Color.White)) {
          Box(Modifier.background(bar).padding(8.dp)) {
            if (king != null) {
              Image(king, contentDescription = null, modifier = Modifier.size(24.dp), colorFilter = ColorFilter.tint(if (bar == Color.Black) Color.White else Color.Black))
            } else {
              Text("no king", color = Color.Red)
            }
          }
        }
      }
    }
  }
}
