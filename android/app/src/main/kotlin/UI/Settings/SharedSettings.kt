package com.owlorchard.hexchess

import android.content.SharedPreferences
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf

/// The settings the iOS app and its iMessage app both show, and both change: the theme, Show Legal
/// Moves, Show Coordinates, Low Motion and Sound Effects.
///
/// On the iPhone they are kept in the App Group's defaults. Android has no App Group and no
/// iMessage app: they are kept in `UserDefaults.standard`, under the same names. Every other key
/// the app owns is a `SettingsKey`, in the app.
///
/// The port, for a view (it is drawn again when the setting changes, wherever it was changed):
///
///     @AppStorage(.highlightEnabled) var highlight     var highlight by rememberSetting(SharedSetting.highlightEnabled)
///     @AppStorage(.theme) var theme: AppTheme           var theme by rememberTheme()
///     UserDefaults.appGroup.isOn(.soundEffectsEnabled)  UserDefaults.standard.isOn(SharedSetting.soundEffectsEnabled)
///
/// A case's `name` is Kotlin's own, which is the Swift's raw value, letter for letter.
enum class SharedSetting(val rawValue: String) {
  /// What the board and what goes with it are drawn in, an `AppTheme` id. Beige until another is
  /// chosen (`ChosenTheme`).
  theme("theme"),

  /// Dots on the tiles a picked-up piece may go to. 1.x's name.
  highlightEnabled("highlightEnabled"),

  /// The files' letters and the ranks' numbers round the board's edge.
  coordinatesEnabled("coordinatesEnabled"),
  lowMotionEnabled("lowMotionEnabled"),
  soundEffectsEnabled("soundEffectsEnabled");

  /// What a switch shows until it is first changed. The theme is no switch.
  val isOnByDefault: Boolean
    get() = when (this) {
      highlightEnabled, coordinatesEnabled, soundEffectsEnabled -> true
      lowMotionEnabled, theme -> false
    }

  companion object {
    val allCases: List<SharedSetting> get() = entries

    /// The App Group the iOS app and its iMessage app are both in. Nothing on Android is kept
    /// under it.
    const val appGroup = "group.SawyerChristensen.Chexx"

    /// Copies what the app kept in its own defaults to the shared ones. A setting already there is
    /// left alone. On Android the two are one, and this does nothing.
    fun bringOver(from: UserDefaults, to: UserDefaults) {
      val old = from
      val shared = to
      if (old === shared) return
      for (setting in entries) {
        if (shared.`object`(forKey = setting.name) != null) continue
        val value = old.`object`(forKey = setting.name) ?: continue
        shared.set(value, forKey = setting.name)
      }
    }
  }
}

/// Where the shared settings are kept. Android has no App Group: the app's own.
val UserDefaults.Companion.appGroup: UserDefaults get() = standard

/// A shared switch: `isOnByDefault` until it is first changed.
fun UserDefaults.isOn(setting: SharedSetting): Boolean = try {
  (`object`(forKey = setting.name) as? Boolean) ?: setting.isOnByDefault
} catch (_: Exception) {
  // No preferences to read (a `@Preview`).
  setting.isOnByDefault
}

/// A shared switch, for a view to show and change: `var highlight by rememberSetting(.highlightEnabled)`.
/// Whatever reads it is drawn again when it changes, whoever changed it.
@Composable
fun rememberSetting(setting: SharedSetting): MutableState<Boolean> = SharedSettings.switch(setting)

/// The theme chosen, for a view to show and change: `var theme by rememberTheme()`. An id this
/// version does not know reads as beige.
@Composable
fun rememberTheme(): MutableState<AppTheme> = SharedSettings.themeState

/// The shared settings as snapshot state, so that a composable reading one is drawn again when it
/// changes. A change is written to `UserDefaults.standard` at once; one written there directly
/// (`UserDefaults.standard.set(false, forKey = SharedSetting.soundEffectsEnabled.name)`) is heard
/// here too.
object SharedSettings {
  private val switches: Map<SharedSetting, StoredSwitch> =
    SharedSetting.entries.filter { it != SharedSetting.theme }.associateWith { StoredSwitch(it) }

  /// The theme chosen: read it anywhere, set it to choose another.
  val themeState: MutableState<AppTheme> = StoredTheme()
  var theme: AppTheme
    get() = themeState.value
    set(value) {
      themeState.value = value
    }

  fun switch(setting: SharedSetting): MutableState<Boolean> =
    switches[setting] ?: error("The theme is no switch: rememberTheme()")

  /// Whether a shared switch is on. Read in a composable, it is drawn again on a change.
  fun isOn(setting: SharedSetting): Boolean = switch(setting).value

  fun set(setting: SharedSetting, isOn: Boolean) {
    switch(setting).value = isOn
  }

  /// Kept, since preferences hold their listeners weakly.
  private var listener: SharedPreferences.OnSharedPreferenceChangeListener? = null

  init {
    // What is written past this object, straight to `UserDefaults.standard`, which keeps its
    // preferences under this name (`Platform/UserDefaults.kt`).
    if (Platform.isInstalled) {
      try {
        val heard = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
          val setting = SharedSetting.entries.firstOrNull { it.name == key }
          if (setting == SharedSetting.theme) (themeState as StoredTheme).read() else if (setting != null) switches[setting]?.read()
        }
        Platform.context.getSharedPreferences("UserDefaults", 0)?.registerOnSharedPreferenceChangeListener(heard)
        listener = heard
      } catch (_: Exception) {
      }
    }
  }
}

private class StoredSwitch(private val setting: SharedSetting) : MutableState<Boolean> {
  private val state = mutableStateOf(UserDefaults.standard.isOn(setting))

  fun read() {
    state.value = UserDefaults.standard.isOn(setting)
  }

  override var value: Boolean
    get() = state.value
    set(value) {
      if (state.value == value) return
      state.value = value
      try {
        UserDefaults.standard.set(value, forKey = setting.name)
      } catch (_: Exception) {
      }
    }

  override operator fun component1(): Boolean = value
  override operator fun component2(): (Boolean) -> Unit = { value = it }
}

private class StoredTheme : MutableState<AppTheme> {
  private val state = mutableStateOf(AppTheme.chosen(UserDefaults.standard))

  fun read() {
    state.value = AppTheme.chosen(UserDefaults.standard)
  }

  override var value: AppTheme
    get() = state.value
    set(value) {
      if (state.value == value) return
      state.value = value
      try {
        UserDefaults.standard.set(value.rawValue, forKey = SharedSetting.theme.name)
      } catch (_: Exception) {
      }
    }

  override operator fun component1(): AppTheme = value
  override operator fun component2(): (AppTheme) -> Unit = { value = it }
}
