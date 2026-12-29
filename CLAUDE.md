# HexChess

Hexagonal chess (Gliński's, and McCooey's) for iPhone, iPad and Mac, version 2.0. A SwiftUI app
on a Swift package that holds the rules, the CPU, the save formats and the board. A server of
its own on Cloudflare (`Backend/cloudflare`) for accounts and online play, Game Center for
sign-in and achievements, an iMessage app and a Live Activity.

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
Backend/             cloudflare/ (the server: a Worker, D1, Durable Objects; its own README),
                     and 1.x's firestore.rules and Cloud Functions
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

After a UI run, shut down the simulator or simulators you used, and only those: `xcrun simctl
shutdown <udid>` for each (`test.sh` prints it, `Simulator: …`). Booted simulators pin several
cores, but several sessions share this folder and its simulators, and `shutdown all` cuts their
runs off mid-test. Leave alone any simulator or `xcodebuild` you did not start; if the script's
iPhone 17 is already booted by another session, pick another model with `--device`. Every
simulator is muted, whoever booted it (Sawyer, December 2026): it plays through the Mac's
speakers. `test.sh` boots its own and sets its ring switch to silent, which the game's sounds
(`.ambient`) follow; a device booted any other way gets
`xcrun simctl spawn <udid> notifyutil -s com.apple.springboard.ringerstate 0`, again after each
boot, since a device forgets it when it shuts down. Killing your
own UI run mid-flight orphans `/usr/libexec/testmanagerd`; kill that only when no other
`xcodebuild test` is running (`pgrep -fl "xcodebuild test"`).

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
  identity on the App Store, in Game Center, Firebase (the 1.x claim) and Messages.
- **1.x players and data must keep working.** Saved games keep 1.x's file names (`SaveSlot`), and
  `SavedGame` reads every format 1.x wrote. User-defaults keys are `SettingsKey` cases with 1.x's
  names (`@AppStorage(SettingsKey.foo.name)`); the five the iMessage app shares are
  `SharedSetting`s (below), which keep 1.x's names too. iMessage links (`MessageGame`) are written byte
  for byte as 1.x writes them, and the opponent's moves are played on trust
  (`Game.playing(trusting:)`), since 1.x allows a few moves 2.0 does not. 1.x never plays on the
  new server: a 1.x player's account comes over when 2.0 first signs in with their old Firebase
  sign-in (the claim, `docs/CLOUDFLARE_PLAN.md` §6.2). `Tests/Support/Fixtures` holds what 1.x
  produced; `Tests/Support/Oracle` is 1.x's rules and CPU, frozen. Don't fix the oracle.
- **Only `HexChessAPI` reaches the server, and only `FirebaseLegacySession` touches Firebase.**
  `HexChessAPI` (`Services/`) holds the session and the device's secret (in the keychain) and
  sends every request; `WorkerAccountBackend` and `WorkerServer` are built on it. Firebase is
  FirebaseAuth alone, kept for one thing: a 1.x player's old sign-in, sent once with the first
  sign-in so the server can bring their account over, then signed out of (`"claimed"` or
  `"none"`; `"later"` keeps it for the next launch). Only production's answer signs out: staging
  is sent it once and the phone keeps it, so a TestFlight tester can still claim their account on
  launch day (`ServerLegacySession`). `AppComposition` is the one place that
  chooses: offline (`AppEnvironment.isOffline`: under UI test, and while the app hosts the unit
  tests) Firebase is never configured and nothing reaches a server: it builds
  `OfflineAccountBackend` and `InMemoryServer` instead. A call to `Auth.auth()` anywhere else
  traps the moment a test reaches it. New server work goes behind `AccountBackend` or
  `OnlineServer`, with an in-memory version for tests. No test, script or simulator run may reach
  the real Firebase project or the real Cloudflare account; the one server a run may reach is
  `npm run dev` on this Mac (below).
- **Which server.** The build setting `HEXCHESS_SERVER_URL`, through `Info.plist`
  (`HexChessServerURL`), picks it: staging (`hexchess-staging.owlorchard.com`) for Debug and, until
  launch day, Release too, so TestFlight plays on staging. On launch day (phase C6 of
  `docs/CLOUDFLARE_PLAN.md`) Release's turns to `https://hexchess.owlorchard.com/v1`; nothing else
  changes. A Debug build launched with `-serverURL http://127.0.0.1:8787/v1` plays on
  `npm run dev` in `Backend/cloudflare` instead, under `-uiTesting` too (only an address on this
  Mac is taken then), and `-devPlayer alice` signs it in as a made-up player in place of Game
  Center, which the local server allows (`DEV_AUTH`). Two simulators so launched play each other.
  The server's README says what never to run from here. Staging's leaderboard is production's, read
  through `LIVE_DB` and never written (Sawyer, December 2026), so a Debug build shows the live
  players; its own games and ratings stay on staging and never show there.
- **No singletons.** `AppComposition` (`HexChess/App/`) builds the long-lived objects once and
  `composed(by:)` hands them to the views through the environment. Add one there, not as a
  `static let shared`.
- **Colours come from the theme, never `Color.accentColor`.** `AppTheme`
  (`HexChessKit/UI/Board/AppTheme.swift`: beige, green, blue) holds the board's three shades, the
  last move's tint, the legal-move dots, the coordinates, the accent and the accent's words
  (`words(in:)`). Settings ▸ Theme (`ThemePicker`) stores its id under `SharedSetting.theme`, and
  `themed()` (`ChosenTheme`), on the window, the Mac's Settings, the iMessage app's window and
  bubbles and the Learn tab's curling leaves (each hosted on its own, outside the window's
  environment), puts it in the environment and in `.tint`. A view reads `@Environment(\.appTheme)`. `Color.accentColor` is the asset
  catalogue's beige whatever the theme or the tint: a view that uses it stays beige in every theme
  and every test passes. The Live Activity is drawn in the theme chosen when its game started
  (`GameLiveActivityAttributes.theme`). The Learn tab's diagrams are boards, in the theme too: a
  piece's page has a `LessonBoard` (Sawyer, December 2026), the piece alone with every tile it may go
  to lit a flat yellow, the same in every theme. The piece is picked up as a game's is: a touch
  lifts it, trembling (`Wobble`), and only then are a game's dots over its tiles, with a star where a
  pawn would be promoted (`BoardTargets`); a second tap puts it down, never a hint's wiggle
  (Sawyer, December 2026). It moves by a tap on a lit tile, picked up or not, or a drag. The yellow fades as it sets off and its
  new tiles fade in once it lands, and nothing marks where it came from. The rook's page, the first,
  ends its paragraph asking the reader to try it (`Paragraph`'s `then`, a key of its own; Sawyer,
  December 2026: a caption over the board stood nearer the board than the text). The pawn's page has two pawns: one on f5, which may step two, and one on d8, a step from
  the end of its file, which may only step one (`Lesson`). A pawn that reaches the end asks what it
  becomes with the game's `PromotionPicker`, and is that piece, unlit and still, until the board
  is made again; a touch outside the question takes the step back. Every reader makes a page's
  board again once the page is out of sight (`pageVisit`): a leaf curled or slid away, a Mac page
  slid off the window, or, since iOS 18 and macOS 15, a page scrolled wholly off the column. Part
  3's board is a game from the start that the reader plays both sides of (`PracticeBoard`;
  Sawyer, December 2026): a `BoardView` that never turns, White at the foot, saving and sounding
  nothing, made again from the start as the pieces' boards are. Until a piece is picked up only
  the pieces that may move take a touch (`passesIdleTouches`), so a swipe from anywhere else on it
  scrolls the column; the game's boards take every touch. A line of the contents goes to its page
  at once in the column (`ScrollReader`), and on the Mac when the page is more than a turn away,
  never racing past the pages between (Sawyer, December 2026); a curl turns its one leaf.
  `AppThemeTests` checks each theme's contrast, in light and dark mode: a new theme must pass it.
- **The app and its iMessage app share five settings, through an App Group.** The theme, Show
  Legal Moves, Show Coordinates, Low Motion and Sound Effects are `SharedSetting`s
  (`HexChessKit/UI/Settings`), kept in `UserDefaults.appGroup`: the defaults of
  `group.SawyerChristensen.Chexx`, which `HexChess.entitlements` and
  `HexChessMessages.entitlements` both name. Each shows them in its own settings, and a change in
  one is the other's. Read one with `@AppStorage(.theme)` or `UserDefaults.appGroup.isOn(.x)`. Read
  from `.standard`, or with `@AppStorage("…")` and no store, it compiles, works in the app, every
  test passes, and the iMessage app never hears of it. 1.x kept them in the app's own defaults,
  so the app copies them over once (`SharedSetting.bringOver`, first thing in `AppComposition`).
  The Mac is in no App Group (it has no iMessage app): there `appGroup` is `.standard`. Every
  other key is the app's alone, a `SettingsKey`, but one more in the group: `MessagesWins`
  (`HexChessKit/UI/Settings`), the games won in the iMessage app, which count toward Hexathon and
  Hextraordinary and nothing else (Sawyer, December 2026). The iMessage app leaves its total there
  and the app keeps how many it has taken, so each is counted once; the app leaves there in turn
  how many were won on the player's other devices (below). The app takes them as it comes
  to the front, but not before GameKit has answered at launch: an achievement unlocked before that
  never reaches Game Center, and nothing fails.
  The group's folder also holds "Games", the player's history (below): the iMessage app writes its
  games there beside the app's, each to files the other never writes.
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
  documents as main-queue and say so in a comment.
