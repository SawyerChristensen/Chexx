# Porting Hex Chess to Android

The Android app is a port of the iOS app, version 2.0, file for file. **The Swift is the
specification**: when the two disagree, the Swift is right. `CLAUDE.md` at the top of the
repository describes the iOS app and why things are as they are; read the parts about what you are
porting. This says how a Swift file becomes a Kotlin one, written so that several agents can port
different files at once and have the pieces fit. (Pocket Poker's Android app,
`~/Documents/PocketPoker/android`, was ported the same way and is a place to look for how
something was done; never edit it.)

## 1. Ground rules

- **Port, don't redesign the logic.** Same types, same names, same numbers, same behaviour. Rules,
  the CPU, the formats, what goes over the wire and over Bluetooth are exact: an Android phone and
  an iPhone play each other.
- **One Swift file, one Kotlin file, same name**, in the mirrored folder (§2). A type, function or
  property keeps its Swift name and its argument labels (as Kotlin named arguments), so a file that
  isn't ported yet can be called from one that is, by the name it will have. **Call other files'
  code with named arguments** wherever there is more than one: it is what makes two agents' files fit.
- **Carry the comments over.** The Swift's doc comments say why things are as they are. Keep them
  (as `///`), reworded only where the port differs.
- **One package: `com.owlorchard.hexchess`.** Every file starts `package com.owlorchard.hexchess`,
  wherever it lives, like a Swift module. Nothing in the app imports anything else of the app's.
- **What can't be ported** (an Apple-only API) is left out or stubbed with the same name, doing the
  least harmful thing, with a comment starting `// ANDROID:` saying what is missing. List each in
  your report.
- **Only write the files you were given.** If a file you depend on lacks something, work round it
  in your own file and say so in your report. Never edit `gradle/libs.versions.toml`, a
  `build.gradle.kts`, `AndroidManifest.xml` or `Platform/` in the real folder: say what you need.
  (In your own workspace you may, to keep going.)
- A Kotlin source file stays under 400 lines, as the Swift does.

## 2. Where files go

| Swift | Kotlin |
|---|---|
| `HexChessKit/Core/<path>/X.swift` | `android/core/src/main/kotlin/Core/<path>/X.kt` |
| `HexChessKit/Engine/X.swift` | `android/core/src/main/kotlin/Engine/X.kt` |
| `HexChessKit/Formats/X.swift` | `android/core/src/main/kotlin/Formats/X.kt` |
| the server's wire and client (`OnlineWire`, `AccountWire`, `HexChessAPI`, `GameSocket`, `WorkerServer`, `OnlineServer`, `InMemoryServer`, `Elo`, …) | `android/core/src/main/kotlin/Online/X.kt` |
| `HexChessKit/UI/<path>/X.swift` | `android/app/src/main/kotlin/UI/<path>/X.kt` |
| `HexChess/<path>/X.swift` | `android/app/src/main/kotlin/<path>/X.kt` |
| Android's own plumbing, with no Swift original | `android/app/src/main/kotlin/Platform/` |
| tests `Tests/<Module>/XTests.swift` | `android/core/src/test/kotlin/<Module>/XTests.kt` (JUnit 4), or `android/app/src/test/kotlin/` |

`:core` is plain Kotlin on the JVM (no Android, no Compose), so its tests run on this Mac in
seconds. `:app` sees everything in `:core`. Tests read the iOS project's own fixtures from where
they are (`Tests/Support/Fixtures`, `Tests/Support/Wire`, `Backend/cloudflare/test/fixtures`): the
repository's root is the system property `hexchess.repo` in a test (falls back to walking up from
the working directory until a folder holds `Package.swift`). Never copy a fixture.

## 3. Swift to Kotlin

