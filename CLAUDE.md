# HexChess

Glinski's hexagonal chess for iOS and macOS. SwiftUI shell, SpriteKit board, Firebase
for accounts and online play, Game Center for achievements and the leaderboard.

Targets: `HexChess` (app), `HexChessKit` (the 1.x rules framework, in `Legacy/`),
`HexChessMessages` (iMessage extension), `HexChessWidgets` (Live Activity),
`HexChessTests` (unit, in `Tests/App/`), `HexChessUITests` (XCUITest, in `Tests/AppUI/`).
Beside them, the Swift package at the top (`Package.swift`) builds the 2.0 modules from
`HexChessKit/`.

## Where things are

```
Package.swift        the HexChessKit package: Core, Engine, Formats, UI, CommandLine
HexChessKit/         its sources, one folder per module
HexChess/            the app: App/ Features/ Services/ Design/ Platform/ Resources/
HexChessMessages/    iMessage extension
HexChessWidgets/     Live Activity
Tests/               Core/ Engine/ Formats/ UI/ Support/ (package), App/ AppUI/ (Xcode)
Shared/  Legacy/     1.x code still in use; temporary, deleted in phases 7 and 8
Backend/  docs/  scripts/
```

The app is grouped by feature (`Features/Game`, `Online`, `Profile`, `Achievements`, `Menu`);
a feature folder holds its views, logic and models together. `Services/` is for long-lived
objects that talk to the outside world. No Swift file sits loose at the top of `HexChess/`,
and no folder holds a single file. `docs/HEXCHESS_2.0_PLAN.md` section 6 has the full rules.

## Running the tests

```
./scripts/test.sh          # unit
./scripts/test.sh --ui     # UI
./scripts/test.sh --kit    # the 2.0 rules, formats and CPU: 15 seconds, no simulator
./scripts/test.sh --all    # everything
```

Use the script, not a bare `xcodebuild test`. A `-destination` whose name/OS pair does
not exist makes xcodebuild print the device list and **exit 0** — a broken command that
looks like a passing run. The script resolves a concrete simulator UDID first and greps
for `** TEST SUCCEEDED **` rather than trusting the exit status.

After a UI run: `xcrun simctl shutdown all`. Simulator poster extensions otherwise pin
several cores. If you kill a UI run mid-flight it orphans `/usr/libexec/testmanagerd`,
which is worth killing too.

## In-flight work: HexChess 2.0

**Read `docs/HEXCHESS_2.0_PLAN.md` first.** It has the design, the phases, what must not break,
and a progress log in section 11. Work lives on the `app-rewrite` branch. `docs/REFACTOR_PLAN.md`
is history: it explains how 1.x works, and its unfinished phases are superseded.

- New rules, CPU and save formats: `HexChessKit/Core`, `Engine` and `Formats`, not yet used by the
  app. `HexChessCore` (rules) and `HexChessEngine` (CPU) import nothing, not even Foundation.
  `HexChessFormats` reads and writes saves, online games and iMessage links. Test them with
  `./scripts/test.sh --kit` (which is `swift test` from the top of the repository).
- `HexChessKit/UI` is the SwiftUI board (`BoardView`) and what the app shares with its extensions:
  `A11y` identifiers, piece names, the Live Activity attributes, the piece images. The app, the
  widget and the UI tests link it. Anything in it is `public` or the app cannot see it.
- After touching the CPU: `swift run -c release hexchess bench` from the top of the repository. The
  same node count means the same play, so a speed-up must not change it. `hexchess match` plays it
  against 1.x.
- `Tests/Support/Oracle` is 1.x's rules and CPU, frozen, for those tests and matches. Don't fix it.
- **Two things are called HexChessKit.** The folder `HexChessKit/` is the 2.0 package. The Xcode
  framework target `HexChessKit`, which the app gets with `import HexChessKit`, is the 1.x rules and
  lives in `Legacy/`. It goes away as the app moves over; don't add to it, or to `Shared/`.
- **The project was called Chexx.** The bundle ids (`SawyerChristensen.Chexx…`), the GitHub repo and
  the folder still are. Never change the bundle ids: they are the app's identity on the App Store, in
  Game Center, Firebase and Messages.

## Things worth knowing before you edit