- **A variant is one file and one string.** Add `HexChessKit/Core/Variants/<Name>.swift` and the
  `variant_<id>` string in `HexChessKit/UI/Resources/Localizable.xcstrings`; nothing else. The
  VariantCatalog build plugin (`HexChessKit/Plugins/`) writes `Variant.all` from that folder while
  Core builds, and `VariantCatalogTests` fails if anything else that ships names a variant. Never
  write `if variant == …`. Xcode asks once to *Trust & Enable* the plugin; command-line builds pass
  `-skipPackagePluginValidation`. Switching variants in the app is off for now (Sawyer, December
  2026): every new game is Gliński's. `VariantPicker`'s comment says how to turn it back on.
- **A Play page must fit without scrolling.** `MenuNavigationUITests.testTheTallestSubmenuFitsOnScreen`
  opens the tallest page (single player, with a game to resume) and fails if the title is behind the
  top bar, or Resume, the page's last row, is off screen or behind the tab bar. `PlayTab`
  scrolls a page that does not fit rather than squeezing it, so a page that grew too tall still
  looks fine and only that test notices. The Mac window's minimum (`MacWindowMinimum` in
  `HexChessApp`) is sized for that page: 420 × 750 while the logo is over the buttons, 540 tall
  once the window is wide enough for it to stand beside them (720). The two hold each other back:
  a window under 750 tall is no narrower than 720, and one narrower no shorter than 750, so a page
  is never laid out taller than its window (Sawyer, December 2026: dragging a short window narrower
  cut a game off at the top and bottom). Making any Play page taller means checking both. The menu's buttons and
  pickers fill the width offered, up to `MenuButtonLabel.width`, and every button is
  `MenuButtonLabel.height` tall; each page has one filled button and the rest outlined. Every size
  on a Play page is a phone's times `menuScale` (`MenuScale`: 1 on a phone and a small Mac window,
  up to 1.6 on an iPad), so a new size there multiplies by it too. A choice is a `MenuPicker`, not a
  segmented `Picker`, whose text stays small.
- **The extensions reach a phone only through a platform filter.** The HexChess target's two
  `Embed Foundation Extensions` entries and two target dependencies carry
  `platformFilters = (ios, ipados)`, which keeps them out of the Mac build. For three months in 2026
  they read `ipados` alone, no iPhone build had either extension, and every test stayed green.
  `AppBundleTests` fails if that comes back. After a project change, look in the iPhone build's
  `HexChess.app/PlugIns`: `HexChessMessages.appex` and `HexChessWidgets.appex` must both be there.
- **The Mac's text styles are a quarter smaller than a phone's, and Dynamic Type does nothing
  there.** Its `.headline` is 13 points to a phone's 17, and `dynamicTypeSize` (so
  `wideScreenTextBump`) changes nothing on it. A page of the app's own, words among shapes of fixed
  sizes, sets its words with `Font.phone(_:design:weight:)` (`HexChessKit/UI/PhoneFont.swift`): the
  text style itself on iPhone and iPad, the phone's size on the Mac (Sawyer, December 2026: after
  the menu, a game, the profile and the Learn tab looked small and cramped on the Mac). A view that
  keeps the system's text styles still builds and passes every test, and is small only on a Mac.
  Don't enlarge a phone's layout with `scaleEffect` to fill a Mac window: what is drawn off screen
  (a mask, a shadow, glass) is drawn at the small size and stretched, and Sawyer saw it blur. Give
  the Mac a layout and sizes of its own instead, as a game's panel has (`BoardPageArrangement.panel`).
- **VoiceOver, Voice Control and the display settings are looked after by hand, and no test hears
  them** (audited December 2026). What speaks is in `HexChessKit/UI/Accessibility`.
  - The board (`BoardAccessibility`) is an element per tile, read rank by rank from the player's
    side; only the tiles where a touch does something are buttons and offered to Voice Control and
    Switch Control (`BoardStatus.isActive`). A `BoardView` says its own moves (`BoardSpeech`): one
    that is only a picture, or whose screen says them, is given `.nothing` or `.playedMoves`, or a
    move is heard twice.
  - News nobody pressed for is said with `Speech.say`; a pop-up over the page is `.isModal`, closes
    on the escape action and takes the focus (`takesVoiceOverFocus()`).
  - A picture beside words is `Image(decorative:)` or hidden: one left alone is read out as its
    file's name. (The simulator tool's `inspect` lists hidden children too.)
  - Ask `@ReducesMotion`, not `lowMotionEnabled` alone, which misses the system's Reduce Motion.
  - A button of fixed-size words or a bare icon has the Large Content Viewer. Whatever a colour
    alone says needs an outline or a word too with Differentiate Without Color
    (`BoardOutline`). The accent darkens with Increase Contrast (`AppTheme.accent`).
- **Always build for the Mac.** A synchronized folder builds everything in it for every platform
  the target supports, so a file only iOS can build (a storyboard) fails the Mac build while every
  iOS build and test passes. There are no storyboards (Sawyer, December 2026). The launch screen
  is `UILaunchScreen` in the app's `Info.plist`: the `LaunchGrid` picture, 1.x's hex grid in the
  beige theme with the white king logo in the middle, centred and never scaled, so each picture
  covers the largest screen of its kind; `swift scripts/launch-grid.swift` draws it. 1.x showed
  it from a storyboard, which no build named from September 2026 until December. iOS caches a
  launch screen: in a simulator a changed one may show only once the app is deleted and installed
  again. Messages makes the iMessage app's controller by its class name
  (`NSExtensionPrincipalClass`).
- **The launch screen plays out into the menu** (Sawyer, December 2026; `Features/Launch`). On
  iPhone and iPad, `launchCurtain()` on the window draws the launch picture again over it
  (`LaunchGrid`, which must match the picture: the sides, shades and king's size are the script's
  too), then the king glides to the tile nearest the menu's logo (straight up his column where
  the logo is more above him than beside him) and grows into it as the tiles fade ring by ring
  from that tile (`LaunchChoreography`), the logo's place coming from `MenuHeader` and `HomeView`
  (`LaunchHandoff`). Elsewhere than the menu he fades where he stands;
  under Low Motion or Reduce Motion the board fades as one. UI tests and the unit tests' host skip
  it, since it takes the first touches, unless launched with `-launchAnimation`. iOS keeps the
  launch screen over the window until the window, once active, draws something new, and only then
  fades it out: the curtain changes its opacity unseen in the frame the app becomes active
  (`nudged`, in an `onChange`: a task's is a frame later) and begins when that fade is over, or
  the king sets off under the fading picture. iOS sends the app nothing when its fade ends, so
  the king waits a time measured frame by frame (`launchScreenFade`, 230 ms, with no tolerance,
  or iOS wakes the wait up to a tenth late): his first change is drawn in the frame the picture
  is gone, never one before (Sawyer, December 2026: no ghosting, and not a frame later). A
  change to the wait is measured again, not judged by eye. The board stands beside the window in
  a `ZStack`: as an overlay on it, it was made again when the window was built under it, and
  its wait started over. iOS makes the app active only once its first frame
  is drawn, so the first frame is the board alone and the window's own views are built under it
  as the fade begins (`LaunchHandoff.showsWindow`); the king waits for the menu's logo to be
  placed, a second at most (Sawyer, December 2026: the handover as quick as it can be; in the
  simulator the fade began half a second sooner). So a link that opens the app reaches no view
  of the home screen at first: the window takes it (`QuickActionManager.pendingLink`). Game
  Center signs in once the board is gone, its welcome banner over the menu, not the animation
  (on an iPhone 17 it took the main thread for 90 ms just as the king set off). iOS shows the launch snapshot's
  numbers as the screen's own colours, whatever the picture's profile and ignoring a Display P3
  rendition: in the simulator, on a P3 screen, the launch screen was a little more saturated than
  the board, which draws the theme's colours. Sawyer will look on a phone before anything is done
  about it (December 2026). A screen recording of the simulator shows the animation catch once,
  about half a second in, as iOS finishes the launch, whatever the animation is doing; the app's
  own frames come on time (a phone is the test).
- **`GameCenterResources.gamekit` never ships, so it lives in `docs/`.** It is Xcode's Game Center
  document: 2.0's 25 achievements in the 29 store languages, with their badges, to see them in
  Xcode. No build carries it, Debug included (Sawyer, December 2026). It is in no folder of a
  target: the project names it only by a plain reference at the top of the navigator, beside
  `TO DO.md`, in no target, as Decked Out names its own. Never move it back under `HexChess/`.
  There, in the app's synchronized folder, it was kept out of the app only by an exception and the
  folder's `explicitFolders` line; Xcode dropped that line when it saved the project, and later the
  xcodeproj gem did, and each time its 755 files, 80 MB, landed loose in the app (December 2026).
  `AppBundleTests.testTheAppCarriesNoGameCenterDocument` fails if any of it reaches the app. App
  Store Connect has them since 8 December 2026 and holds their points, and Hexplorer's too, which
  left 2.0 before review (Sawyer, 11 December 2026) and waits there, out of the review draft, for a
  later version (`TO DO.md` lists them), which the document repeats.
  `scripts/create_achievements.py` (v2 API) makes an achievement App Store Connect lacks, with its
  languages and badge, and brings one not yet in review in line with `scripts/metadata.json` and the
  drawn badges; with `--new-versions` it makes a live one's next version to do so (the nine live
  ones have a version 3 since 8 December 2026, for review with 2.0). `upload_metadata.py` reaches
  achievements through v1, deprecated, which cannot make a version. The badges' PSDs and the script
  that writes the document are in `~/HexChessCollection/Achievement Icons`.
