package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

// Searchable list of countries, shown as a sheet from the Profile screen.
//
// ANDROID: a `ModalBottomSheet`, the system's own sheet here, with the iPhone's page in it: Cancel
// and the title across the top, the search field under them where the iPhone's is in its bar, and
// the countries in one grouped card. The Swift's `selection` binding is `selection` and `select`;
// its `dismiss` is handed in too.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CountryPickerSheet(
  countries: List<Country>,
  selection: Country?,
  select: (Country) -> Unit,
  dismiss: () -> Unit,
) {
  var searchText by remember { mutableStateOf("") }
  val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
  val scope = rememberCoroutineScope()
  val close: () -> Unit = { scope.launch { sheet.hide() }.invokeOnCompletion { dismiss() } }

  ModalBottomSheet(
    onDismissRequest = dismiss,
    sheetState = sheet,
    // A grouped list's page, as the iPhone's sheet is.
    containerColor = SystemColors.systemGroupedBackground(isSystemInDarkTheme()),
  ) {
    CountryPickerPage(
      countries = countries, selection = selection, searchText = searchText, onSearch = { searchText = it },
      select = {
        select(it)
        close()
      },
      cancel = close,
      modifier = Modifier.fillMaxHeight(0.92f),
    )
  }
}

/// What the sheet holds, which a preview draws alone.
@Composable
internal fun CountryPickerPage(
  countries: List<Country>,
  selection: Country?,
  searchText: String,
  onSearch: (String) -> Unit,
  select: (Country) -> Unit,
  cancel: () -> Unit,
  modifier: Modifier = Modifier,
) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  val tint = theme.words(dark = dark)

  /// "None" above the list, until the player searches it.
  val filteredCountries = remember(searchText, countries) {
    val query = searchText.trim()
    if (query.isEmpty()) listOf(Country.noFlag) + countries else countries.filter { it.localizedName.contains(query, ignoreCase = true) }
  }

  Column(modifier) {
    // The navigation bar: Cancel at its start, the title in its middle.
    Box(Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
      ProfileText(
        L("Cancel"), Font.body, color = tint, lineLimit = 1,
        modifier = Modifier.align(Alignment.CenterStart).clip(Capsule).clickable(role = Role.Button, onClick = cancel).padding(vertical = 8.dp),
      )
      ProfileText(L("Country"), Font.headline, modifier = Modifier.align(Alignment.Center), lineLimit = 1)
    }

    // The search field: a magnifying glass and what is typed, on the system's faint fill.
    val words = TextStyle(color = SystemColors.label(dark), fontSize = Font.body.size.sp)
    BasicTextField(
      value = searchText,
      onValueChange = onSearch,
      modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
      textStyle = words,
      singleLine = true,
      cursorBrush = SolidColor(tint),
      keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Search),
      decorationBox = { field ->
        Row(
          Modifier.background(SystemColors.tertiarySystemFill(dark), RoundedRectangle(10.0)).heightIn(min = 36.dp).padding(horizontal = 8.dp),
          horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
          MagnifyingGlass(color = SystemColors.secondaryLabel(dark))
          Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (searchText.isEmpty()) {
              // The phone's own word for it, in its language.
              ProfileText(stringResource(android.R.string.search_go), Font.body, color = SystemColors.secondaryLabel(dark), lineLimit = 1)
            }
            field()
          }
        }
      },
    )

    // The countries, in one card with a hairline between rows, as a grouped list's.
    LazyColumn(
      Modifier.fillMaxWidth().weight(1f).padding(horizontal = 16.dp),
      contentPadding = PaddingValues(top = 8.dp, bottom = 24.dp),
    ) {
      itemsIndexed(filteredCountries, key = { _, country -> country.code }) { index, country ->
        val last = filteredCountries.lastIndex
        val top = if (index == 0) 20.dp else 0.dp
        val bottom = if (index == last) 20.dp else 0.dp
        Column(
          Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(topStart = top, topEnd = top, bottomEnd = bottom, bottomStart = bottom))
            .background(SystemColors.secondarySystemGroupedBackground(dark))
            .clickable(role = Role.Button) { select(country) },
        ) {
          Row(
            Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(horizontal = 16.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
          ) {
            ProfileText(name(of = country), Font.body, modifier = Modifier.weight(1f))
            if (country == selection) Symbol("checkmark", size = Font.body.size, color = tint, weight = Font.Weight.semibold)
          }
          if (index != last) {
            ProfileDivider(Modifier.padding(start = 16.dp))
          }
        }
      }
    }
  }
}

/// The search field's glass: Material's, at the field's size.
@Composable
private fun MagnifyingGlass(color: Color) {
  InkedSymbol("magnifyingglass", reach = 15.0, color = color)
}

private fun name(of: Country): String = if (of == Country.noFlag) L("None") else "${of.emoji} ${of.localizedName}"