- `GameSession` (`HexChess/Features/Game/GameSession.swift`) owns the position and is the only
  thing that plays a move on it. `apply(_:)` returns `[GameEvent]`; the scene reacts.
  Rules, outcome arithmetic and achievement conditions are testable without SpriteKit —
  see `GameSessionTests`, `GameOutcomeTests`, `AchievementRulesTests`.
- `GameScene.swift` is still large (rendering, input, CPU scheduling, Firestore, audio,
  persistence, the game-over sheet), but `finalizeMove` is no longer 535 lines: it applies
  the move and handles the events. It still replaces `session.state` wholesale in three
  places through a `gameState` passthrough — Phase 4's to close.
- Achievements are `AchievementID` cases, not string pairs. Use
  `AchievementManager.shared.unlock(_:)`, which also reports to Game Center; don't call
  `unlockAchievement(withID:)` and `reportAchievement(identifier:)` separately.
- There is **one** `AuthViewModel`, and its `init` is private so it stays that way. There
  used to be two (`MainMenuView`'s `@StateObject` and `AuthViewModel.shared`), agreeing
  only via shared `UserDefaults` keys.
- `GameScene` takes its achievements, persistence and review prompting as an injected
  `GameServices`, defaulting to `.live`. Tests pass spies instead — see
  `GameServicesTests`. Save files are named by `SaveSlot`, not string literals.
- User-defaults keys are `SettingsKey` cases. Use
  `@AppStorage(SettingsKey.foo.name)` and `UserDefaults.standard.bool(for: .foo)`.
- The 1.x rules live in the **`HexChessKit` framework** (`Legacy/`), which the app
  embeds and the extension links. Anything in there is `public` or it is invisible to both;
  a struct also needs an explicit `public init`, since a memberwise one is internal.
- `HexChessKit` ships **no resources and no localized strings**, on purpose. A framework
  must not reach for `Bundle.main` — under the extension that is the extension. Use
  `Bundle.kit`. Moving anything that localizes needs the string catalog split first, which
  is why `PieceNames` and `PromotionWindow` live in `Shared/` (built into both the app and
  the extension) rather than in the framework. New code that localizes goes in `HexChessKit/UI`,
  whose strings are its own (`Bundle.module`).
- **Every folder is a synchronized folder, so no source file needs a `project.pbxproj`
  edit** — add it to the right folder on disk and it builds. Which folder depends on which
  targets need it, because a synchronized folder's membership is per-target and the rule
  here is **one folder per membership set, so no exception lists**:

  | Put it in | if it is built by |
  | --- | --- |
  | `HexChess/` | the app alone |
  | `HexChessMessages/`, `HexChessWidgets/` | that extension alone |
  | `HexChessKit/UI/` | more than one of the app, its extensions and the UI tests (then it must be `public`) |
  | `Shared/` | the app **and** the iMessage extension — 1.x code only, don't add to it |
  | `Legacy/` | the 1.x framework — don't add to it |

  The package folders (`HexChessKit/`, `Tests/Core` and so on) are not synchronized folders at
  all: `Package.swift` lists them, and a new file in one simply builds from the command line. An Xcode
  that is already open does not see it: it keeps the file list it read when it opened the project, and
  fails with *"Cannot find '…' in scope"*. Clean Build Folder does not help; quitting Xcode (⌘Q) and
  reopening does. Tell Sawyer whenever you add one. Adding a shared file to
  `HexChess/` will not fail the build — the extension will just quietly not see it. Exception
  lists exist only for files a build setting points at and that must not ship as resources:
  `HexChess/Resources/Info.plist` and `HexChess.entitlements`, and each extension's `Info.plist`.
- **`MainMenuView.body` sits right at the Swift type-checker's limit.** Adding four inline
  modifier chains to it was enough to produce *"the compiler is unable to type-check this
  expression in reasonable time"*, pointing at a line nowhere near the change. If you hit
  that, do not simplify the thing you just added — move a chunk of `body` into a `private
  func ... -> some View`, which is type-checked on its own. `menuIcon(_:side:)` exists for
  exactly this reason. The error only appeared on the macOS build here, so see the next point.
- **Always build for macOS before trusting a project change.** A synchronized folder builds
  everything in it for every platform the target supports, and this app supports Mac. The
  two storyboards are iOS-only and are kept out of the Mac build by
  `EXCLUDED_SOURCE_FILE_NAMES[sdk=macosx*] = *.storyboard` on the HexChess target — delete that
  and the Mac build fails with `iOS storyboards do not support target device type "mac"`
  while every iOS build and both test suites stay green. `./scripts/test.sh` does **not**
  cover this; `xcodebuild build -scheme HexChess -destination 'platform=macOS,arch=arm64'` does.
- **The iMessage app and the Live Activity reach a phone only through a platform filter.** The
  HexChess target copies both extensions in, and its two `Embed Foundation Extensions` entries and
  two target dependencies carry `platformFilters = (ios, ipados)`, which keeps them out of the Mac
  build. From September to December 2026 they read `ipados` alone, and no iPhone or simulator build
  had either extension. Every test stayed green; Messages simply never listed the app.
  `AppBundleTests` now fails if that comes back; after changing them, look in the iPhone build's
  `HexChess.app/PlugIns` too.
- `GameScene` and `MGameScene` still share **38 identically-named functions**. That is
  source duplication, not shared target membership, and deleting it needs a real device:
  there are no tests for the iMessage extension at all.
- The domain is typed, as of Phase 2: `PieceColor`, `PieceType`, `Square` and `Move` live
  in `Legacy/Domain.swift`, and the rules are `static` members of `MoveGenerator`
  (`Legacy/MoveGenerator.swift`, formerly `PieceRules.swift`).
  The live check detector is `MoveGenerator.isKingInCheck`.
- **Their raw values are load-bearing.** `PieceColor`/`PieceType` raw values are the old
  strings, and `Square` encodes as its algebraic text, so saves written by shipped
  versions still decode. Don't rename a case without a migration.
- **`Square.algebraic` is computed, not stored, on purpose.** The CPU search creates
  millions of squares per move; storing a `String` would put a heap allocation in each
  one. Notation belongs at the edges — save files, SpriteKit node names, the move list.
- `GameState.status()` returns a typed `GameStatus`; `isGameOver() -> (Bool, String)` is
  gone. A terminal status becomes a `GameOutcome` via `outcome(sideToMove:)`, which also
  owns the Elo score for the result and the game-over window's method name.
- Still stringly: `GameState.gameStatus` ("ongoing"/"ended", effectively write-only) and
  the 19 raw `UserDefaults` keys. Phase 4 owns those.
- Editing `project.pbxproj` is scriptable with the `xcodeproj` ruby gem (installed), which
  is far safer than hand-editing. Xcode reloads the project when you do, so expect a
  reindex. Xcode 27 also rewrites the file in its own layout whenever it saves (each synchronized
  folder on one line), and the gem writes the older layout back: a diff of a hundred lines after
  either can be layout alone. Run `git status` before you edit it — an open Xcode may have saved
  changes since the last commit, and they are not yours to discard.

## Language modes differ per target

The package's modules and the `HexChessKit` framework (`Legacy/`) build in the **Swift 6
language mode**; the app and its extensions are still Swift 5.
That is deliberate and is fine — a language mode is per module. Keep the framework strictly
concurrency-clean (it has no suppressions and no `@unchecked` today), and don't "fix" a
Swift 6 error there by weakening it. Phase 7 in `docs/REFACTOR_PLAN.md` lists exactly what the
app target needs before it can follow.

## The CPU search runs off the main thread — keep it that way

`GameScene.cpuMakeMove` is `nonisolated` and takes its `GameCPU` as a parameter instead of
reading `self.gameCPU`. That is not style. An `.extraHard` search is allowed up to 3 seconds
(`GameCPU.minimaxMove`), and the hand-off is the one place in the app where running on the wrong
thread costs nothing visible in a test: the move played is byte-for-byte identical, so every
unit test and the UI suite pass either way, and the only symptom is a board that stutters for
three seconds. `GameSceneThreadingTests.testCPUSearchRunsOffTheMainThread` is the guard — it
injects a `GameCPU` subclass that records `Thread.isMainThread` inside `findMove`.

So, when touching anything on that path:

- Don't read scene state from inside `cpuMakeMove` before the `@MainActor` hop, and don't drop
  its `nonisolated`. If the compiler ever complains that `cpuMakeMove` can't call something,
  the fix is to make *that thing* `nonisolated`, never to un-`nonisolated` `cpuMakeMove`.
- `GameCPU`, `PonderCancellationToken`, `CPUDifficulty` and `LearnedEvalWeights` are all
  `nonisolated` **as well as** `Sendable`, and both are needed. `Sendable` lets the object
  cross threads; `nonisolated` keeps its methods off the main actor. With only `Sendable`,
  adopting `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` makes every `GameCPU` method
  main-actor-isolated and `cpuMakeMove` can no longer call `findMove` at all.
- `GameCPU`'s `@unchecked Sendable` rests on a narrow claim spelled out at the type: the
  transposition table is its **only** mutable state, and only `findMove`/`ponder`/`timedSearch`
  touch it, and `CPUSearchExecutor` serializes those. Adding a `var` to `GameCPU` breaks that
  claim — `difficulty` and `useLearnedEvaluation` are `let`s fixed at init for this reason.
  The scene does call `legalMoveCount`, `estimatedThinkingDuration` and `difficulty` on the
  main thread while a ponder pass may still be winding down, so "nothing touches a `GameCPU`
  off the executor" is *not* true and must not be written down as if it were.
- Anything new crossing onto the search thread must be `Sendable` for real. `GameState` and
  `Piece` were not, until this was checked — a `public struct` gets no implicit conformance
  outside its module, so the position snapshot was the one hand-off the compiler wasn't
  checking. They live in `HexChessKit`, which is Swift 6, so conformances there are verified.
- `isVsCPU`/`isPassAndPlay`/`isOnlineMultiplayer` are `nonisolated let` because `deinit` reads
  one of them and a `deinit` is nonisolated however the type is isolated. Don't make them `var`.

To check concurrency work without flipping the language mode, set
`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` **and** `SWIFT_STRICT_CONCURRENCY = complete` on the
HexChess target only — Swift 5 reports them as warnings. `complete` on its own reports nothing
whatsoever, so it is not a useful check and is deliberately not enabled in the project. Set it
per-target, not on the xcodebuild command line: project-wide it breaks the Firebase SDK's own
sources before it reaches ours.

## Test conventions

- UI tests address controls by **accessibility identifier** (`A11y` in
  `HexChessKit/UI/AccessibilityIdentifiers.swift`, which the app and the UI tests both get
  from `HexChessUI`), never by visible text — every menu string is localized.
- UI tests launch the app with `-uiTesting`, which skips Firebase, Game Center and push,
  and isolates saved games to a Documents subfolder. See `AppEnvironment`.
- **Any singleton whose `init` touches `Auth.auth()` or `Firestore.firestore()` must check
  `AppEnvironment.isUITesting` first**, or it traps the moment something reaches it under
  UI test. `AchievementManager` was missing that guard and crashed the app in Phase 4 the
  instant it stopped being reached lazily. A green unit run will not catch this: the unit
  tests host the app with Firebase configured.
- The 1.x board's hexagons are SKNodes and **cannot** be reached from XCUITest; interaction
  with it belongs in unit tests against `GameScene`. The new `BoardView` can be tapped: each
  tile is an accessibility element, `A11y.Board.tile("f5")`. Launching with `-boardTrial game`
  (or `promoting`) opens `BoardPlayground` in place of the menu; `BoardTrialUITests` does, and so
  does the **HexChess Board Trial** scheme, which runs a Release build for trying it on an iPhone.
- `./scripts/test.sh` perft baselines pin move generation: depth 1 = 51 (matches the
  published Glinski figure), depth 2 = 2586 (measured). A change to either means move
  generation changed — treat it as a bug in your change, not a baseline to update.
- Two characterization tests pin behaviour that is **wrong on purpose**: resuming a saved
  game resets the 50-move clock and repetition history, and the decoder leaves derived
  state stale. Don't "fix" them while refactoring; that's a separate change with its own
  test update.

## Project conventions

- `TO DO.md` is the roadmap; `TO DO_agent.md` / `TO DO_human.md` split open tasks by who
  does them. Auto-dev works top to bottom and never starts anything under 💡 Ideas.
- End commit messages with:
  `Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>`