- **The Mac app is sandboxed, with entitlements of its own.** The Mac App Store refuses a Mac app
  without the App Sandbox. `CODE_SIGN_ENTITLEMENTS[sdk=macosx*]` points the Mac build at
  `HexChess/Resources/HexChessMac.entitlements`: the sandbox, the internet, Sign in with Apple, Game
  Center, iCloud, and the keychain groups that Firebase and Google sign-in use on a Mac. iPhone and
  iPad keep `HexChess.entitlements`. A capability the Mac needs goes in the Mac file too. Sawyer's Mac
  has the App Store's iPad version installed, with the same bundle id, and a signed Mac build may
  share its data: only Sawyer runs one there. To check the sandbox yourself, re-sign a copy with
  another bundle id ad hoc and launch that.
- **Some flags are hidden where the place is claimed or the state not recognized** (Sawyer,
  December 2026: so that no country's App Store takes the app down). `HiddenFlags`
  (`Features/Profile`) lists them: Taiwan's in mainland China, Hong Kong and Macau, Western
  Sahara's in Morocco, North Korea's in South Korea, South Georgia's in Argentina, Mayotte's in
  the Comoros, and Israel's in the 25 countries that do not recognize it. "In" is the App Store's
  country (StoreKit's `Storefront`, read at each launch and kept, `AppStoreRegion`) or the
  device's Region setting. A hidden flag is not in the picker, shows as none on the profile, and
  is left off every name, the player's and an opponent's; everyone elsewhere still sees it. A flag
  shown anywhere goes through `Country.name`, or `HiddenFlags.shown` for a name that arrived with
  its flag on (nearby, a game's link): one drawn from `flagEmoji` or `Country.emoji` directly shows
  Taiwan's flag in China, and every test passes. Launched with `-storefront CHN`, the app is as a
  player in China sees it.
- **Each binary has a privacy manifest.** `PrivacyInfo.xcprivacy` in `HexChess/Resources`,
  `HexChessMessages/` and `HexChessWidgets/` declares the "required reason" APIs that binary calls
  (UserDefaults alone, December 2026: the app's and the iMessage app's own and the App Group's, the
  widget's own), and the app's lists what it sends the server (name, ids, photo, games), for the
  app's use, never tracking. App Store Connect
  checks the first against the binary at upload. A new such API (file dates, `systemUptime`,
  `mach_absolute_time`, disk space) or a new kind of data sent anywhere goes in it, and in the App
  Privacy answers. Look with `nm -u` on a built binary; Firebase and Google sign-in bring their own.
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
  view there, so bubbles stay blank and do nothing when tapped, and it will not send a move by
  itself: the move goes in the message field instead, which is the app's fallback. Only two real
  phones can test them. To see the iMessage app's screens there anyway, a Debug build reads a file
  in the App Group's folder when it is opened in Messages (`MessagesTrial`):
  `echo game > "$(xcrun simctl get_app_container <udid> SawyerChristensen.Chexx groups | cut -f2)/MessagesTrial.txt"`
  puts a game on the table (`check`, `waiting`, `over` and `resigned` are others), and `bubbles` shows every
  kind of bubble in the window. An environment variable does not reach the extension. After
  installing a build, quit Messages and open it again, or the app's window stays blank; delete
  the file when done.

## How the app is built

- **Home.** `HomeView` (`HexChess/Features/Home/`) is the first screen: the system's `TabView`, a
  tab per `HomeTab` (Play, Puzzles, Learn, Profile) on `MenuBackground`, in the `.tabBarOnly`
  style. Its bar is the platform's own: Liquid Glass along an iPhone's bottom, across an iPad's
  top, a rail down the side of an iPhone Duo, in the Mac window's toolbar. A game is shown in
  the Play tab in the menu's place, as the day's puzzle is in its tab, and the tab bar stays
  (Sawyer, December 2026). `HomeView` keeps the game (`PlayingGame`), as it keeps the puzzle, so
  another tab and back finds it still going; only its way back stops it. Don't push a game over
  the tabs or hide them: the top bar is rebuilt and the gear blinks. On the Mac the window's
  `NavigationStack` still holds the whole `TabView`. Every tab starts with a `HomeTopBar`. On iPhone and iPad its buttons
  are toolbar items (each tab is the root of a `NavigationStack`), so the system places them: on
  an iPhone Duo closed or open like a book, in the column beside the tab rail, the settings gear
  first (`readsVerticalBar`); on an iPhone Duo held upright, open or partly open like a laptop,
  where the tab bar floats along the bottom with room either side, a page's button (the trophy or
  the way back, or Learn's contents) and the gear are in glass circles left and right of it
  (`BesideTabBar`, `readsTabBarSides`), and only what is shown for information stays at the top;
  elsewhere along the top, the gear at the right. On an iPhone Duo, however it is held, the
  Puzzles tab's streak stands over the puzzle's heading, in the middle, as on the Mac, never at
  the top left: that is a plain iPhone's and an iPad's (Sawyer, December 2026;
  `PuzzlesTab.streakIsOverHeading`, `TopCorner.leavesEmpty`). Every button's icon
  at the top or in that glass is the theme's accent; the tab bar's own icons are the system's,
  the accent only for the chosen tab (Sawyer, December 2026). The Play tab's
  trophy, the Puzzles tab's streak, Learn's contents and, for a Game Center player, the Profile
  tab's Game Center bubbles (which open Game Center) stand in the same place, at the top left,
  and changing tabs turns one into the next where it stands (`TopCorner`): the symbol is replaced,
  and into the streak its capsule and count grow out of the icon. The bubbles are no symbol but
  four shapes in Game Center's own colours, not the theme's (`GameCenterBubbles`), which come in
  from the back and go from the front; in glass on an iPhone Duo the button is a game controller
  symbol instead (`ProfileCornerButton`). Each tab's bar is its own, and
  the system redraws a tab's bar only once it is back on screen, so along the top that icon is one
  view drawn over the tabs (`TopCornerOverlay`) and what is in the bars is drawn clear, to press
  and for VoiceOver (`TopCornerItem`). A page that scrolls up under the bar takes `softTopEdge()`, so what scrolls
  under it blurs into it: iOS 27 otherwise draws a frosted band there, cut off level with the
  bottom of the icons, with a line along it. The settings pop-up
  on a partly folded Duo sits in the half after the fold (`SettingsPopup`). On the Mac it is the
  way back alone, the toolbar's own button at the left of the window's toolbar, as in other Mac
  apps, and takes no room in the tab; the settings are in the app menu (⌘,). A pop-up a top-bar button opens is presented from outside the toolbar item, since the
  system rebuilds the items when a Duo folds. The Play tab (`Features/Menu/PlayTab`) swaps the
  main menu for a submenu, or for a game, in place. Its top-left button is the leaderboard's
  trophy on the main menu, the way back on a submenu and the way out of a game: one button that changes (`MenuCornerButton`), so that the
  trophy turns into the chevron where it stands; don't split it in two. On the Mac the main menu
  has a Leaderboard button instead, in a row under the pair, and only a submenu has the way back.
  The Puzzles tab's streak stands over its heading there, and the Learn tab puts its contents and
  a back-and-forward pair at the left of the toolbar, as Safari does (`LearnBook`), not arrows at
  the foot of the pages, and its two facing pages slide on one page at a time (`BookReader`). On
  an iPhone Duo the pair is in the column beside the tab rail, in a glass of its own under the
  contents, and a page curls over from the top of the screen to the bottom (`CurlReader.bleed`);
  an iPad keeps its arrows at the foot of the pages. The
  window opens wider than tall. The logo
  sits over the buttons where the space is upright and beside them where it is wide (an iPad on its side, most
  Mac windows); on a partly folded Duo the logo and the page part at the fold (`MenuArrangement`,
  `MenuLayout`). Up and down, the group sits at the optical middle of the whole screen, bars
  included: 40% of the spare height above it where the space is upright, half where it is wide
  (`MenuLayout.spareAbove`); Sawyer chose both by eye. The screen is the page's frame grown by
  its safe area (`readsScreen`): on the Mac the whole window, its toolbar with the tabs included.
  Where the chevron is at the top left (iPhone, iPad, Mac) it is a submenu's only way back and
  goes one page back, on Join first putting away the code or the search (`PlayTab.goBack`). Where
  the system moves it, on an iPhone Duo, it goes to the main menu and a submenu also has a Back of
  its own, one page back, in its last row (`MenuBackButton`), where a thumb reaches it;
  `HomeTopBar` says which (`leadingButtonsMoved`). Never show both at the top left. Under the
  king the title names the page: Hex Chess on the main menu, elsewhere the words on the button
  that opened it, and on Host's page, once it has made a game, the game's code (`MenuTitle`;
  Sawyer, December 2026). As a page turns, the old name's letters
  blur away one after another and the new name's blur in, rising going deeper and dropping coming
  back, drawn by a `TextRenderer` inside the title's slow breathing scale, so the two never
  animate one value. A page's options (pickers) sit between the logo and its buttons. Every page's
  buttons are a featured button over a pair (`MenuButtonStack`, `MenuPair`, which centres a lone
  button), and opening a page turns each button over into the one in the same place, `MenuSlot`
  `featured`, `leading` or `trailing` (`MenuMorph`), as Pocket Poker's bars do: Single Player into
  New Game, Online into Resume, and Pass & Play into a page's own Back where it has one; from
  Online, Random Match, Host and Join into Host's Get Game Code and iMessage Game, or Join's Enter
  Code and Bluetooth (Host into Back, on a Duo). A button alone in its row stands in the middle,
  half the row wide, or as wide as its words at full size where they need more, and a button
  turning into it glides out to that width (Sawyer, December 2026: iMessage Game shrank to fit
  half a phone). A page with nothing for a row leaves the row out, so the rest stand in the
  middle: on the Mac, Host's page is Get Game Code alone until Start comes in under it. The turn is
  one 0.3 s animation: a button's shape glides with its words, the old words blurring out as the
  new ones blur in, so it is never blank; whatever has no counterpart fades out first and in last.
  Both pages are on screen and live for the whole turn (`PlayTab`'s `leavingPage`), because a view
  leaving by a transition no longer hears the environment that hides its words. A button marks
  itself `morphs(as:)` with its slot; everything else is `fadesAsPageLeaves()`. While a page
  turns, the buttons take no presses, so a second tap cannot land on a button half way to another.
  A button that goes off knocks like a piece put down and, on a phone, taps, as Pocket Poker's do
  (`MenuButtonPressStyle`, `MenuPressFeedback`); a button on a page gets it from the style `PlayTab`
  puts on them all, so one given a style of its own loses it. A page's buttons stand off it on a
  soft shadow, lighter than the game-over card's (Sawyer, December 2026): one shadow cast by both
  pages' buttons together (the compositing group in `LogoAndButtons`), so that a page turning does
  not cast two. Every button shadow, the card's included, in the app and the iMessage app, was
  made about 40% fainter (Sawyer, December 2026: 6% black for the menu's, 14% for the card's).
  Every shadow's darkness is a multiple of 2%, its radius of 4 points and its drop of 2, a value between
  rounded down (Sawyer, December 2026). The pickers stay flat.
- **Games.** `GameScreen` (`HexChess/Features/Game/`), in the Play tab in the menu's place, shows
  a `GameController`, which plays a
  `HexChessCore` `Game`, asks its `GameMode` (`Modes/`: pass and play, CPU, online) for the moves
  nobody on this device makes, and hands each `GameEvent` to the reactions in `Reactions/`:
  sound, haptics, saves, achievements, review prompt, online, Live Activity. `GameSetup` builds
  one from the menu's choices, only when a button is pressed (`PlayTab.play`), so that drawing a
  page never reads or deletes a saved game. A new mode is a file in `Modes/`, a new reaction a file in
  `Reactions/`, and neither edits the other. The reactions reach achievements and the review
  prompt through `GameServices` in the environment; tests pass spies (`GameReactionTests`). The app
  asks for a review after every win against the CPU or a person elsewhere (online, nearby), and
  when the puzzle streak reaches two days, counting nothing itself: the system shows it
  at most three times a year (Sawyer, December 2026). After a mate it waits for the king to
  topple (`BoardView.checkmateTime`). Offline it asks nobody.
  A game is a `BoardPage` (`HexChess/Design/`, laid out by `BoardPageLayout`) on `MenuBackground`,
  as the Puzzles tab is, but one that hugs its board (`hugsBoard`), laid out as chess.com lays out
  a game (`GameTable`): the moves in a bar across the top (`MoveHistoryStrip`, in
  `HexChessKit/UI/Game` with `MoveSteps`, since the iMessage app's games have both: from the left, the
  oldest pushed off the left edge, fading, once the newest reaches the right; "Gliński's Variant"
  until the first move), the opponent's `PlayerBar` against the top of the board and the player's
  against its foot, and under that the buttons that step back and forward (`GameControls`).
  Upright, the board is in the middle of the screen, bars included, the moves half way between
  the top bar's buttons and the opponent's bar, and the step buttons half way between the
  player's bar and the tab bar (Sawyer, December 2026; `BoardPageLayout.placeHugging`). A bar
  is a `GameSeat`: the side's king, bare, or the player's photo in a hexagon (`SeatPortrait`),
  the name, which ends in a space and the flag (`Country.name`: one string, so the flag is the
  name's size, and goes where the name goes, a game nearby's hello and a game's link too; Sawyer,
  December 2026; only the game-over card takes it apart, `Country.split`: its headline names the
  winner without it, and under each picture the name is alone, a headline's size, shrunk and then
  cut short, with the flag on the picture's lower corner), under them the rating, the pieces taken and the lead (`GameMaterial`), and at
  the right what the game says of them (`PlayerNote`: your turn, check, the score, "Thinking..."
  for the CPU and "Waiting..." for someone on another device). Where the name would not fit whole
  beside it, the note goes instead toward the corner the hexagon leaves empty between the bar and
  the board, at the right: just under the opponent's name, beside the rating (under the bar if
  that line is too long), and over the player's bar, taking no room and moving nothing, and the
  name has the bar's whole width; each bar decides for itself
  (`PlayerBarLayout`; Sawyer, December 2026: the note cut long names short). The column and the panel
  beside a board have no such corner. The picture and the name are large, a size smaller in the
  column and the narrow panel. The name is never shrunk: `PlayerNote` keeps room for the side's turn and check
  whether they show or not, so the name, and where the note is, stay the same at every move, and a
  name too long even for the whole bar is cut short (it shrank for "Your turn" and grew back after
  it, at every move). The bar is laid out by that room alone: a wider note, a draw offered or how
  the game ended, takes only what the name leaves beside it, and says less where that is too
  little (the score alone, the offer over two lines); the large panel, which is as wide as its
  bars, keeps room from the start for every note its game may show (`GameTable.laterNotes`).
  Sawyer, December 2026: at a resignation the Mac's board moved left, a phone's note jumped to
  the corner and the column's name was cut shorter. A king
  there is raised until its weight, not its picture, is level with the name: its cross is thin
  over a heavy crown, and it looked low (`SeatPortrait.isBesideWords`).
  Where the space is wide, or folded with its halves side by side, all but the board are a panel
  beside it as tall as it, as a desktop chess app has (`BoardPageArrangement.panel`; Sawyer,
  December 2026): the opponent's bar level with the top of the board, the moves listed down the
  middle (`MoveList`), and at its foot the step buttons over the player's bar, level with the foot
  of the board. Where the room allows (a Mac window, an iPad on its side) the panel is a size
  larger than a phone's, at the Mac's own sizes there, and the room to spare is shared equally
  before the board, between it and the panel and after the panel, as it is round the Puzzles tab's
  board and column on the Mac (Sawyer, December 2026). That panel is never narrower than its two
  bars at their whole width: as the window narrows the board shrinks, and a name is not cut short
  (Sawyer, December 2026). Where it does not (an iPhone Duo open, flat or like a book) the panel
  is narrow (`narrowPanel`), at the column's sizes, the moves a size smaller, where the column
  was, and the board as large as beside the column: the Duo's open screen is about 566 by 450
  points beside its tab rail, and the large panel would have halved the board (Sawyer, December
  2026: in the column the two bars stood together in its middle). Folded like a laptop, they are
  a column under the board. Looking back is
  the controller's (`GameController.show(ply:)`, `shownGame`): the board shows the game as it was
  and takes no moves until it is back at the newest, and a move that arrives brings it back.
  Before the step buttons, in the same row, stands what the game's mode lets its players do to
  it besides move (`GameMode.actions`, a `GameAction`): an arrow that takes a move back, against
  the CPU and in pass and play; a flag that resigns, online, nearby and against the CPU; a ½ that
  offers a draw, online. A new button there is a new `GameAction` case. Undo acts at one press
  (`GameController.undo`): back to before the last move made on this device, so the CPU's reply
  goes too, or the person's move alone while the CPU thinks. The reactions hear `tookBack(to:)`,
  which one that keeps something about the moves must follow, as `SaveReaction` does with the
  file; a finished game is not undone, so its win is counted once, and a game with an undo earns
  what it would have (Sawyer, December 2026). Resign and Offer Draw ask first: the row turns into
  the question, Cancel beside Resign. A draw the opponent offers lights the ½, and pressing that
  turns the row into Decline beside Accept Draw; the row never turns into a question by itself,
  so a button that ends the game never arrives under a thumb. The button does not end the game:
  the mode asks (the server, or the device nearby) and the controller ends it when the mode says
  it is over (`GameMode.ending(after:)`, asked again after every move; `Game.ended(_:)` with
  `Outcome.resignation` or `.agreement`), so both devices end alike and after the same moves. A
  bar then says "Resigned" or "Draw agreed" beside the score. Against the CPU there is nobody to
  ask: `CPUMode` answers at once, the game is the person's loss, its saved file goes, and the
  card offers a rematch (Sawyer, December 2026).
  `BoardView` tints the last move's two tiles (`BoardTint`), puts a dot on each tile a picked-up
  piece may go to, a star instead where a pawn would be promoted (Sawyer, December 2026)
  (`BoardTargets`), and on a piece it may take, promoting or not, no mark on the tile but a red
  glow round the piece itself, swelling and fading over and over, still with less motion
  (`CaptureGlow`; Sawyer, December 2026), and prints the files'
  letters and the ranks' numbers outside its rim (`BoardCoordinates`; Settings ▸ Show
  Coordinates), which go round with the board when it turns: `BoardPageLayout` keeps room for the
  letters over and under it. A checkmated king, either side's, hops a little once the mating piece
  has arrived, turning a quarter of a circle in the air, lands on its side, fallen to the right,
  and stays so, and its tile then fades to red (`Topple`, `BoardMateTile`; Sawyer, December 2026,
  in place of a high hop and a half turn that left it upside down): in games, puzzles and the
  iMessage app's window and bubbles alike, since all are a `BoardView`. A board that opens on a
  mate shows it so at once. What says a mate is over, the game-over card here and the iMessage
  app's, waits `BoardView.checkmateTime` so as not to cover it. When the game ends
  `GameOverCard` is over the board: both players, the score, and Rematch over New Game and View
  Board; online and nearby, which have no rematch,
  View Board over New Game. New Game leaves for the menu page the game was started from, as the
  corner's chevron does. View Board puts the card away, and stepping through the finished game is
  its review; the checkered flag then in the row under the board, where the flag and the arrow
  were, brings the card back (`GameControls`). At the card's top corner is Share (Sawyer, December
  2026): the game's link, alone, to the system's share sheet (`GameShare`, opened by
  `ShareAnchor`: `UIActivityViewController`, and `NSSharingServicePicker` on the Mac; not SwiftUI's
  `ShareLink`, which cannot leave Reminders out of the sheet, `GameShare.unwanted`). In a message
  the link is one bubble: a picture of the finished board, with how the game ended for its
  title. That is the link's own preview, which the studio's site draws. A picture from the app, a
  line and the link arrived as three things, and before that the game written out in full was
  too much to read (`GameTranscript.text` still writes it, and nothing sends it).
  The link opens the game in Hex Chess to step through,
  `https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=…&b=Ada&m=…` (`SharedGame`, in
  `HexChessFormats`). The link is the whole game: the variant's id, every move in three
  characters (from, to and any promotion), a resignation or an agreed draw, and each player's
  name and id on the server. No server keeps it. It is after the `?`, so the site reads it: a
  Worker of its own, `hexchess-share` (`Backend/cloudflare/src/share`, `wrangler.share.toml`),
  stands in front of the site at `owlorchard.com/hexchess/game*`, plays the moves again by the
  server's rules, and answers a page whose preview is that board (`/hexchess/game.png`: drawn
  pixel by pixel, a Worker having no canvas, in the beige theme from White's side, with the
  pieces `scripts/share-pieces.sh` takes from the app's). The link's icon, in a share sheet or a
  browser's tab, is the app's flat icon, which the Worker answers too (`/hexchess/game-icon.png`,
  from `~/HexChessCollection/flatIcon512.png` by the same script): the site's pages name the
  studio's owl as their `apple-touch-icon`, which a message app takes first, so an invite's link
  has the owl until the site says otherwise. It keeps nothing and logs no address.
  Its `link.ts` reads a link as `SharedGame` does: change one only with the other (two links are
  written out in both `SharedGameTests` and `share.test.ts`). A link, not an iMessage bubble, so
  that it opens on any platform, Android when it comes (Sawyer, December 2026).
  `HomeView` takes it where it takes an invite (`onOpenURL` on the window, `pendingLink`, and
  `-invite <link>` at launch) and shows it in the Play tab as a `GameReplay` (`GameSetup.replay`,
  `ReplayMode`): a game that is over, which nobody here plays and nothing reacts to, so nothing
  is saved, earned, counted or played aloud. The board is not covered: the card, which has no
  rematch, waits at the checkered flag. Its players are who the link names, else their colours;
  where the link has a player's id and the server answers (`OnlineLobby.profile(of:)`), their
  name and picture as they are now. A Random Match opponent's id is left out of the link, as
  their photo is left off the board. Anyone can write a link, so reading one trusts nothing
  (`SharedGameTests`): one cut short, of a variant unknown or with a move from an empty tile is
  refused, never trapped on, and a link is no proof of who played. Its moves are tile indexes and
  a piece's place among the variant's, so a variant's board and the order of its pieces are for
  good, as its id is. A tap on a link opens the app because the site's association file names
  `/hexchess/game` (the OwlOrchardWebsite repository); that, and the Worker that shows its board,
  are live since 10 December 2026. The Worker is deployed again with `npm run deploy:share`, at
  Sawyer's word (the server's README). Over a game
  stays the Play tab's own `HomeTopBar`, its corner button now the way out of the game
  (`MenuCornerButton`'s `leavesGame`, `A11y.Game.back`) and the gear untouched. On the Mac the
  chevron is in the window's toolbar.
- **Online.** The Online page is Random Match over Host and Join, as in Pocket Poker. Few people
  play yet, so Random Match's sheet (`RandomMatchSheet`) says what to expect (Sawyer, December
  2026): how long it has looked, the players today and the usual wait where the server can tell
  (`MatchOutlook`), else that it may take a while, and Single Player and Host in its place. The
  server says a number only when it is true and worth saying (ten players or more; a wait that
  counts the searches given up, `Backend/cloudflare/src/games/outlook.ts`). Host
  (`HostMenu`) makes a game, a spinner on Get Game Code's own shape at once; its code then takes
  the title's place, in Host's, and Get Game Code turns into Share Code (Sawyer, December 2026), which
  shares the code in words and as a link, `https://owlorchard.com/hexchess/join/ABCDEF`
  (`GameLink`), as Pocket Poker's invites go out on pocketpoker.app. Where the app is installed
  the link opens it (`applinks:owlorchard.com` in both entitlements files, and the association
  file the studio site serves, which is the OwlOrchardWebsite repository's `tools/build.py`), and
  Join takes the code and joins; anywhere else it is that site's invite page. The link's preview
  in Messages is one picture for every code, that site's `public/assets/hexchess-invite-card.jpg`,
  drawn here by `swift scripts/invite-card.swift <that file>`. `-invite <link>` at
  launch stands in for the tap. Or Host sends the game into Messages from the app (`MessagesInvite`, iPhone and iPad only), as an
  invitation the iMessage app plays (`MessageGame.inviter`). Join (`JoinMenu`) takes a code, or
  looks for someone nearby over Bluetooth. `OnlineLobby` makes, joins, resumes and matchmakes; an
  `OnlineMatch` is one game; the Online page's Resume is only for a game with an opponent: a game
  made on Host's page becomes the one to resume (`LastOnlineGame`) only when the device sees someone
  join it, so a code walked away from never offers it (Sawyer, December 2026: it flashed on leaving
  Host's page); `OnlineMode` and `OnlineReaction` plug it into the controller. The
  server is an `OnlineServer`: `WorkerServer` live, `InMemoryServer` in tests and UI tests, which
  keeps the real server's rules (it referees every move and works out both ratings; a game
  against a guest counts for neither). The server is the referee: the app sends its own moves
  (`[from, to]`, the ply counted from 0) and the end it saw, and hears the opponent's over a
  websocket (`GameSocket`, which reconnects and pings), with push for a game not on screen. A
  turn notification's tap opens its game (`AppDelegate`, `QuickActionManager.pendingGame`).
  A move's notification sounds as a piece put down, but comes silent while the app is open,
  which plays the piece itself (`GameNotification.presentation`); the opponent's resignation and a
  puzzle's reminder sound as a win, and a draw offered or accepted as the phone does (Sawyer,
  December 2026): `NotificationManager.Sound`, files at the top of the app
  (`Resources/NotificationSounds`), which the server's push names. A name the app lacks plays the
  phone's own sound and nothing fails; `AppBundleTests` checks they are there and playable.
  The Lock Screen's Live Activity is updated by the app while it runs and by the server while
  it sleeps, as a locked phone's app soon does: the activity's push token goes to the server
  (`OnlineMatch.followLiveActivity`), which pushes the game to it after each of the opponent's
  moves (`Backend/cloudflare/src/push/live.ts`), as the app's `LiveGame` in JSON; the two are
  checked against each other in `WireTests`. Only a phone tests the push itself.
  A resignation and a draw offer are requests too (`POST …/resign`, `…/draw`, or the socket's
  `resign` and `draw`): the server ends the game (`resignation`, rated as a win and a loss;
  `agreement`, a half each) and the apps never report such an end. An offer stands until the
  other player answers or moves, and the offerer then waits two moves (`tooSoon`). A players' end
  is announced once on a device (its sound, its achievements, its win): a game opened again from
  its code opens already over (`OnlineMatch.startingEnd`). Under UI test
  `-uiTestingOnlineOpponent` gives a hosted game an opponent, Ada, who accepts any draw.
  `OnlineTests` plays whole games between two devices. `Tests/Support/Wire` holds an example of
  every request and answer, recorded from the server, which `WireTests` and the server's own
  `wire.test.ts` both check against: change one only with both sides.
- **Nearby.** `Features/Nearby`: a `NearbyMatch` pairs two devices that pressed Bluetooth and
  carries their game, over a `NearbyLink`: `BluetoothLink` live (CoreBluetooth, each device both
  central and peripheral; MultipeerConnectivity is deprecated), `NearbyAir` in memory for tests
  and UI tests, where someone is always looking (`NearbyLobby.pretend`). `NearbyMode` and
  `NearbyReaction` plug it into the controller. What the devices say is `NearbyMessage`
  (`HexChessFormats`); 1.x never plays nearby. A `resign` message carries the moves before it;
  there is no draw by agreement nearby. Each sends its partner its player's profile picture,
  a few KB (`NearbyPhoto`): the Google account's where one is linked, kept when the server names a
  new one (`Account.keepGooglePicture`), else the Game Center photo, kept at each Game Center
  sign-in (`Account.nearbyPhoto`), since a game nearby may have no internet to load either.
  `NearbyTests` pairs and plays devices in memory; only two real phones test Bluetooth itself.
- **SharePlay.** `Features/SharePlay`: a game over a FaceTime call, which is a game nearby with
  the call for its radio. Only while the device is on a call (`SharePlayLobby.isOnCall`) the main
  menu has SharePlay under Pass & Play and Online, with a light crossing it: Sawyer wanted joining
  over FaceTime as easy as can be (December 2026), so it is one press on the main menu, not under
  Online. The press starts the call's activity (`HexChessActivity`) and shows a waiting page
  (`SharePlayMenu`); the other person only takes FaceTime's Join, and the board opens by itself on
  both (`HomeView.followingSharePlay`). `SharePlayLink` is a `NearbyLink` over the call's
  messenger, so `NearbyMatch`, `NearbyMode` and `NearbyReaction` play it as any game nearby: the
  same messages, unrated, no draw offer. Unlike Bluetooth it has a rematch while the call lasts,
  with the sides swapped, and no Close Hexcounters, which is for Bluetooth. The call is a
  `FaceTimeCall`: `GroupActivityCall` live, `PretendCall` under UI test
  (`-uiTestingFaceTimeCall`, `-uiTestingFaceTimeJoin`), since the simulator has no FaceTime. Both
  entitlements files have `com.apple.developer.group-session`. `SharePlayTests` plays it over a
  call in memory; only two devices on two Apple Accounts test FaceTime itself. If a command-line
  Mac build says the provisioning profile lacks Group Activities, Xcode has not added it to the
  developer account yet: check the code with `CODE_SIGNING_ALLOWED=NO`, tell Sawyer, and keep the
  entitlement.
- **Game history.** Under the rating and the country, on a guest's profile too, one button changes
  the list under the profile, or beside it where the space is wide: "Game History" and an arrow, no
  count, turns the achievements into the past games, and is then "Achievements", which turns them
  back (`ProfileListSwitch`, `ProfileList`, `GameHistoryList`; Sawyer, December 2026: the same on
  every device, not a page of its own). The achievements are first at each launch: the choice is
  kept nowhere. A past game opens in the whole Profile tab, the only place there with a way back at
  the top left (`ProfileTab`; `Features/History`). Every game is a
  `GameRecord` (`HexChessFormats`): one line of text, three characters a move, in a file of its own
  in the "Games" folder (`GameHistory`), written again at every move, so a game left in the middle
  is there too, as "Unfinished". `HistoryReaction` keeps the app's games: a mode says whom its game is against with `GameMode.recordedOpponent`, and one that says nothing, as
  `ReplayMode` does, is never kept. A game picked up again goes on in its own file, one taken back
  follows, and one with no moves is no game. The CPU is "Hard CPU", with no chip (Sawyer, December
  2026: a string for each level, `CPULevel.opponentName`). A stranger from Random Match is kept by
  name, never by id. **A game in Messages is against "iMessage opponent" and nothing else about them
  is kept or may be** (Sawyer, December 2026: we do not track whom a player texts):
  `Opponent.messages` has no field to put it in. A bubble has nothing to tell its game by, so the
  iMessage app (`MessagesHistory`) knows it by its moves, and two games there with the same first
  moves are one until they part. A past game is a `GameReview`: a `ReplayMode` board from the side
  the player had, stepped through with the game's own buttons, that takes no move, makes no sound
  and has no card. A finished one has Share where a game just played has the checkered flag (Sawyer,
  December 2026): the card's own link, which leaves an opponent from Messages unnamed and a stranger
  without their id; one never finished has none, since no link carries it. It opens on its last move. The two games to resume (`SavedGame`, JSON) are files
  of their own, as before.
  The games are the same on all the player's devices (Sawyer, December 2026), through a folder in
  their own iCloud: iCloud Documents, not CloudKit, in the container `iCloud.SawyerChristensen.Chexx`,
  whose name is for good, out of the Files app's sight. No server of ours has them. Each device plays
  from and lists its own folder; `HistoryCloud` (`Services/`, on `PlayerCloud`, nil offline) makes the
  two the same (`GameHistory.merge`) as the app comes to the front, as it is left, as a game ends and
  as iCloud has something new. Of a game both have, the one played last stands. A game missing on one side is never
  taken as deleted, since an iCloud signed out of looks empty: a game taken back to its start keeps
  its file, with no moves, which no list shows. The iMessage app reaches no iCloud: its games go when
  the app next opens. A game played in Messages on two devices is two files and one game in the list
  (`withoutRepeatedMessages`). A signed build needs profiles with the iCloud capability: if a
  command-line Mac build says the profile lacks it, check the code with `CODE_SIGNING_ALLOWED=NO`, as
  for SharePlay. No simulator tests iCloud itself; two devices on one Apple Account do.
  `-uiTestingSeedGameHistory` puts one of every kind in the list. A name or
  result there must fit the smallest iPhone in every language, never ending in "…".
- **iMessage.** `HexChessMessages/`. Messages makes one `MessagesViewController` for the window
  and one for every bubble. The window is one scene (`MessagesScene`, kept by
  `MessagesSceneModel`): one live `BoardView`, placed by `MessagesLayout` in three arrangements.
  In the keyboard's place it is large and tilted, running off the bottom left corner, with the
  menu beside it (`MessagesMenuPanel`: one large button, the thing to do next, and a line or two
  with it); at full height with no game it runs off the bottom, under the name and the menu; with
  a game it glides to the middle and turns upright while a `MessagesSeatBar` fades in over and
  under it, so opening a game is the board coming forward, not another screen (Sawyer, December
  2026). Round a game it is laid out as the app's games are, with the same views
  (`HexChessKit/UI/Game`): the moves in a `MoveHistoryStrip` under the name and the gear, half
  way between their row and the opponent's bar, and under the player's bar a flag and the four
  `MoveSteps` (`MessagesControls`). An iPhone Duo's windows are not a phone's, so a game is laid
  out by its window's size (`TableLayout`, in `HexChessKit/UI/Game`, pure geometry, which
  `TableLayoutTests` pins for each window a Duo gives, and for a phone, whose layout it leaves
  alone): `stacked`, a phone's; `beside`, in a window wider than tall, a panel beside the board
  with the app's own `MoveList`; `tight`, in a short one, where the moves take the name's place
  beside the gear. Everything is centred in the whole window (`TableWindow`), not in what the
  safe area leaves: on a closed Duo the clock and the camera stand in a column down one side, of
  which only the top is taken (`statusColumnDepth`), so the board reaches under it. The small
  pop-up on an open Duo is Messages's own: the app cannot make it larger, only fill it. The
  letters and numbers round the board are drawn only once
  it is at rest there (`MessagesScene.settled`): drawn while it glided, they stood where it was
  going. Looking back is
  `MessagesGameModel`'s (`show(ply:)`, `onBoard`), as it is `GameController`'s in the app: the
  board shows the game as it was and takes no move until it is back at the newest, and a move
  that arrives brings it back. In the menu only what can be pressed is drawn as a button: whose
  move it is is words beside a dot, with the move just made under them, which in the keyboard's
  place stand in the middle of the window, over the board and the menu both, as "Waiting for
  opponent" does there alone (`MessagesLayout.waitingLine`). Those words are half way between the
  name and the button (`MessagesLayout.statusRaise`), and New Game, a size smaller than View
  Board, stands under its right end (Sawyer, December 2026: buttons of one size, and the words at
  the left of them, were tried on the 28th, and he came back to this).
  Until there is a game the board is seen from Black's side: whoever invites plays Black,
  and `BoardView` turns half a circle when its side changes. Start Game puts an invitation in the
  message field for the person to send, which they can only do in the keyboard's place; once it
  is sent (`didStartSending`) its game is on the table, waiting. A move made here is sent at once
  (`conversation.send`), or put in the message field if Messages refuses. The gear, at the top
  right as in the app but the symbol alone, in no glass (Sawyer, December 2026), opens
  `MessagesSettingsCard`: the theme and the shared switches (above). The king and "Hex Chess",
  small, are level with it (`MessagesLayout.rowMiddle`) in the keyboard's place, in the middle
  of the row, or from its leading edge where the language makes the name long
  (`MessagesTitle.widestCentered`); only the menu at full height has them large, over its
  button. When a game against someone playing White opens, the king leaves the name and
  glides into their bar as their king
  (`MessagesTitleKing`, `MessagesLayout.kingInBar`), and back when the game is put away: left
  beside the name, it made three kings on the screen. It was carried there larger and on a
  shadow, as a piece picked up; Sawyer had that commented out for now (28 December 2026).
  Where the player plays White it fades out
  where it stands, and in again when the game is put away, and their own bar has its king
  (`MessagesLayout.showsKing`): carried there, it went the length of the screen (Sawyer,
  December 2026). The table's layout is worked out a frame before Messages grows the window
  (`willTransition`), so it never lays the board out at no size: that frame drew the pieces with
  no tiles under them. While the board glides it keeps the size it was laid out at where it last
  came to rest, and is only scaled, turned and moved, as one picture (`MessagesScene.boardFrame`):
  laid out at each size as it went, on a phone the last move's tint stood a few points off the
  tiles until the board was at rest. No simulator showed it.
  A tapped bubble's window has no size at all when Messages first shows it, and Messages shrinks
  it to none again as it is closed. While it has none it is laid out at the size it is about to
  have (`MessagesLayout.fullHeightWindow`), nothing glides the first time, and a table keeps its
  layout while its window is only being made shorter (`MessagesLayout.isCutShort`): laid out at no
  size, a game came in from the left in pieces and its board flashed in last, and with nothing laid
  out until there was a size, the window came up empty, since the first drawing of a board takes
  a few tenths of a second (Sawyer, December 2026). The game must be on the window from the first
  frame it is seen. Opening the menu in Messages does not show this, in a simulator or on a
  phone: only a tapped bubble does. The last
  move is played again once the game has been at rest a moment (`MessagesSceneModel.revealLastMove`),
  because Messages says the window has settled a third of a second before it moves it, and until
  that move is played no bar says whose turn it is.
  `MessagesGameModel` plays the moves and shows the last move of an opened bubble being played;
  whose turn it is and what a bubble says are `MessageGame`'s and `MessageBubble`'s
  (`HexChessFormats`), where they are tested. A bubble is a live layout (`MSMessageLiveLayout`,
  drawn by `MessagesBubbleView`): the board close up on the move just made (`BoardCloseUp`,
  framed by `BoardFraming`), which is played again as the bubble appears, over a bar with one
  line in its middle, as Decked Out's and Pocket Poker's bubbles have (`CaptionTextView` there),
  the board on white, or black in dark mode, as the conversation behind it is, and the bar on
  Decked Out's bar's grey, `secondarySystemBackground` (Sawyer, December 2026).
  To whoever receives a move it says the move and then what it leaves them with, "Bishop to a4 ·
  Your turn" (`Game.lastMoveLine`), or "· Check!" or "· Checkmate!"; to whoever sent it,
  "Waiting for opponent" and its dots, typed one after another (`WaitingWords`, which the menu
  shows too once a move is sent); at the end how it ended and who won, "Resignation · You won!"
  (`MessagesBubble.caption`; Sawyer, December 2026). A Mac, a watch, a notification and 1.x see
  the other layout (`MessageComposer`): the same close-up as a picture, with the move as its
  caption. The bubble's URL is 1.x's, byte for byte. The flag asks first, Cancel beside Resign,
  as in the app; a resignation is then a bubble with the moves of the one before and one more
  item, `resigned=white` or `black`, which only 2.0 reads (`MessageLink.resigned`,
  `MessageGame.resign`). Its sender is whoever resigned, not whoever moved last, at either
  side's turn once a move has been made. It never carries `over`, which 1.x reads as its
  sender's win: to a friend on 1.x a resignation is the game as it stood, and goes on, as a draw
  does. A win that arrives so is counted once for its game (`WinCount.addWin(forGame:)`).
- **Puzzles.** The Puzzles tab (`Features/Puzzles`) sets one puzzle a day, the same for everyone,
  from `DailyPuzzles.json`: a year of forced mates in two moves and three (Sawyer, December 2026:
  "win a piece" every day was dull). `PuzzleSession` plays it: the player makes the solver's
  moves, the defender's reply follows each, and a wrong move is shown and taken back. The heading
  says "Mate in 2", as a chess problem does, so a slower mate is rightly wrong; three moves is
  the limit, and the heading counts the moves still to make. Next move makes one of the
  solver's moves for the player, with its reply, so a mate in three becomes a mate in two to
  find, and three presses play it all (Sawyer, December 2026, in place of a Show Solution that
  played the whole line at once; it was Show next move, shortened to make room for the arrow).
  The game's undo arrow takes back the solver's last move, made by the player or for them, and
  its reply, so the player can see why that move was the one (`PuzzleSession.undo`; Sawyer,
  December 2026); it settles nothing. It is not there, rather than off, until there is a move to
  take back: Hint and Next move have the whole row until then, and it grows out of the row's
  leading edge as they make room, and goes back the same way when the last is taken back
  (Sawyer, December 2026). It stays once the puzzle is over, to play it again: under the board
  the finished note takes Hint and Next move's place beside it, and the status turns ("Best
  move!" into "Checkmate!", which a mate shown by Next move says too) as it moves over the note;
  in the column beside the board (the Mac) they go, the arrow widens over Hint's place and the
  note is under it (`PuzzleControls`). The
  day is settled by the first time the puzzle ends: played again it records nothing, and it
  opens finished next time (`PuzzleSession.dayResult`). Hint, between them, points
  to the piece to move and moves nothing: the piece rises a little and rocks on its base twice, and is not tinted (Sawyer,
  December 2026; `PuzzleSession.hint`, a `BoardHint`, which `BoardView` wiggles again at each
  press and VoiceOver reads out). Settings ▸ Show Coordinates puts the letters and numbers round
  the puzzle's board too, with room kept for them as in a game. The day counts for the streak when the player makes the last
  move themselves, whatever they were shown before it; shown the last move, the streak ends.
  Reminders (`PuzzleReminders`, off until asked for) come every morning of a streak, once more the
  day after it ends, to start another, and once alone to a player without one, never again until
  they solve a puzzle (Sawyer, December 2026: not to annoy them).
  `hexchess puzzles` writes the file (`swift run -c release hexchess puzzles --games 4000 --out
  HexChess/Features/Puzzles/DailyPuzzles.json`, over an hour on eight cores; one game in six
  holds a puzzle worth setting, so fewer games fall short of a year). It plays the two strongest
  CPU levels against each other and, after every move that could be played, looks for a mate made
  as Lichess makes its puzzles (`PuzzleFinder`): every move of the solver's but the last is the
  only one that mates in time, the last may be any mate (the app takes any), the defender holds
  out as long as it can, and the solver is not ahead in material. `MateSolver` proves each by
  trying every move; the CPU's search prunes, and its score is no proof. `PuzzlePicker` keeps one
  a game, the most interesting. `ShippedPuzzlesTests` proves every shipped puzzle again: a puzzle
  that marks a right answer wrong is the worst a puzzle can do, and nothing else would notice.
- `Account` is the player on this device (profile, rating, sign-in) behind an `AccountBackend`.
  Everyone has an account on the server, a guest too: at launch the device signs in with its own
  secret. Whoever is signed in to Game Center is the player: `Account.adoptGameCenter`
  (`Account+GameCenter`) sends GameKit's identity proof, and the server decides whose account
  that is (a guest's becomes the player's; a 1.x account keeps its id, rating and achievements,
  and loses Apple; of two accounts of one player's, the older is kept) and says what it did; the
  app adopts the answer, and forgets what was earned here only when the device moved off
  another player's account. Without Game Center a player is a guest (no rating, achievements
  kept) whose profile asks them to sign in to Game Center; Apple and Google sign-in are only for
  a 1.x account, folded under "Signed in before 2.0?" (`GuestProfile`); the server makes no new
  account with either. A Game Center player's name is their Game Center alias, which the server
  takes from the proof: the profile has no pencil, Sign Out or Delete Account for them, only for
  a 1.x player without it. A player's picture is their Google account's where one is linked (a link,
  which the server keeps from the Google proof), else their Game Center photo, put up as a small
  JPEG (`Account.setAvatar`) and served from the server's own address. The profile, their own seat
  (`Account.picture`), their opponents and the leaderboard (`WorkerServer`) take it in that order;
  a guest has none. A game nearby sends the same, made small and kept on the device. Settings ▸ Online Turn
  Notification is sent per device (`setDevice`), so each of a player's phones keeps its own.
- Achievements are `AchievementID` cases; `unlock(_:)` on the injected `AchievementManager` also
  reports to Game Center. A Game Center player's tap on one in the profile's list opens its own page
  there (`GameCenterManager.showAchievement`), as in Pocket Poker (Sawyer, December 2026).
- Wins on a player's several devices add up (Sawyer, December 2026). A device keeps two counts: every
  win it knows of (`totalWins`), which the achievements go by, and its own since 2.1
  (`AchievementManager.tally`, under a made-up id), which the server adds to the others'
  (`countingWins`, `src/accounts/model.ts`) and answers with the sum. Never add up the first: it has
  the other devices' wins in it already. A tally is sent whole, not what is new, so a report sent
  twice counts once. 2.0 sends no tally, and wins from before 2.1 stay the larger of two devices'
  counts, since nothing says which were in both.
- The player's iCloud adds up their wins too, a guest's devices' with them, whose accounts the
  server cannot know are one person's (Sawyer, December 2026; `WinsCloud`,
  `AchievementManager+Cloud`). Each device writes one file of its own in "Wins", beside "Games", and
  only reads the others': what it knows without iCloud, each device's tally apart, so a win is
  counted once whichever way it was heard of (`AchievementProgress.joined`, the server's
  `winsOfBoth`). Never write there, nor send the server, what came from there. Another account's
  file is passed over. What iCloud adds unlocks Hexathon, Hextraordinary and Hexperimenter and
  changes no stored count.
