# HexChess

Hexagonal chess (Gliński's, and McCooey's) for iPhone, iPad and Mac, version 2.0. A SwiftUI app
on a Swift package that holds the rules, the CPU, the save formats and the board. Firebase for
accounts and online play, Game Center for achievements, an iMessage app and a Live Activity.

Targets in `HexChess.xcodeproj`: `HexChess` (the app), `HexChessMessages` (iMessage app),
`HexChessWidgets` (Live Activity), `HexChessTests` (unit, `Tests/App/`), `HexChessUITests`
(XCUITest, `Tests/AppUI/`). `Package.swift` at the top builds the modules in `HexChessKit/`.

## Where things are

```
Package.swift        the HexChessKit package
HexChessKit/         Core (rules), Engine (CPU), Formats (saves, online, iMessage links),
                     UI (BoardView and what the app shares with its extensions),
                     CommandLine (the `hexchess` tool), Plugins (VariantCatalog)
HexChess/            the app: App/ Features/ Services/ Design/ Platform/ Resources/
HexChessMessages/    iMessage app
HexChessWidgets/     Live Activity
Tests/               Core/ Engine/ Formats/ UI/ Support/ (package), App/ AppUI/ (Xcode)
Backend/             firestore.rules and the Cloud Functions
docs/  scripts/
```