| Swift | Kotlin |
|---|---|
| `struct` (a value) | `data class` with `val`s; change by `copy(…)`. A struct the Swift mutates in place a lot (the board, a position, the search's tables) is a class with `var`s and a `copy()`: then copy it wherever the Swift assigns it |
| `enum X: String, CaseIterable` | `enum class X(val rawValue: String)`, cases keep their lower-case names; `X.allCases` → `X.entries`; `X(rawValue:)` → a `companion fun fromRaw(…): X?` |
| `enum` with associated values | `sealed class` / `sealed interface` |
| `enum Namespace { static … }` | `object Namespace` |
| `static let` / `static func` | `companion object` members |
| `extension T { … }` | extension functions and properties |
| `protocol` | `interface` |
| `Int` | `Int`, unless it can pass 2³¹ (node counts, hashes, anything from the clock): then `Long`. `UInt64` is `ULong`, with the same wrapping arithmetic (`&*`, `&+`, shifts): a Zobrist key or a generator must come out bit for bit |
| `UInt8`, `Int8`, `UInt16` in tables | the Kotlin type that keeps the arithmetic right (`Int` is fine when nothing wraps); `[UInt8]` hot tables are `ByteArray`/`IntArray`, not `List` |
| `Double`, `CGFloat`, `TimeInterval` | `Double` |
| `Date` | seconds since 1970 as a `Double` (`System.currentTimeMillis() / 1000.0`) |
| `[T]`, `[K: V]`, `Set<T>` | `List<T>`, `Map<K, V>`, `Set<T>` (mutable ones where the Swift mutates) |
| `T?`, `guard let`, `if let` | `T?`, `?: return`, `?.let` |
| `Codable` | `@Serializable` (kotlinx.serialization), **the same JSON, key for key** |
| `throws`, a `FormatError` | an exception class of the same name |
| `async` / `await`, `Task { }`, `Task.sleep`, an `actor` | `suspend`, `scope.launch { }`, `delay`; an actor is a class whose work runs on its own single thread (`Dispatchers.Default.limitedParallelism(1)`) |
| `@MainActor` | the main thread; `withContext(Dispatchers.Main)` to get there |
| `SeededGenerator` | the same, in `core/…/Core/SeededGenerator.kt`: it must draw exactly what Swift's draws |
| `String(localized: "…")`, a `Text("…")` literal, `LocalizedStringKey`, `Strings.x` | `L("…")` (`core/…/Platform/Localization.kt`). It reads the iOS string catalogs, in every language the iPhone has. Interpolations become the catalog's specifiers: `"\(count) moves"` → `L("%lld moves", count)`, `"\(name) wins"` → `L("%@ wins", name)`. Look the key up in the `.xcstrings` file to be sure of it. `Text(verbatim:)` and `Text(someVariable)` are not localized |
| `UserDefaults.standard`, `@AppStorage(SettingsKey.x.name)` | `UserDefaults.standard` (`Platform/UserDefaults.kt`), the same keys. Android has no App Group: a `SharedSetting` is kept in `UserDefaults.standard` too |
| `#if DEBUG` | `if (BuildConfig.DEBUG)` |
| launch arguments (`-uiTesting`, `-serverURL …`) | `LaunchArguments.contains("-uiTesting")`, `LaunchArguments.argument(after = "-serverURL")`: extras on the starting intent, `adb shell am start -n com.owlorchard.hexchess/.MainActivity --ez uiTesting true --es serverURL http://10.0.2.2:8787/v1` |
| `os.Logger`, `print` | `android.util.Log` (in `:core`, nothing) |
| `fatalError`, `precondition` | `error(…)`, `require(…)` |
| `#if os(macOS)`, `#if targetEnvironment(macCatalyst)`, anything for the Mac alone | left out |

**Value semantics are the thing to watch.** Swift structs and arrays are copied on assignment;
their Kotlin counterparts are shared. Where the Swift writes `var b = a` and then changes `b`, the
Kotlin needs `a.copy()` (or `toMutableList()`). `.rounded()` rounds a half away from zero and
`kotlin.math.round` rounds it to even: write `if (x < 0) ceil(x - 0.5) else floor(x + 0.5)`.
A Kotlin enum already has `name` and `ordinal`: a Swift enum's own `name` property is ported as
`title` (say so in the file's header comment).

## 4. The app: the iPhone's look, in an Android frame

Sawyer, at the start (December 2026): *"an android native version of this app that an android user
would recognize as premium… It doesn't have to be anything crazy, just make it look nice."* The
first build took that as Material 3 throughout: rounded buttons, small outlined icons, a warm
off-white page. Sawyer, on seeing it (11 December 2026): *"the corner icons look incredibly small,
the tab bar icons look small, and the custom button outline we made for forward and back buttons
are not implemented, or in View Board, New Game, etc. It's good we have a simple implementation
now, but now let's spend time upgrading it."*

**So the Swift is the specification for the look too.** A page looks as it does on an iPhone:

- **Every size, shape, font, colour, padding and shadow is the Swift's, number for number.** Points
  are dp and font sizes are sp, one for one. Where a Kotlin file says "on Android this is
  Material's…", that is the old direction: put the iPhone's back.
- **The hexagon-ended shape** (`HexagonEdgeRectangleShape`) is the app's own: the menu's buttons
  (`MenuButtonLabel`, `MenuButtonFace`: 66 tall, serif 30 and 24), the pickers, a game's step
  buttons and its flag and arrow, the game-over card's buttons, the puzzle's Hint and Show next
  move, a player's note, the leaderboard's own row. Never a rounded Material button in their place.
- **Lettering.** `design: .serif` is `FontFamily.Serif` (`Font.system(size, weight, Font.Design.serif)`
  has it); everything else is the phone's own face. Sizes and weights are the Swift's.
- **Every icon is one of Google's Material icons, large.** None is Apple's, and none is drawn to
  look like one of Apple's SF Symbols (Sawyer, 11 December 2026: "just use the android system
  icons so we dont get in trouble with apple"). Apple licenses its symbols "solely for the
  purpose of developing Applications for Apple-branded products", and forbids them, or pictures
  "substantially or confusingly similar", in app icons and logos (Xcode and Apple SDKs
  Agreement, §2.10). The first restyle drew twenty-five icons by hand to the iPhone's
  proportions, measured off screenshots; all were replaced. A view still asks by the name the
  Swift gives (`Symbol("trophy.fill", size = …)`), and `Platform/Symbols.kt` says which Rounded
  Material icon stands for it: add a name there, never a drawing. Where a page wants an icon at
  an exact size it asks by its ink (`InkedSymbol`, `HomeGlyph`, `GameSymbol`). The sizes are
  still the iPhone's large ones, not Material's 24 dp: the corner's trophy and gear about 44
  points across. Android's own where the two differ: the way back is an arrow, Share is three
  joined dots, the Play tab a game controller and the winner's mark a cup (Material has no
  crown). A custom symbol in the iPhone's asset catalogs (a `.symbolset`) is left out of the
  build unless `tools/import_apple_resources.py` names it in `OWN_SYMBOLS`, which is only for a
  drawing wholly the app's own: most are one of Apple's, changed a little.
- **Colours.** The page is white, or in dark mode Android's own very dark grey, not the iPhone's
  black (`MenuBackground`, `HexChessColors.page`: Sawyer, December 2026, the look need not match
  the iPhone where Android users expect otherwise; ask for the page's colour, never `Color.Black`).
  A system colour the Swift names (`Color(.systemGray6)`, `.secondary`, `Color(.separator)`) is
  `SystemColors.systemGray6(dark)`, `.secondaryLabel(dark)`, `.separator(dark)`
  (`Design/SystemColors.kt`): the iPhone's values. The theme's are `LocalAppTheme.current`.
  Never hard-code a colour a theme holds.
- **What stays Android's**, and only this: the tab bar is along the bottom of a phone and a rail
  where the window is wide, flat on the page's colour, with four of Material's icons, filled and
  large, the chosen one in the accent (`HomeView`, `HomeTabBar.reach`), and it stays flat: no floating
  capsule as the iPhone's glass one (Sawyer, 11 December 2026); the page in dark mode is
  Android's very dark grey; the system's back gesture (`BackHandler`) beside the corner's chevron;
  the system's share sheet, keyboard and permission prompts. Liquid Glass is not rebuilt: where
  the iPhone has a glass circle (a close button), draw a plain circle in the raised colour with a
  hairline and a soft shadow.
- **The board, the pieces and everything drawn on them are the iPhone's**, as they were from the
  start: tints, dots, stars, the capture glow, coordinates, a piece's lift, wobble and glide, the
  checkmate topple, the promotion picker.
- **Reference pictures** of the iPhone app are not kept: take them when a page is compared. Boot
  a simulator, mute it, install the iPhone build and start it offline (`xcrun simctl launch
  <udid> SawyerChristensen.Chexx -uiTesting`, never the simulator tool's own launch; `CLAUDE.md`),
  then `xcrun simctl io <udid> screenshot`. Render your own page (`tools/preview.sh`, or the
  emulator through `tools/run-offline.sh`) and put the two side by side: that, not the code
  compiling, is the check. What is compared is the layout, the shapes, the lettering and the
  sizes; the icons are Google's and are not meant to match.
- **The theme** is `HexChessTheme` (`Design/Theme.kt`): a Material `ColorScheme` made from the
  chosen `AppTheme` (beige, green, blue: `UI/Board/AppTheme.kt`), light and dark with the phone,
  for what is Material's. No dynamic colour: the app's themes are its identity.
- **Views.** `struct Foo: View` → `@Composable fun Foo(…, modifier: Modifier = Modifier)`, same
  name, stored properties as parameters in the Swift's order. `@State` → `remember {
  mutableStateOf }`. An `@Observable` class → a class whose properties are `var x by
  mutableStateOf(…)`. `@Environment(\.appTheme)` → `LocalAppTheme.current`; an environment object
  → a `CompositionLocal` named `Local` + the type, declared beside the class.
  `ZStack/VStack/HStack` → `Box/Column/Row`. Points are dp, one for one; text sizes are sp at the
  phone's sizes (`.headline` 17 semibold, `.body` 17, `.subheadline` 15, `.footnote` 13,
  `.caption` 12, `.title` 28, `.title2` 22, `.title3` 20, `.largeTitle` 34).
  `.task`/`.onAppear` → `LaunchedEffect`. `GeometryReader` → `BoxWithConstraints`.
- **Already there** (`app/src/main/kotlin/Platform/`, read the headers before you start):
  `L("key", args…)`; `Image("white_king", modifier)` and `AppleImages.named("white_king")` (the
  iOS asset catalogs by the Swift's names: the twelve pieces, `white_king_logo`, `LaunchGrid`,
  `google_logo`); sounds are assets `apple/sounds/<name>.wav|mp3` (`.caf` became `.wav`), the daily
  puzzles `apple/files/DailyPuzzles.json`; `UserDefaults`; `LaunchArguments`; `Platform.context`,
  `Platform.scope`, `Platform.currentActivity`; `Symbol("name")` for the Material icon that
  stands for an SF Symbol's name (or use `androidx.compose.material.icons` Rounded icons
  directly, which is simpler; never draw one); `SwiftUI/`:
  `Animation`, `withAnimation`, `animated(target)`, `OnChange`, `Path`, `Canvas`/`GraphicsContext`,
  `Color` helpers, `Modifier.shadow/blur/mask`. Use them where they save work; plain Compose is
  fine everywhere else. `Platform/SwiftUI/Views.kt` declares its own `Text`: import
  `androidx.compose.material3.Text` explicitly where you want Material's.
- **Window shapes.** One layout engine for all: a phone upright (compact width), a phone on its
  side, a foldable closed (a phone), open flat or like a book (about 600 to 840 dp wide: the
  iPhone Duo open; the board with a narrow panel beside it), half open like a laptop (the fold
  horizontal: board on the upper half, the rest on the lower), and a tablet (the iPad's layouts).
  `Design/WindowShape.kt` (the Home agent writes it) gives `LocalWindowShape.current`: width and
  height classes and the fold, if any, from `androidx.window`. The Swift's `BoardPageArrangement`,
  `MenuArrangement` and `HomeTopBar` say what an iPhone Duo does in each posture: follow them.
- **Not on Android** (leave out, don't stub screens for them): the iMessage app and Host ▸
  iMessage, SharePlay, the Live Activity, the Mac, Game Center's own UI, Sign in with Apple, the
  1.x Firebase claim (`FirebaseLegacySession`: there was no 1.x on Android), the launch curtain.
  The menu's animations are not left out: a page's buttons turn into the next page's
  (`MenuMorph`), the corner's icon into the next tab's (`TopCorner`), the title's letters blur.
  **Game Center becomes Play Games Services** (sign-in with no sign-in page, achievements); a
  player without it is a guest, as on the iPhone.

## 5. Building and checking, without getting in each other's way

Work in a private copy of `android/` (your brief gives you its path), not in the real folder: two
builds in one folder wait on each other, and somebody else's half-written file stops yours
compiling.

```bash
/Users/sawyerchristensen/Documents/Chexx/android/tools/workspace.sh <your workspace>   # once, to make it; again to bring in what others have landed
cd <your workspace>
tools/check.sh            # compiles :core and :app; prints errors, or OK
tools/check.sh --test     # the same, and runs :core's unit tests
./gradlew -q :core:test --tests 'com.owlorchard.hexchess.PerftTests'      # one test class (source tools/env.sh first)
tools/preview.sh BoardViewPreviewKt.BoardViewPreview /some/where/board.png 900   # a @Preview to a PNG, no emulator
```

- Write your Kotlin in the workspace, at the path it will have. Compile often.
- Other agents are porting the files yours depend on **at the same time**. Until theirs land, write
  against the names the Swift has (that is what they will be called), and go on. Run
  `tools/workspace.sh <your workspace>` again to bring in what has landed (it only adds, and
  replaces a file only where the real one is newer than yours), then compile and fix **your** side
  to fit what is really there. If something you need has not landed when everything else of yours
  is done, hand in anyway and say what you could not compile against.
- **When it compiles and you've checked it, copy your files, only yours, into the real
  `/Users/sawyerchristensen/Documents/Chexx/android/` at the same paths.** That is the hand-in.
  Hand in early and again later rather than once at the end: others are waiting for your names.
- A `@Preview` goes in `app/src/debug/kotlin/<Name>Preview.kt`, wrapped in `HexChessTheme { }`, and
  is handed in with the rest. Look at what you render (read the PNG): it is the only way to know a
  drawing is right.
- The emulator is shared: don't install or run the app on one unless your brief says to.
- Don't run `git` commands that change anything, don't touch the iOS project's files, and never
  reach a real server: the only server a test may reach is `npm run dev` in `Backend/cloudflare`
  on this Mac (`http://127.0.0.1:8787/v1`), and only if your brief says so.
- Gradle: don't pass `--no-daemon` or change the memory settings; an idle daemon leaves by itself.

- **An emulator is started only with `tools/run-offline.sh`**, which proves the app is offline
  before it hands back (airplane mode, and the app's own log line). Never a bare `adb shell am
  start`: without its arguments a Debug build is on staging, a real server, and Android can
  restart the app's window without them (it did, 11 December 2026).

## 6. Your report

End with a short report (under 200 words): the files you handed in; anything left as an
`// ANDROID:` stub and why; anything you needed from another file that wasn't there; build or
manifest changes you need made; anything a later port should know. No summary of what the code does.
