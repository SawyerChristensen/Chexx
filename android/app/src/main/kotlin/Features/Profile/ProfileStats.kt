package com.owlorchard.hexchess

import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/// The player's rating and the country they represent, in one slim card: two cells either side of
/// a hairline, each a small heading over a single line. The country's cell opens the list of
/// countries. A tap on the rating's opens the leaderboard, as the main menu's trophy does: an extra,
/// not a button (Sawyer, December 2026), so nothing marks it as one or says so, not to TalkBack
/// either.
@Composable
fun ProfileStats(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  val dark = isSystemInDarkTheme()
  var showsLeaderboard by remember { mutableStateOf(false) }
  var showsCountryPicker by remember { mutableStateOf(false) }

  /// The account's flag, which may arrive while the page is up: the server's, or the device's
  /// for a player who has chosen none.
  val selection = if (account.country == Country.noFlag.code) Country.noFlag else Country.withCode(account.country)

  Row(modifier.fillMaxWidth().profileCard().height(IntrinsicSize.Min)) {
    // account.elo is kept fresh without a server round trip on every appearance: Account
    // syncs it once per launch, and an online game updates it the moment it ends.
    StatCell(
      title = L("Elo Rating"),
      modifier = Modifier.pointerInput(Unit) { detectTapGestures { showsLeaderboard = true } }
        .testTag(A11y.Profile.rating),
    ) {
      ProfileText(
        account.elo.toString(), Font.title3, design = Font.Design.serif, weight = Font.Weight.bold,
        lineLimit = 1, monospacedDigit = true,
      )
    }

    // SwiftUI's `Divider`, clear of the card's top and bottom.
    ProfileDivider(Modifier.padding(vertical = 12.dp), vertical = true)

    // A list sheet (not a menu), because a 200-item menu is unwieldy on large screens.
    StatCell(
      title = L("Representing"),
      modifier = Modifier.clickable(role = Role.Button) { showsCountryPicker = true }.testTag(A11y.Profile.country),
    ) {
      Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        CountryName(selection, Modifier.weight(1f, fill = false))
        // Inside the value, so that the pair stays in the middle of the cell.
        Symbol("chevron.forward", size = Font.caption2.size, color = SystemColors.tertiaryLabel(dark), weight = Font.Weight.bold)
      }
    }
  }

  if (showsLeaderboard) {
    LeaderboardView(dismiss = { showsLeaderboard = false })
  }
  if (showsCountryPicker) {
    CountryPickerSheet(
      countries = Country.sortedByName,
      selection = selection,
      select = { account.setCountry(it.code) },
      dismiss = { showsCountryPicker = false },
    )
  }
}

@Composable
private fun CountryName(selection: Country?, modifier: Modifier = Modifier) {
  when (selection) {
    Country.noFlag -> ProfileText(L("None"), Font.headline, modifier, design = Font.Design.serif, lineLimit = 1)
    null -> ProfileText(
      L("Country"), Font.headline, modifier, design = Font.Design.serif,
      color = SystemColors.secondaryLabel(isSystemInDarkTheme()), lineLimit = 1,
    )
    else -> Row(modifier, horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
      ProfileText(selection.emoji, Font.title3, lineLimit = 1)
      ProfileText(
        selection.localizedName, Font.headline, Modifier.weight(1f, fill = false), design = Font.Design.serif,
        lineLimit = 1, minimumScaleFactor = 0.7,
      )
    }
  }
}

/// A small heading in capitals over a value on one line, both in the middle of the cell, which
/// is half the card wide and is all of it to press.
@Composable
private fun RowScope.StatCell(title: String, modifier: Modifier = Modifier, value: @Composable () -> Unit) {
  Column(
    modifier.weight(1f).fillMaxHeight().semantics(mergeDescendants = true) {}.padding(horizontal = 10.dp, vertical = 10.dp),
    verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    ProfileText(
      title.uppercase(AppleStrings.locale), Font.caption2, weight = Font.Weight.semibold,
      color = SystemColors.secondaryLabel(isSystemInDarkTheme()), alignment = TextAlign.Center,
      lineLimit = 1, minimumScaleFactor = 0.8, tracking = 0.8,
    )
    value()
  }
}
