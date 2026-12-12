package com.owlorchard.hexchess

/// SwiftUI's `DynamicTypeSize`: the reader's text size setting, xSmall to the fifth accessibility
/// size, in the order iOS has them, so `>` and `<` compare as the Swift does (`textSize > .large`).
///
/// ANDROID: the app's text is drawn in points here, the same whatever the phone's own text size
/// (Tokens.kt), so the setting a screen is drawn for is always `large` — the phone design's own —
/// and is only ever stepped up or down for a bigger or smaller window (`scaled(by:)`).
/// `LocalDynamicTypeScale` is how much bigger than `large` a size draws its text (`scale`):
/// `LocalDynamicTypeScale provides size.scaled(by = x).scale` for the Swift's
/// `.dynamicTypeSize(size.scaled(by: x))`.
enum class DynamicTypeSize(
  /// Body text at this size, in points: what `scaled(by:)` steps between (Tokens.swift's
  /// `bodySizes`).
  val bodyPoints: Double,
) {
  xSmall(14.0), small(15.0), medium(16.0), large(17.0), xLarge(19.0), xxLarge(21.0), xxxLarge(23.0),
  accessibility1(28.0), accessibility2(33.0), accessibility3(40.0), accessibility4(47.0), accessibility5(53.0);

  /// The size whose body text is nearest this one's times `scale`, as a proportion: `large` for a
  /// scale of 1, xxxLarge for 1.4, the first accessibility size for 1.6. This size itself for a
  /// scale of 1, or near it (Tokens.swift's `DynamicTypeSize.scaled(by:)`).
  fun scaled(by: Double): DynamicTypeSize {
    if (by == 1.0 || by <= 0) return this
    val wanted = bodyPoints * by
    return entries.minBy { kotlin.math.abs(kotlin.math.ln(it.bodyPoints / wanted)) }
  }

  /// How much bigger than at `large` this size draws text: what `LocalDynamicTypeScale` holds.
  val scale: Double get() = bodyPoints / large.bodyPoints
}
