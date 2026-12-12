package com.owlorchard.hexchess

import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

/// SwiftUI's `ProgressView()` with nothing to count: the system's spinner, in the colour its
/// `tint` gives it.
///
///     ProgressView().tint(.black)        ProgressView(tint = Color.black)
///
/// The size iOS draws it at where nothing says otherwise: 20 points across, which is what the
/// buttons it stands in for a moment are laid out round.
///
/// ANDROID: Material's indeterminate circular progress indicator, its stroke in proportion to the
/// 20 points. With animations removed it's held still, three quarters round, as the phone asks.
@Composable
fun ProgressView(modifier: Modifier = Modifier, tint: Color = Color.gray) {
  val still = LocalReduceMotion.current
  val framed = modifier.size(ProgressViewMeasures.side.dp).semantics { progressBarRangeInfo = ProgressBarRangeInfo.Indeterminate }
  if (still) {
    CircularProgressIndicator(progress = { 0.75f }, modifier = framed, color = tint, strokeWidth = ProgressViewMeasures.stroke.dp, trackColor = Color.clear, strokeCap = StrokeCap.Round)
  } else {
    CircularProgressIndicator(modifier = framed, color = tint, strokeWidth = ProgressViewMeasures.stroke.dp, trackColor = Color.clear, strokeCap = StrokeCap.Round)
  }
}

private object ProgressViewMeasures {
  /// Across the spinner, in points.
  const val side = 20.0
  /// Material's stroke (4 on its 40-point indicator), at the spinner's size.
  const val stroke = 2.5
}