- The iMessage app's "Total Wins" is the games won in Messages alone, on all the player's devices as
  far as the app has heard (`WinCount.total`). It matches the "iMessage opponent" wins of Game
  History but for those from before there was one, and is never lowered to match (Sawyer, December
  2026). A friend's resignation is counted on every device that opens its bubble, so those are known
  by a hash of their moves (`MessageLink.fingerprint`), which says nothing of whom they were with,
  and added up once.
- `HexChessCore` and `HexChessEngine` import nothing, not even Foundation. Anything in
  `HexChessKit/UI` that the app uses must be `public`.

## Android

`android/` is the Android app, begun 11 December 2026: a native Kotlin and Compose port of 2.0,
file for file, in one package, `com.owlorchard.hexchess`. **The Swift is the specification.**
`android/PORTING.md` says how a Swift file becomes a Kotlin one and where it goes;
`android/WHATS-MISSING.md` says where the port stands and what Sawyer must set up (Play Console,
Play Games, Google's push service, App Links); `android/TO DO.md` is the list of what is left,
in order, apart from the iPhone's `TO DO.md`.

- `:core` (`android/core`) is the rules, the CPU, the formats and the server's client, plain
  Kotlin on the JVM. Its tests read this repository's own fixtures in place (`Tests/Support`,
  `Backend/cloudflare/test/fixtures`) and pin what the Swift's pin: perft, the 200 1.x games,
  every legal move of 200 games from `hexchess legal`, the CPU's node counts from `hexchess bench`,
  every recorded request and answer, the two links of `SharedGameTests`. A change to the Swift's
  rules, CPU, formats or wire is made in the Kotlin too, or an Android phone and an iPhone stop
  playing each other.
