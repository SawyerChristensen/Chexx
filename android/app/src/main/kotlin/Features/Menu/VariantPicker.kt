package com.owlorchard.hexchess

import androidx.compose.runtime.Composable

/// Which game a new one is, in the single-player and Pass & Play menus: Gliński's or another
/// variant, under the caption "Variant". Lists `Variant.all`, so a new variant appears here by
/// itself, and nothing shows, caption included, while there is only one.
///
/// Switching is off for now, as on the iPhone: nothing shows, and every new game is Gliński's. To
/// turn it back on, uncomment the lines here and in `PassAndPlayMenu.offersAChoice`, as the Swift's
/// `VariantPicker` says.
@Composable
fun VariantPicker() {
  // var variant by rememberSetting(SettingsKey.variant, default = Variant.glinski.id.rawValue)
  // if (Variant.all.size > 1) {
  //   MenuOption(L("Variant")) {
  //     MenuPicker(selection = variant, onSelect = { variant = it }, options = Variant.all.map { it.id.rawValue },
  //       modifier = Modifier.testTag(A11y.Menu.variantPicker)) { id -> Variant.withID(Variant.ID(id))?.localizedName ?: id }
  //   }
  // }
}

object VariantPicker {
  /// The variant a new game is played in: Gliński's.
  @Suppress("UNUSED_PARAMETER")
  fun chosen(`in`: UserDefaults): Variant = Variant.glinski
  // defaults.string(SettingsKey.variant)?.let { Variant.withID(Variant.ID(it)) } ?: Variant.glinski
}