The app is grouped by feature (`Features/Game`, `Online`, `Menu`, `Profile`, `Achievements`); a
feature folder holds its views, logic and models. `Services/` holds long-lived objects that talk
to the outside world. No Swift file sits loose at the top of `HexChess/`, no folder holds a single
file, and a source file stays under 400 lines (`test.sh --kit` checks the package's).
`docs/HEXCHESS_2.0_PLAN.md` has the design, what must not break, and in section 11 the progress
log and the checks only a person with phones can do.

## Running the tests

```
./scripts/test.sh          # unit
./scripts/test.sh --ui     # UI
./scripts/test.sh --kit    # the package: rules, formats, CPU, board; no simulator
./scripts/test.sh --all    # everything
```

Use the script, not a bare `xcodebuild test`. A `-destination` whose name/OS pair does not exist
makes xcodebuild print the device list and **exit 0**: a broken command that looks like a pass.
The script resolves a real simulator first and looks for `** TEST SUCCEEDED **`.

The script does not build for the Mac or the extensions. Before calling a change done, also run:

```
xcodebuild build -project HexChess.xcodeproj -scheme HexChess -destination 'platform=macOS,arch=arm64' -skipPackagePluginValidation
xcodebuild build -project HexChess.xcodeproj -scheme HexChessMessages -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation
xcodebuild build -project HexChess.xcodeproj -scheme HexChessWidgets -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation
```

After a UI run: `xcrun simctl shutdown all`. Booted simulators pin several cores. Killing a UI run
mid-flight orphans `/usr/libexec/testmanagerd`; kill that too.

**"PosterBoard quit unexpectedly" on the Mac means a simulator is broken: fix it at once.** Sawyer
sees every one of those notices, every few seconds. PosterBoard is the simulator's wallpaper
process; its crash reports (`~/Library/Logs/DiagnosticReports/PosterBoard-*.ips`) name the device
in `coalitionName`. The fix that worked (December 2026, `-[PRPosterDescriptor _initWithPath:]`):
shut the device down and rename its `data/Library/Application Support/PRBPosterExtensionDataStore`
under `~/Library/Developer/CoreSimulator/Devices/<udid>/`; PosterBoard builds a fresh one. If that
is not enough, `xcrun simctl erase <udid>`. Leave no simulator booted that you are not using.

After touching the CPU: `swift run -c release hexchess bench`. The same node count means the same
play, so a speed-up must not change it. `hexchess match` plays it against 1.x.

## Things that break quietly

- **Never change the bundle ids.** The project was called Chexx, and the bundle ids
  (`SawyerChristensen.Chexx…`), the GitHub repository and the folder still are. They are the app's
  identity on the App Store, in Game Center, Firebase and Messages.
- **1.x players and data must keep working.** Saved games keep 1.x's file names (`SaveSlot`), and
  `SavedGame` reads every format 1.x wrote. User-defaults keys are `SettingsKey` cases with 1.x's
  names (`@AppStorage(SettingsKey.foo.name)`). Online games (`OnlineGameDocument`) and iMessage
  links (`MessageGame`) are written byte for byte as 1.x writes them, and the opponent's moves are
  played on trust (`Game.playing(trusting:)`), since 1.x allows a few moves 2.0 does not.
  `Tests/Support/Fixtures` holds what 1.x produced; `Tests/Support/Oracle` is 1.x's rules and CPU,
  frozen. Don't fix the oracle.
- **Only `FirebaseAccountBackend` and `FirestoreServer` touch Firebase.** `AppComposition` is the
  one place that chooses: offline (`AppEnvironment.isOffline`: under UI test, and while the app
  hosts the unit tests) Firebase is never configured, and it builds `OfflineAccountBackend` and
  `InMemoryServer` instead. A call to `Auth.auth()` or `Firestore.firestore()` anywhere else
  traps the moment a test reaches it. New server work goes behind `AccountBackend` or
  `OnlineServer`, with an in-memory version for tests. No test, script or simulator run may reach
  the real project.
- **No singletons.** `AppComposition` (`HexChess/App/`) builds the long-lived objects once and
  `composed(by:)` hands them to the views through the environment. Add one there, not as a
  `static let shared`.
- **The CPU thinks off the main thread.** `HexChessEngine`'s `CPUPlayer` is an actor;
  `CPUMode` awaits it. Don't call the engine synchronously or wrap it in anything that searches on
  the caller's thread: every test still passes, and the board freezes for up to two seconds.
  `CPUModeTests.testTheMainThreadKeepsRunningWhileTheCPUThinks` is the guard. Pondering runs on
  the same actor and is cancelled before each move and when the game ends.
- **Swift 6, with the main actor as the default.** The app, the iMessage app and the widget build in
  the Swift 6 language mode with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, set per target
  (project-wide it breaks the Firebase SDK's own sources). The package is Swift 6 too; the Xcode
  test targets and the frozen 1.x oracle are Swift 5. There is no `@preconcurrency`, `@unchecked Sendable` or
  `nonisolated(unsafe)`; don't fix an error by adding one. **SDK callbacks:** a closure that
  main-actor code hands to an SDK is assumed to run on the main actor, and the app stops if the SDK
  calls it from another thread. No test reaches these; only a phone does. Prefer the SDK's `async`
  method. Otherwise make the closure `@Sendable` and hop with `Task { @MainActor in … }` (as
  `GameCenterManager`, `NotificationManager` and `AppDelegate` do), or rely on a callback the SDK
  documents as main-queue and say so in a comment (`FirestoreServer`'s listeners).
- **A variant is one file and one string.** Add `HexChessKit/Core/Variants/<Name>.swift` and the
  `variant_<id>` string in `HexChessKit/UI/Resources/Localizable.xcstrings`; nothing else. The
  VariantCatalog build plugin (`HexChessKit/Plugins/`) writes `Variant.all` from that folder while
  Core builds, and `VariantCatalogTests` fails if anything else that ships names a variant. Never
  write `if variant == …`. Xcode asks once to *Trust & Enable* the plugin; command-line builds pass
  `-skipPackagePluginValidation`.
- **A Play page must fit without scrolling.** `MenuNavigationUITests.testTheTallestSubmenuFitsOnScreen`
  opens the tallest page (single player, with a game to resume) and fails if the back button, the
  title or Resume is off screen or behind the tab bar. `PlayTab` scrolls a page that does not fit
  rather than squeezing it, so a page that grew too tall still looks fine and only that test
  notices. The Mac window's minimum, 420 × 750 (`HexChessApp`), is sized for that page. Making any
  Play page taller means checking both. The menu's buttons and pickers fill the width offered, up
  to `MenuButtonLabel.width`, and every button is `MenuButtonLabel.height` tall; each page has one
  filled button and the rest outlined. Every size on a Play page is a phone's times `menuScale`
  (`MenuScale`: 1 on a phone and a small Mac window, up to 1.6 on an iPad), so a new size there
  multiplies by it too. A choice is a `MenuPicker`, not a segmented `Picker`, whose text stays
  small.
- **The extensions reach a phone only through a platform filter.** The HexChess target's two
  `Embed Foundation Extensions` entries and two target dependencies carry
  `platformFilters = (ios, ipados)`, which keeps them out of the Mac build. For three months in 2026
  they read `ipados` alone, no iPhone build had either extension, and every test stayed green.
  `AppBundleTests` fails if that comes back. After a project change, look in the iPhone build's
  `HexChess.app/PlugIns`: `HexChessMessages.appex` and `HexChessWidgets.appex` must both be there.
- **Always build for the Mac.** A synchronized folder builds everything in it for every platform
  the target supports. The two storyboards are iOS-only and are kept out of the Mac build by
  `EXCLUDED_SOURCE_FILE_NAMES[sdk=macosx*] = *.storyboard`; without it the Mac build fails while
  every iOS build and test passes.
- **The Mac app is sandboxed, with entitlements of its own.** The Mac App Store refuses a Mac app
  without the App Sandbox. `CODE_SIGN_ENTITLEMENTS[sdk=macosx*]` points the Mac build at
  `HexChess/Resources/HexChessMac.entitlements`: the sandbox, the internet, Sign in with Apple, Game
  Center, and the keychain groups that Firebase and Google sign-in use on a Mac. iPhone and iPad
  keep `HexChess.entitlements`. A capability the Mac needs goes in the Mac file too. Sawyer's Mac
  has the App Store's iPad version installed, with the same bundle id, and a signed Mac build may
  share its data: only Sawyer runs one there. To check the sandbox yourself, re-sign a copy with
  another bundle id ad hoc and launch that.
- **Which folder a file goes in.** Every folder of the Xcode project is a synchronized folder, so a
  new source file needs no `project.pbxproj` edit. Membership is per target, one folder per
  membership set, and no exception lists:

  | Put it in | if it is built by |
  | --- | --- |
  | `HexChess/` | the app alone |
  | `HexChessMessages/`, `HexChessWidgets/` | that extension alone |
  | `HexChessKit/UI/` | more than one of the app, its extensions and the UI tests (then it is `public`) |

  A shared file put in `HexChess/` does not fail the build: the extension just never sees it.
  The only exception lists are for the `Info.plist` files, which a build setting points at and
  which must not be copied in as resources. Entitlements files are never copied, so need none.
- **After adding a file to a package folder, Sawyer must quit Xcode with ⌘Q and reopen it.** The
  package folders (`HexChessKit/`, `Tests/Core` and so on) are not synchronized folders. A new file
  builds from the command line at once, but an open Xcode keeps its old file list and fails with
  *"Cannot find '…' in scope"*; Clean Build Folder does not help. Tell him every time.
- **After files move in or out of `HexChessKit/UI/Resources`, build clean once.** An incremental
  build kept the app's old copy of HexChessUI's bundle, and the game went silent; only
  `AppBundleTests` noticed.
- **Edit `project.pbxproj` only with the `xcodeproj` ruby gem** (installed), never by hand. Run
  `git status` first: an open Xcode may have saved changes that are not yours to discard. Xcode
  rewrites the file in its own layout when it saves and the gem writes the older one back, so a
  diff of a hundred lines can be layout alone. Expect Xcode to reindex.
- **A view's `body` fits on one screen.** If the compiler says it *"is unable to type-check this
  expression in reasonable time"* (it points at a line nowhere near the cause, and the Mac build is
  likeliest to hit it), move a chunk of `body` into a `private func … -> some View`; don't simplify
  what you just added.
- **The simulator cannot test iMessage bubbles.** On iOS 27, Messages never activates a bubble's
  view there, so bubbles stay blank and do nothing when tapped. Only two real phones can test them.

## How the app is built

- **Home.** `HomeView` (`HexChess/Features/Home/`) is the first screen: a `NavigationStack` holding
  one tab at a time (Play, Learn, Profile) on `MenuBackground`, with `HomeTabBar` along the
  bottom. The bar is drawn by hand, not `TabView`, so a game pushed onto the stack covers it and
  the Mac gets the same bar. Every tab starts with a `HomeTopBar`, whose right end is the settings
  gear. The Play tab (`Features/Menu/PlayTab`) swaps the main menu for a submenu in place; the
  logo sits over the buttons where the space is upright and beside them where it is wide (an iPad
  on its side, most Mac windows). Opening a page, each button with a counterpart on the new page
  turns into it (`MenuMorph`): Single Player and Pass & Play into their pages' New Game, and all
  three into Online's three where they stand (Online keeps the main menu's full logo, so nothing
  moves). Whatever has no counterpart fades first. A button marks itself `morphs(as:)` with the
  main menu button it is or stands for; everything else is `fadesAsPageLeaves()`.
- **Games.** `GameScreen` (`HexChess/Features/Game/`) shows a `GameController`, which plays a
  `HexChessCore` `Game`, asks its `GameMode` (`Modes/`: pass and play, CPU, online) for the moves
  nobody on this device makes, and hands each `GameEvent` to the reactions in `Reactions/`:
  sound, haptics, saves, achievements, review prompt, online, Live Activity. `GameSetup` builds
  one from the menu's choices. A new mode is a file in `Modes/`, a new reaction a file in
  `Reactions/`, and neither edits the other. The reactions reach achievements and the review
  prompt through `GameServices` in the environment; tests pass spies (`GameReactionTests`).
- **Online.** `OnlineLobby` makes, joins, resumes and matchmakes; an `OnlineMatch` is one game;
  `OnlineMode` and `OnlineReaction` plug it into the controller. The server is an `OnlineServer`:
  `FirestoreServer` live, `InMemoryServer` in tests. `OnlineTests` plays whole games between two
  devices, and against a simulated 1.x.
- **iMessage.** `MessagesViewController` turns what Messages hands it into a `MessageGame`;
  `MessagesGameView` shows it on `BoardView` and `MessagesGameModel` plays the moves.
- `Account` is the player on this device (profile, rating, sign-in) behind an `AccountBackend`.
- Achievements are `AchievementID` cases; `unlock(_:)` on the injected `AchievementManager` also
  reports to Game Center.
- `HexChessCore` and `HexChessEngine` import nothing, not even Foundation. Anything in
  `HexChessKit/UI` that the app uses must be `public`.

## Test conventions

- UI tests find controls by accessibility identifier (`A11y`, in
  `HexChessKit/UI/AccessibilityIdentifiers.swift`), never by visible text: every string is
  localized. Each board tile is an element, `A11y.Board.tile("f5")`, and the move list's
  accessibility value is every move in notation.
- UI tests launch with `-uiTesting`: no Firebase, Game Center or push, and saved games in their own
  folder (`AppEnvironment`). `-boardTrial game` (or `promoting`) opens `BoardPlayground` instead of
  the menu, as does the **HexChess Board Trial** scheme, a Release build for trying the board on an
  iPhone.
- `PerftTests` pins move generation: 51, 2,586, 137,858 and 7,282,418 positions at depths 1 to 4
  (51 is Gliński's published figure). If one changes, your change broke move generation; don't
  update the number.

## Project conventions

- `TO DO.md` is the roadmap; `TO DO_agent.md` and `TO DO_human.md` split open tasks by who does
  them. Auto-dev works top to bottom and never starts anything under 💡 Ideas.
- When Sawyer has to do something (on a phone, in Xcode, in App Store Connect), say it in plain
  words, step by step.
- End commit messages with:
  `Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>`