- `:app` (`android/app`) is the app. The board is drawn as the iPhone draws it; the chrome is
  Material 3 in the app's three themes (Sawyer, December 2026: Android's own look, simple, where
  the iPhone has Liquid Glass). Play Games stands where Game Center does; a player without it is
  a guest.
- **No Android icon is Apple's, or drawn to look like one of Apple's SF Symbols** (Sawyer,
  December 2026). Apple licenses its symbols for apps on its own devices alone, and forbids
  pictures much like them in icons and logos (Xcode and Apple SDKs Agreement, §2.10). Every icon
  is one of Google's Material icons, drawn large: a view asks by the name the Swift gives and
  `android/app/src/main/kotlin/Platform/Symbols.kt` says which stands for it. Add a name there;
  never draw one, and never measure one off an iPhone screenshot, as the first restyle did. A
  `.symbolset` in the iPhone's catalogs stays out of the Android build unless
  `import_apple_resources.py` names it in `OWN_SYMBOLS`. The app's own shapes (the hexagon-ended
  buttons, the king, the pieces) are Sawyer's and are the iPhone's on Android too.
- `android/TO DO.md` opens with the last iPhone commit Android matches ("Which iPhone this
  matches"; Sawyer, December 2026, to see what the iPhone has that Android lacks). Move it only
  when Android has been brought up to a newer commit, and say there how to see what is new since.
- The art, sounds and strings are read from the iOS project when the app is built
  (`android/tools/import_apple_resources.py`): never copy one into `android/`.
- `cd android && tools/check.sh --test` compiles both and runs `:core`'s tests; it needs no
  emulator. Build in a copy (`tools/workspace.sh`) when another session may be building too.
- **On an emulator, start the app with `android/tools/run-offline.sh`, never a bare `adb shell
  am start`.** The launch arguments are extras on the intent (`--ez uiTesting true`), and without
  them a Debug build signs in on staging, a real server. On 11 December 2026 Android restarted
  the app's window by itself after `adb install -r` of an app that was on screen, with no
  extras, a moment before `am start` delivered them: that run was on staging for nine minutes
  (a guest signed in, the leaderboard read) and nothing said so until real players' names showed.
  The script puts the emulator in airplane mode, sends the app home and stops it, starts it
  offline and checks the line the app logs (`HexChess: launch: offline`), stopping the app if it
  says anything else; extra arguments go after it (`--ez uiTestingSeedLeaderboard true`). The
  app starts itself over when launch arguments reach a process that has already chosen without
  them (`LaunchArguments`). Send the app home (`adb shell input keyevent KEYCODE_HOME`) before
  installing over it. For `npm run dev` on this Mac: `adb reverse tcp:8787 tcp:8787`, then the
  script with `--es serverURL http://127.0.0.1:8787/v1 --es devPlayer alice` (airplane mode does
  not cut that; from the app `10.0.2.2` timed out). A Release build reads no launch arguments:
  try one only with the emulator in airplane mode.

## Test conventions

- UI tests find controls by accessibility identifier (`A11y`, in
  `HexChessKit/UI/AccessibilityIdentifiers.swift`), never by visible text: every string is
  localized. Each board tile is an element, `A11y.Board.tile("f5")`, and the move list's
  accessibility value is every move in notation.
- UI tests launch with `-uiTesting`: no Firebase, server, Game Center or push, and saved games in
  their own folder (`AppEnvironment`). `-boardTrial game` (or `promoting`) opens `BoardPlayground`, the
  board alone, instead of the menu (`BoardTrialUITests`). The scheme that opened it on an iPhone,
  HexChess Board Trial, was removed (Sawyer, December 2026).
- `PerftTests` pins move generation: 51, 2,586, 137,858 and 7,282,418 positions at depths 1 to 4
  (51 is Gliński's published figure). If one changes, your change broke move generation; don't
  update the number.

## Project conventions

- `TO DO.md` is the roadmap and the only list (Sawyer, December 2026): each item is tagged 🤖 agent
  or 👤 human, with its steps and notes under it. Delete an item once it is done. Auto-dev works top
  to bottom and never starts anything under 💡 Ideas.
- When Sawyer has to do something (on a phone, in Xcode, in App Store Connect), say it in plain
  words, step by step.
- End commit messages with:
  `Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>`
