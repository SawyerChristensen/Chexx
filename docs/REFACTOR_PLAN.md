# Hex Chess — Architecture Audit & Refactor Plan

Audit of `auto-dev` @ `d13fb28`. ~14,200 lines of Swift across 4 targets
(Chexx app, HexChessLite iMessage extension, ChexxWidgets, ChexxTests).

## Where this left off

Branch `app-rewrite`: Phases 0–3 and 6 done, Phases 4, 5 and 7 partly done.

**Verification state:**

| Check | State |
| --- | --- |
| Unit (165 tests) | verified green |
| `MenuNavigationUITests` (9) | verified green |
| `SettingsUITests` (5) | verified green |
| iOS build, all four schemes | verified green |
| **macOS build** | verified green |

Both suites were run at the end of every phase below, and the branch is green at its tip.

**Two things worth internalising about what the suites do and do not catch.** Phase 4 broke
the app on starting a game — `AchievementManager.init` calling `Auth.auth()` unguarded —
and all 157 unit tests passed; only the UI suite caught it. Phase 6 broke the **macOS**
build, and every iOS build *and* both suites passed; only building for Mac caught it. The
suites are necessary and they are not sufficient: a project-level change wants
`xcodebuild build -scheme Chexx -destination 'platform=macOS,arch=arm64'` too, and
anything touching the iMessage extension wants a device, because the extension has no
tests at all.

**And a third, from Phase 7's CPU search work: some regressions are invisible to a passing
suite by construction.** If the CPU search moved onto the main thread, every one of the 165
unit tests and all 14 UI tests would still pass, because the move played is identical — the
only symptom is a board that freezes for up to three seconds. A test that cannot fail is
worth nothing, so `GameSceneThreadingTests` was checked by mutation: replacing the
`CPUSearchExecutor.enqueue` call with an inline `MainActor.run` makes it fail with *"the CPU
search ran on the main thread"*, and it passes again once that is reverted. Worth doing for
any test whose job is to pin a non-functional property — threading, allocation counts, the
perft baselines — because such a test passes just as readily when it is checking nothing.

`SettingsUITests` had never been run since the toggle fix landed in Phase 1 —
`XCUIElement.tap()` on a SwiftUI `Toggle` hits its *label*, which does not flip it, so
`flip(_:)` in `ChexxUITestCase` taps the trailing edge where the switch actually sits. That
fix works: all five pass, so Phase 1 is genuinely done rather than merely committed.

Running the tests:

```
./scripts/test.sh          # unit
./scripts/test.sh --ui     # UI
./scripts/test.sh --all    # both
```

**Two cautions learned the hard way.** UI runs boot simulators, whose poster extensions
can pin several cores; shut down the ones you used afterwards (not `shutdown all`: other
sessions share them, see CLAUDE.md). And killing a UI run mid-flight orphans
`/usr/libexec/testmanagerd`, which is worth killing too when no other run is using it.

`Chexx/HCLiquidGlass.icon/icon.json` is left uncommitted on purpose — Icon Composer
autosaved it (glass layers on, `lighting` individual, shadow `neutral` → `none`). That
is an icon change, not a refactor change, so it is yours to commit or revert.

What to pick up next, in the order I'd do it: the Swift 6 CPU search hand-off (the only
remaining piece that is both real design work and test-covered), then deleting
`MGameScene`'s duplicated half with a device in hand, then Phase 4's `OnlineGameService`
alongside a fake. Phase 5's string-catalog split is now optional polish rather than a
blocker — see Phase 6. Each section below says what the work actually is.

## Status

Work is on the `app-rewrite` branch.

| Phase | State |
| --- | --- |
| 0 — Safety net | **done** — 29 characterization tests; the suite is 157 tests as of Phase 5 |
| 1 — UI test target and test mode | **done** — `ChexxUITests`, offline launch mode, 14 UI tests, suite verified green |
| 2 — Typed domain | **done** — `PieceColor`/`PieceType`/`Square`/`Move`, `MoveGenerator` |
| 3 — Extract the engine from the scene | **done** — `GameSession`, `GameEvent`, `GameStatus`/`GameOutcome`, `AchievementRules` |
| 4 — Services behind protocols | **partly done** — see below for what is left |
| 5 — `HexChessKit` framework | **partly done** — the framework exists and holds the rules core; no longer blocks Phase 6 |
| 6 — All folders synchronized | **done** — one folder per membership set; zero shared files left in `Chexx/` |
| 7 — Swift 6 | **partly done** — `HexChessKit` is in the Swift 6 language mode; the app is not. The CPU search hand-off and ActivityKit are done; Firebase is what is left |

Phases 0 and 1 are additive: new test targets, new test files, and launch-argument
guards that do nothing on a normal launch. Phase 2 is the first phase to touch shipping
code, and it is type-level only — no behaviour was meant to change, and none did: the
perft baselines still read 51 at depth 1 and 2586 at depth 2, and every characterization
test passes untouched (including the two that pin *wrong* behaviour on purpose).

One ordering change from the original plan below: `ChexxTests` was converted to a
synchronized folder first, out of phase order, because test files then need no
`project.pbxproj` edit — every test added since has been picked up from disk. The
app's own `Chexx/` folder still cannot move until Phase 5 extracts the shared code.

### Correction to the audit: the shared surface is 16 files, not 8

The audit below counted only compile phases. Counting resources too, `Chexx/` holds
**16** files built by more than one target — which is the exact contents of the future
`HexChessKit`, and the exact reason `Chexx/` cannot become a synchronized folder yet:

| File | Also built by |
| --- | --- |
| `GameState.swift`, `PieceRules.swift`, `PieceNames.swift` | HexChessLite |
| `AudioManager.swift`, `HapticManager.swift`, `PlatformColor.swift`, `PromotionWindow.swift` | HexChessLite |
| `Localizable.xcstrings` | HexChessLite |
| `check.caf`, `piece_move.caf`, `piece_move_light.caf`, `game_win.mp3`, `game_loss.mp3` | HexChessLite |
| `GameLiveActivityAttributes.swift` | ChexxWidgets |
| `AppEnvironment.swift` *(added in Phase 1)* | HexChessLite |
| `AccessibilityIdentifiers.swift` *(added in Phase 1)* | ChexxUITests |

The five sounds and the string catalog matter: it means `HexChessKit` ships resources,
not just code, so it needs `Bundle.kit` lookups exactly as `PocketPokerKit` does.

---

## Part 1 — How the app works today

### The shape

```
ChexxApp (@main)  →  MainMenuView (NavigationStack)  →  GameView (SwiftUI shell)
                                                            │
                                                            ▼
                                                    GameScene (SpriteKit)
                                                            │
                        ┌───────────────────────────────────┼────────────────────┐
                        ▼                 ▼                 ▼                    ▼
                  GameState/rules    GameCPU search   9 global singletons   Firebase / files
```

`GameView` is a thin shell: it owns five `@State` strings, builds a `GameScene`, and
wires five closures back out of it (`redStatusTextUpdater`, `whiteStatusTextUpdater`,
`whiteStatusTextMiniUpdater`, `moveHistoryUpdater`, `animationActivityUpdater`).
Everything else happens inside the scene.

### The nine findings

**1. `GameScene.swift` (1,970 lines) *is* the application.**
It owns board rendering, touch/mouse input, the authoritative `GameState`, CPU
scheduling (a pondering actor + a serial executor), achievements (23
`unlockAchievement` call sites), Elo writes, Firestore move sending, audio, haptics,
Live Activity updates, save-file writes, and review prompts. `finalizeMove` is a
single 535-line function taking 10 positional parameters, inside which board
mutation, achievement checks, a network send, and a sound effect are interleaved
line by line.

**2. Two live `AuthViewModel` instances.**
`MainMenuView.swift:21` creates `@StateObject var authViewModel = AuthViewModel()`,
while `AuthViewModel.shared` also exists and is written by `GameScene` (Elo, 3 sites),
`AppDelegate` (FCM/device tokens) and read by `MultiplayerManager`. `ProfileView`
receives the `@StateObject` one through the single `.environmentObject` call at
`MainMenuView.swift:464`. Both instances run `init()`, so both hit Firestore at launch
and both write the same `UserDefaults` keys. The Elo shown in the profile agrees with
the Elo just earned only because one instance happens to re-read `UserDefaults` that
the other wrote.

**3. ~1,000 duplicated lines between the app and the iMessage extension.**
`GameScene` and `MGameScene` share **38 identically-named functions** — board
generation, hit-testing, highlighting, promotion and game-over presentation, piece
animation. `HexagonNode`, `AdaptiveSpriteView`, `HexagonEdgeRectangleShape`,
`ColorInvertIfDarkModeModifier`, `LiveActivityManager` and `AppDelegate` each exist
twice. The copies have already drifted: `HexagonNode.createHexagonPath` uses
`CGMutablePath` in the app and `UIBezierPath` in the extension.

Separately from that duplication, 16 files in `Chexx/` are *shared* by target
membership rather than copied — see the correction above.

**4. Stringly-typed domain.**
`Piece.color: String`, `Piece.type: String`; squares are either `"g10"` or `(Int, Int)`.
Rules live as 20+ free functions in the global namespace (`validMovesForRook`,
`isKingInCheck`, `generateAllMoves`, …) taking `inout GameState`. Every dispatch is
`case "pawn":` with a `default:` that silently returns no moves — a typo is a legal
position with no legal moves rather than a compile error.

**5. No injection seams.**
`Firestore.firestore()` is a stored property on `AuthViewModel`. Persistence is free
functions (`saveGameStateToFile`, `loadGameStateFromFile`, `deleteGameFile`) over a
`GameFileStore.shared` queue, keyed by magic filenames (`"currentSinglePlayer"`,
`"currentPassAndPlay"`). 19 raw `UserDefaults` / `@AppStorage` keys are spread across
8 files. Nothing above the rules layer can be faked, so nothing above the rules layer
is unit-testable.

**6. Non-reactive reads of observable state.**
`GameView.body` reads `MultiplayerManager.shared.opponentName`,
`.opponentProfileImageURL`, `.opponentCountry` and friends directly, with no
`@ObservedObject` on that singleton. Those reads don't establish a dependency, so
opponent info redraws only as a side effect of an unrelated `@State` change.

**7. Scattered cross-cutting logic.**
The same Elo-update block appears three times in `GameScene` (lines 1081, 1266, 1373).
Achievement unlocking is 23 inline call sites rather than one rule evaluated against a
finished game.

**8. Tests cover rules only.**
65 test functions (XCTest) across 10 suites — **all 65 pass today** (~10s on an
iPhone 17 simulator), concentrated on `GameState`, the rules, and achievement
conditions. There is **no UI test target**. The unit tests use `TEST_HOST` = the app
bundle, so running them boots the real app and configures Firebase; the five
`GameSceneInteractionTests` additionally activate the real `AVAudioSession` on the
main thread, which the runtime warns about on every run.

Baseline command (the invocation matters — see Phase 0):

```
xcodebuild test -project Chexx.xcodeproj -scheme Chexx \
  -destination 'id=<simulator-udid>' -resultBundlePath <fresh-path>
```

**9. Project hygiene.**
`SWIFT_VERSION = 5.0` (deployment targets are iOS 17.0/17.5 and macOS 14.0, so
`@Observable` is available but unused). Mixed grey `PBXGroup` (`Chexx`, `ChexxTests`)
and blue synchronized folders (`HexChessLite`, `ChexxWidgets`). The ChexxWidgets
scheme isn't shared.

### What is already good — and stays

- The rules core is pure, well-commented, and already has a tuple fast path so the
  CPU search never round-trips through algebraic notation.
- Zobrist hashing with `makeMove`/`unmakeMove`, incremental material tracking.
- `GameFileStore`'s serialized write queue, and the `CPUSearchExecutor` actor.
- The HexPgn byte encoding (2 bytes/move) and the recent move-history work.
- The engine work from updates 1.6 (iterative deepening, null-move pruning, LMR,
  opening book, pondering).

---

## Part 2 — Target architecture

Matching the house style already used in PocketPoker and QuestLog:

```
HexChessKit/                    ← new embedded framework (mirrors PocketPokerKit)
  Rules/        GameState, Piece, PieceColor, PieceType, Square, Move, MoveGenerator, Zobrist
  Notation/     HexPgn, AlgebraicNotation, MoveNotation
  Board/        HexBoardNode, HexagonNode, BoardGeometry, BoardInput
  Audio/        AudioEngine
  Assets.xcassets, Sounds        ← piece art + sounds, shipped once

Chexx/
  App/          ChexxApp, AppDelegate, AppRouter, RootView
  Models/       Achievement, Country, CPUDifficulty
  Features/
    Menu/       MainMenuView …
    Game/       GameView, GameSession, MoveHistoryStrip, PromotionWindow, GameOverWindow
    Profile/    ProfileView, LeaderboardView, CountryPickerSheet
    Online/     GameLinkSheet, RandomMatchSheet
    Tutorial/   TutorialSheet
    Settings/   SettingsWindow
  Services/
    Auth/       AuthService + FirebaseAuthService
    Online/     OnlineGameService + FirestoreOnlineGameService
    Engine/     GameCPU, CPUSearchExecutor, LearnedEvalWeights
    Achievements/ AchievementService, GameCenterService
    Persistence/  GameStore + FileGameStore, SettingsStore
    LiveActivity/, Review/, Haptics/
  Design/       Tokens.swift, Components/
  Platform/     PlatformColor, PlatformModifiers, UIApplication+ActiveScene

HexChessLite/   Messages-specific views only; board comes from HexChessKit
ChexxTests/     unit + integration
ChexxUITests/   new XCUITest target
```

Every folder becomes a synchronized (blue) root group — PocketPoker's project uses
five of them and only three legacy groups.

---

## Part 3 — Phases

Each phase ends with a green test run and its own commit. Any boundary is a safe
stopping point.

### Phase 0 — Safety net *(no behavior change)*
- `scripts/test.sh` wrapping the correct `-destination` and a clean result bundle
  (the obvious invocation silently exits 0 without running anything when the
  device/OS pair doesn't exist).
- Characterization tests that pin today's behavior before anything moves:
  - **HexPgn round-trip** — encode → decode → encode over a corpus generated by
    `SelfPlayGenerator`.
  - **Move counts (perft-style)** at depths 1–3 from the opening and ~10 fixture
    positions.
  - **Full-game replay** — `applyHexPgn` over fixtures, asserting final board,
    game status, Elo delta, and the exact set of achievements unlocked.
- This is the regression harness that makes phases 2–5 verifiable rather than hopeful.

### Known gap left open after Phase 1

The offline mode only engages when `-uiTesting` is passed, which the UI tests do and the
unit tests do not. Unit tests are hosted *in* the app, so running them still executes
`ChexxApp.init()` → `FirebaseApp.configure()`, still authenticates Game Center (every
unit run logs `GKError 2`), and `GameSceneInteractionTests` still activates a real
`AVAudioSession` on the main thread, which the runtime warns about.

None of that fails today, but it is real flakiness waiting to happen. The fix is to
generalise the flag to cover any test host and set it on the Chexx scheme's test action
too. Left alone deliberately: the unit suite is green, and widening a launch-mode flag
to 65 existing tests deserves its own change rather than riding along here.

### Phase 1 — UI test target and a test mode
- New `ChexxUITests` target + shared scheme.
- A `-uiTesting` launch argument that substitutes offline fakes for auth, online play
  and Game Center, and points persistence at a temp directory. Without this, UI tests
  on this app would hit Firebase and be flaky by construction.
- Accessibility identifiers on board tiles, menu buttons and sheets.
- Flows: launch → vs CPU → make a legal move → move history updates; pass-and-play
  rotation; promotion sheet; game over → rematch; settings toggles persisting;
  resuming a saved game; tutorial; menu navigation.

### Phase 2 — Typed domain — **done**

What landed, and why each piece:

- **`Domain.swift`** (new, built into the app *and* the extension): `PieceColor`,
  `PieceType`, `Square`, `Move`, and `Piece` itself, which moved out of `GameState.swift`.
- **Raw values are the old strings.** `PieceColor.white.rawValue == "white"`, and `Square`
  encodes as its algebraic text. So every `Codable` payload already on disk still decodes
  — a saved `GameState`'s `whiteKingPosition` is still `"g1"`, a save file's `cpuColor` is
  still `"black"`. The persistence characterization tests pass unchanged, which is the
  proof.
- **`Square` carries column/row; `algebraic` is computed, never stored.** This is the
  performance property the old design protected by hand: every generator existed twice,
  once on `(Int, Int)` and once on `String`, so the CPU search never round-tripped through
  notation. `Square` is two `Int`s — the same size and triviality as the tuple — so the
  fast path stopped being a separate path and became the only one. Measured on
  `MoveGenerationBaselineTests` in isolation: **3.79s before, 2.4s after**. It got faster,
  because check detection used to re-parse the king's `String` position on every call.
- **`MoveGenerator`** replaces `PieceRules.swift`'s twenty-odd global free functions.
  The file is renamed, not just edited; read the new file rather than the diff.
- **The dispatch switches are exhaustive.** This was the point. Every
  `case "pawn": … default: return []` is now a `switch` over `PieceType` with no
  `default:`, so a misspelling is a compile error instead of a legal position in which a
  piece has no legal moves. `PieceNames.localized` lost its `default: type.capitalized`
  fallback too, which would have shown an untranslated English word to every non-English
  player.
- **Deleted:** the commented-out `isKingInCheck` and `generateAllMoves` at the end of
  `PieceRules.swift` (the latter had not compiled since the board became a flat array);
  `boardToHex`, `parsePosition` and `isValidPosition` (now `Square`'s own members); the
  seven `String` wrapper generators; the `unmakeMove(_:to:undoInfo:)` overload that
  ignored both of those arguments; `GameCPU`'s private `SearchMove` (it *was* `Move`);
  the `(Bool, String)` king-sight overload whose description string no caller read; and
  `MessagesViewController`'s `enum PlayerColor`, a second enum for `PieceColor`'s job.
- **Five hand-written promotion-offset `switch`es** (two in `GameState`, two in
  `GameScene`, one in `MGameScene`, plus copies in two test helpers) became
  `PieceType.hexPgnPromotionOffset`.
- **`""` for "no winner"** on a draw became `PieceColor?`, matching what
  `GameOverWindow` already documented.
- **Deliberately left alone:** `GameState.gameStatus` and the `"checkmate"` /
  `"stalemate"` / `"check by …"` status strings (Phase 3 turns those into `GameEvent`s);
  `positionStringToInt`/`positionIntToString`, the HexPgn codec, because the off-by-one
  promotion identity the tests pin lives there; `finalizeMove`'s ten positional
  parameters, which Phase 3 owns; and `@AppStorage("singlePlayerHumanColor")`, one of the
  19 raw settings keys Phase 4 gives a typed home.

Found in passing, not fixed (behaviour-preserving phase): `GameScene.cpuMakeMove` builds
a CPU promotion as `Piece(color: .black, …)` rather than the CPU's actual colour, so a
promotion by a White CPU — possible since the player can choose to play Black — would
produce a Black piece. Worth its own commit with a test. Also `GameState.gameStatus`
("ongoing"/"ended") is written in two places and read by one test assertion and nothing
else; it is vestigial.

### Phase 3 — Extract the engine from the scene — **done**

`finalizeMove` was 535 lines taking ten positional parameters. Inside it, board mutation,
achievement checks, a Firestore write, Elo arithmetic, a sound effect, a Live Activity
update and a file save were interleaved line by line, and because it was a method on an
`SKScene`, none of it could be tested.

What landed:

- **`GameSession`** (`@MainActor`, `@Observable`) owns the position and is the only thing
  that plays a move on it. `apply(_:)` returns `[GameEvent]`; `legalMoves(at:)`, `status`
  and `moveHistory` are the read side. `status` is stored rather than computed, because
  evaluating it means a full legal-move scan and `apply` already had to do one.
- **`GameEvent`** is deliberately three cases — `.moved(MoveContext)`, `.check`,
  `.ended(GameOutcome)`. Events say what happened on the board; they do not enumerate
  achievements, which would just have moved the 23 `if`s behind an enum.
- **`GameStatus` and `GameOutcome`** replace `isGameOver() -> (Bool, String)`. The Bool
  was always derivable from the String, and the String was sometimes a *sentence* —
  `"check by g4, h5"` — which `updateGameStatusUI` took back apart with a
  `replacingOccurrences` and a comma split to recover the squares it needed. The squares
  were right there before they were formatted into prose. `GameOutcome` also owns the
  Elo score for a result (1/0, 0.75/0.25, 0.5/0.5) and the method name the game-over
  window shows, both of which were literals at three call sites.
- **The three duplicated Elo blocks are one** `finishOnlineGame(outcome:)`. They differed
  only in the score and the method name, which now come off the outcome.
- **`AchievementRules`** holds the conditions that are functions of the move and the
  resulting position. The ones that turn on *who is playing* rather than on the board —
  Hex Machina, Hexceeded Hexpectations, Friendly Hexchange, Hexceptional Win — stay with
  the scene, which is what knows the game mode. Both paths were collapsed onto the
  existing `isLocalUser(_:)`, which already encoded the per-mode logic three branches had
  been re-deriving.
- **`AchievementID`** replaces 23 pairs of string literals — a snake_case local id and an
  UpperCamelCase Game Center identifier that had to agree, with nothing checking that they
  did, and which are not mechanically related (`great_hexcape` reports as
  `TheGreatHexcape`). `AchievementManager.unlock(_:)` does both halves.
- **51 new tests**, which is the phase's point: the engine, the outcome arithmetic and the
  achievement conditions all run without SpriteKit. `GameSessionTests` is 14 tests in
  0.014 seconds.

Two latent bugs fixed, because the fix *is* the extraction rather than a change made
alongside it:

- En passant capture now happens in the engine. It used to happen in
  `GameScene.updateGameState`, *inside* an `if let capturedPieceNode = findPieceNode(...)`,
  so clearing the board depended on finding a sprite; and its condition did not require
  the capturing pawn to have moved diagonally onto an empty square, which
  `GameState.makeMove` — the path the CPU search sees — always did. The two could
  therefore disagree about the position. Now one of them does it and reports the square it
  emptied, and the scene removes that sprite.
- `PieceNames.localized` had already lost its untranslated-English fallback in Phase 2.

Still on the scene, for Phase 4: the scene replaces `session.state` wholesale in three
places (a loaded save, a rematch, an opponent's move rebuilt from HexPgn), reached through
a `gameState` passthrough property. Those three paths want to be methods on the session.
The five closure callbacks to `GameView` are also still closures rather than observation.

### Phase 4 — Services behind protocols — **partly done**

Landed:

- **`AchievementService`, `GameStore`, `ReviewPrompting`**, gathered into a `GameServices`
  struct that `GameScene.init` takes with a `.live` default, so no existing call site
  changed. `SaveSlot` replaces the magic `"currentSinglePlayer"`/`"currentPassAndPlay"`
  filenames at ten call sites.
- **`SettingsKey`**: the 17 user-defaults keys the app owns, in one place, plus typed
  `UserDefaults` accessors. `AppEnvironment`'s UI-test reset now iterates
  `SettingsKey.allCases` instead of a hand-maintained list that had already drifted — it
  carried `"wobbleEffect"` and `"rotateBoard"`, which are SKAction/CAAnimation keys and
  were never user defaults at all.
- **One `AuthViewModel`.** The audit's second finding. `MainMenuView` created a second
  instance as its own `@StateObject` while `AuthViewModel.shared` also existed; both ran
  `init()`, so both hit Firestore at launch and both wrote the same `UserDefaults` keys.
  `init` is now private, so a second one no longer compiles.
- **`GameView` observes `MultiplayerManager`.** The audit's sixth finding: `body` read its
  `@Published` properties with nothing observing it, so the opponent's name, flag and
  photo appeared only when some unrelated `@State` change happened to invalidate the view.
- **12 new tests** using a spy achievement service and an in-memory store, playing real
  moves through a real `GameScene` and asserting what it asked its services to do — which
  is the thing that was impossible before.

**A crash this phase caused, found by the UI suite and fixed:** `AchievementManager.init`
called `Auth.auth()` with no `AppEnvironment.isUITesting` guard, unlike
`MultiplayerManager.init`, which has always had one. It got away with it because nothing
touched `AchievementManager.shared` until a move was played, and XCUITest cannot play a
move — board hexagons are SKNodes. Making `GameServices.live` the default argument of
`GameScene.init` reaches it at scene construction, so a latent trap became a crash on
starting a game. The 157 unit tests all passed through this; only `./scripts/test.sh --ui`
caught it. Worth remembering before trusting a green unit run on anything that touches
app startup.

**Still to do in this phase:**

- `AuthService` and `OnlineGameService` protocols. `MultiplayerManager` is the app's least
  testable surface (Elo writes, Firestore listeners, matchmaking) and the one most worth a
  seam, but it is also the one a test here cannot verify at all — there is no Firebase in
  the test environment — so wrapping it is a change that would ship unverified. It wants
  doing deliberately, with a fake exercised by tests written at the same time.
- `GameCenterService` is effectively already behind `AchievementService`:
  `AchievementManager.unlock(_:)` is the only caller of
  `GameCenterManager.reportAchievement` now.
- The `@Observable` migration. `GameSession` is `@Observable`; everything else is still
  `ObservableObject`, and `GameView` still takes five closures from the scene rather than
  observing it.
- `ReviewRequestManager`'s three own user-defaults keys, and `AchievementManager`'s
  per-achievement and progress keys, are still private string constants rather than
  `SettingsKey` cases. They are at least each declared once.

### Phase 5 — `HexChessKit` embedded framework — **partly done**

The framework exists, is embedded in the app and linked by the extension, and holds the
rules core: `Domain`, `GameStatus`, `MoveGenerator`, `GameState`, `SettingsKey` and
`AppEnvironment`, about 2,900 lines. Those six files are no longer members of two targets.

The runtime arrangement is the one the plan called for, and it was checked rather than
assumed:

- `HexChessKit.framework` is embedded in `Chexx.app/Frameworks`.
- The extension's binary links `@rpath/HexChessKit.framework/HexChessKit`.
- Its runpath already included `@executable_path/../../Frameworks`, which from
  `Chexx.app/PlugIns/HexChessLite.appex/` resolves to `Chexx.app/Frameworks`.

The app side is verified at runtime, not just at link time: the UI suite launches the real
app, and the unit suite hosts it, and both pass.

**What is left, and why it stopped here:**

- **`Localizable.xcstrings` cannot simply move.** Every `NSLocalizedString` in the app
  resolves against `Bundle.main`, so moving the catalog into the framework would break
  every string in the app rather than relocate it. The framework needs its *own* catalog
  holding only the strings framework code asks for, which means splitting the existing one
  — a change that has to be read string by string, not scripted. That is what blocks
  `PieceNames` and `PromotionWindow` from moving, since both localize.
- **The move sounds** (`check.caf`, `piece_move.caf`, `piece_move_light.caf`,
  `game_win.mp3`, `game_loss.mp3`) and `AudioManager` are the other resource case. The
  `Bundle.kit` accessor they will need is already in place and documented; nothing uses it
  yet.
- **`MGameScene`'s duplicated half is still there.** This is the big prize — about a
  thousand lines, and the two copies have already drifted (`HexagonNode.createHexagonPath`
  uses `CGMutablePath` in the app and `UIBezierPath` in the extension). It is also the part
  that cannot be verified here: there are **no tests for the iMessage extension at all**,
  and a build succeeding says nothing about whether a Messages extension still works. That
  is a change to make with a device in hand, not one to land unverified overnight.
- Consequently `Chexx/` still cannot become a synchronized folder, so **Phase 6 is still
  blocked**: `PieceNames`, `PromotionWindow`, `AudioManager`, the five sounds and the
  string catalog remain shared by target membership.

One note for whoever picks this up: `Chexx.app/PlugIns` is empty in Debug simulator
builds, so the extension is not embedded there. That predates this phase — the "Embed
Foundation Extensions" phase is present and not install-only — and it means a simulator
Debug run never exercises the extension's framework lookup. Check that on a device or an
archive build.

### Phase 6 — All folders synchronized — **done**

**It was never actually blocked on Phase 5.** The reasoning above — that the shared code
had to move into `HexChessKit` first — conflated two different things. What a synchronized
folder needs in order to carry no exception list is *one folder per target-membership set*.
Moving code into a framework is one way to get that. Putting the shared files in their own
folder is another, and it is far cheaper: target membership does not change, so every
`Bundle.main` lookup and the string catalog resolve exactly as before. Phase 5's blocker —
splitting the string catalog so a framework can own localized code — does not apply.

The thirteen files that were built by more than one target are now grouped by which targets
build them, each in a folder named for what it is rather than for the fact that it is
shared:

| Folder | Built by | Holds |
| --- | --- | --- |
| `Chexx/` | Chexx | the app — 31 files, **no shared members left** |
| `Shared/` | Chexx + HexChessLite | `AudioManager`, `HapticManager`, `PlatformColor`, `PieceNames`, `PromotionWindow`, `Localizable.xcstrings`, `Sounds/` (5) |
| `LiveActivity/` | Chexx + ChexxWidgets | `GameLiveActivityAttributes` — the app/widget contract |
| `TestSupport/` | Chexx + ChexxUITests | `AccessibilityIdentifiers` |
| `HexChessKit/` | HexChessKit | the rules core |
| `HexChessLite/`, `ChexxWidgets/`, `ChexxTests/`, `ChexxUITests/` | themselves | unchanged |

Every one is a synchronized root group. `Frameworks` and `Products` are still grey because
they are virtual groups that hold no files on disk; that is normal and cannot change.

All eleven moves into `Shared/` are pure renames — `git` reports zero content change — so
this phase is behaviour-preserving by construction, not by argument.

Exception lists are now only used for files that build settings reference and that must
*not* be bundled: `Info.plist` in each of the four target folders, plus
`Chexx.entitlements`. `GoogleService-Info.plist` is deliberately not excepted, since
Firebase reads it out of the bundle.

Closes the TO DO items *"Main app target folder is grey in Xcode while the iMessage
extension is blue"* and *"Whole-project folder reorganization (after both folders are
blue)"*.

**Three traps, for anyone converting another folder.** Each of these built clean on iOS and
would have been easy to miss:

- **Variant groups.** Removing a `PBXVariantGroup` does not remove its per-language
  children. Leave them behind and they stay in the build phase, so the synchronized folder
  compiles those files a *second* time: `Multiple commands produce conflicting outputs` on
  `LaunchScreen.storyboardc` and `Main.storyboardc`. The fix is to delete the group's
  children too, and then sweep the project for file references no longer reachable from the
  main group.
- **What a synchronized folder sweeps up.** It builds everything in the folder, so a stray
  file becomes a build input. Check the folder's contents before converting, and remember
  that anything a build setting points at (`Info.plist`, entitlements) needs an exception or
  it ships as a resource. `HCLiquidGlass.icon` is handled correctly without help — Xcode
  treats it as an opaque bundle and compiles it, rather than walking into its eight files.
- **Per-file platform filters are silently lost, and only macOS notices.** The two
  storyboards were explicit build files carrying `platformFilters = (ios, ipados)`. A
  synchronized folder has no build files, so that filter vanished and they started
  compiling for Mac: `iOS storyboards do not support target device type "mac"`. Every iOS
  build and both test suites stayed green through this — **only building for macOS caught
  it.**

  The fix in place is `EXCLUDED_SOURCE_FILE_NAMES[sdk=macosx*] = *.storyboard` on the
  Chexx target. Worth knowing what did *not* work: the exception set has a
  `platformFiltersByRelativePath` map, which looks like the native translation and writes
  into the project correctly, but the build system ignored it for a resource inside
  `Base.lproj` — the storyboards still compiled for Mac. It was removed rather than left
  in place looking load-bearing.

  Before converting any folder, grep the old `PBXBuildFile` entries for `platformFilter`
  and carry each one across. In this project the only others are on the two `.appex` embeds
  and two target dependencies, all `ipados`, none of which a folder conversion touches.

**Still open from the original plan:** the house-style `App/ Models/ Features/ Services/
Design/ Platform/` layout *inside* `Chexx/`. That is now pure cosmetics — with the folder
synchronized, subfolders need no project edits at all, so it is `git mv` and nothing else.

### Phase 7 — Swift 6 — **partly done**

`HexChessKit` builds in the **Swift 6 language mode**, with no suppressions and no
`@unchecked`. It needed no changes at all: Phases 2 and 3 had already made the domain
value types with explicit `Sendable` conformances, which is most of what strict concurrency
asks for. This is also the module that matters most, because it is the code the CPU search
actually computes on, on a background executor, against its own copy of the position.

The app target is **still Swift 5**, deliberately. I took it to Swift 6 with
`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and `SWIFT_APPROACHABLE_CONCURRENCY = YES` —
which is the right shape for this app, since nearly all of it is main-thread — and that got
the whole target down to about ten errors in three families. Then I reverted it, because
one of those families is a real redesign and the other two are on the code paths this
environment cannot verify. What is left, concretely:

1. **ActivityKit is not annotated for strict concurrency in this SDK.** `Activity` is not
   `Sendable`, yet `update` and `end` are nonisolated `async` methods on it, so calling them
   is "sending" the activity out of whatever region holds it — from the main actor, from
   inside an actor, from anywhere. No annotation on our side fixes that; the import has to
   say the module predates the checking. **This one is already done and kept:**
   `LiveActivityManager` now holds the activity in an actor rather than a `static var`
   (which was nonisolated global mutable state), and imports ActivityKit
   `@preconcurrency`. Both are improvements under Swift 5 too, which is why they stayed.

2. **Firebase callbacks** — six `sending 'completion'` errors in `MultiplayerManager`, where
   a main-actor-isolated closure is handed to a Firestore API that is not annotated. Almost
   certainly `@preconcurrency import FirebaseFirestore`/`FirebaseAuth`, but it is on the Elo
   and matchmaking paths, and **there is no Firebase in the test environment**, so a green
   build proves nothing about them.

3. **The CPU search hand-off** — **this one is done and kept.** It was the only real design
   work left in Phase 7, and it is worth doing under Swift 5 because it makes a threading
   invariant the app already depends on explicit and enforced, rather than true by habit.

   `GameScene.cpuMakeMove` ran the search on `CPUSearchExecutor`'s thread against a private
   copy of the position and then hopped to `@MainActor` to animate and apply — correct, but
   implicit. Under default-MainActor isolation it would have become main-actor-isolated, which
   runs a search budgeted at up to 3 seconds *on the main thread*: a stuttering board, with no
   compile error and no failing test, because the move played is identical either way.

   What is now in place:
   - `cpuMakeMove` is `nonisolated` and takes its `GameCPU` as a parameter instead of reading
     `self.gameCPU`. `startCPUTurnIfNeeded` resolves the engine once on the main thread (and
     `guard let`s it, replacing three implicit unwraps) and hands it across.
   - `CPUSearchExecutor.enqueue` takes its closure as `@Sendable`, so the compiler checks the
     call sites' captures instead of taking them on trust. Both were audited: `startPondering`
     captures no `self` at all, and `startCPUTurnIfNeeded` now takes `self` weakly in the
     enclosing `Task` and re-binds it once with `guard let self`. The weak capture had to go on
     the *outer* `Task` to mean anything — weak only on the inner closure is theatre, since the
     `Task` holds the scene strongly across the whole search regardless, and the compiler says
     so (`#ImplicitStrongCapture`). The re-bind is not style: referring to the `Task`'s mutable
     optional `self` from inside the `@Sendable` closure is itself a race.
   - `GameCPU` is `@unchecked Sendable`, with the claim written down at the type and narrowed
     to what is actually true. **The invariant as first stated — "all access is serialized by
     `CPUSearchExecutor`" — is false.** `startCPUTurnIfNeeded` calls `legalMoveCount` and
     `estimatedThinkingDuration` and reads `difficulty` on the main thread, off the executor, at
     a moment when a ponder pass may still be winding down (cancellation is only observed at
     0.25s slice boundaries). Those are safe because they touch no mutable state — so the claim
     recorded is the narrow, checkable one: *the transposition table is the only mutable state,
     and only `findMove`/`ponder`/`timedSearch` touch it, and those are serialized.* To keep it
     that way, `difficulty` and `useLearnedEvaluation` are now `let`s fixed at init
     (`useLearnedEvaluation` moved to an init parameter, which `LearnedEvalWeightsTests` passes).
   - `PonderCancellationToken` likewise, and both it and `GameCPU` are `nonisolated` as well as
     `Sendable`. **That distinction is the real lesson of this piece of work.** The two do
     different jobs: `Sendable` says the object may cross threads, `nonisolated` says its
     methods are not pinned to an actor. With only the first, default-MainActor isolation makes
     every `GameCPU` method main-actor-isolated, and a `nonisolated cpuMakeMove` then cannot
     call `findMove` *at all* — and the tempting way out of that error is to drop `nonisolated`
     from `cpuMakeMove`, which compiles, passes everything, and silently puts the search back on
     the main thread. `CPUDifficulty` and `LearnedEvalWeights` needed the same treatment, the
     latter because `evaluateGameState` calls it from the innermost search loop.
   - **`GameState` and `Piece` were not `Sendable`.** Phases 2–3 gave `Square`, `Move`,
     `PieceColor` and `PieceType` explicit conformances, and a public struct gets no implicit
     one outside its module — so the single most important hand-off in the app, the position
     snapshot crossing onto the search thread, was the one the compiler was not checking. Both
     now conform, and because `HexChessKit` is in the Swift 6 language mode the compiler
     *verifies* it rather than taking the word for it.
   - `isVsCPU`/`isPassAndPlay`/`isOnlineMultiplayer` are `nonisolated let`, which is what lets
     the nonisolated `deinit` keep reading `isOnlineMultiplayer`.

   None of these annotations changes runtime behavior under Swift 5 — there is no inferred
   isolation for `nonisolated` to remove yet. They are precisely the statements that have to be
   true before the mode can flip, written down where the compiler will hold them.

   **The performance claim is now tested, not asserted.** `GameSceneThreadingTests`
   (`testCPUSearchRunsOffTheMainThread`) injects a `GameCPU` subclass that records
   `Thread.isMainThread` when `findMove` is called, drives the real `startCPUTurnIfNeeded`
   path, and fails if the search ever ran on the main thread. That is the guard against someone
   resolving a future isolation error the wrong way. The compile-time half is `cpuMakeMove`
   being `nonisolated`; this is the runtime half, and it is the one that still fails if the
   search is simply called inline.

   **Measured, not assumed.** `SWIFT_STRICT_CONCURRENCY = complete` on the Chexx target alone
   reports **nothing at all** — zero diagnostics — because under Swift 5 without default
   isolation the app's types are nonisolated and there are no boundaries to check. So it was
   **not** left on: it would read like protection in the build settings while checking nothing,
   which is worse than absent. The diagnostics that matter only appear with
   `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` alongside it — a per-target setting, since
   applying it project-wide breaks the Firebase SDK's own sources. Under that pair, measured on
   clean builds of the branch tip and of this change:

   | | before | after |
   | --- | --- | --- |
   | `GameScene.swift` | 9 | 5 |
   | whole app target | 54 | 50 |

   The four that went are the three `sending`/`@Sendable`-closure errors on the enqueue path and
   the `isOnlineMultiplayer`-in-`deinit` error. The five left in `GameScene` are pre-existing and
   unrelated to the search: four in the "Thinking…" `Timer` closure (`dotCount` and
   `whiteStatusTextUpdater` — main-runloop UI, not the search), and `deinit`'s call to
   `stopPondering()`, which needs `ponderToken` to become a lock-protected `nonisolated let`
   holder before a nonisolated `deinit` may touch it. The remaining 45 are the Firebase and
   main-actor-UI families below, which this environment cannot verify.

   The CPU opponent *is* covered — `GameSceneInteractionTests`, `GameSceneThreadingTests` and
   the UI test `testPlayingAsBlackLetsTheCPUOpenAndRecordsItsMove` all exercise it.

---

## Risks and limits

- **Phases 3–5 rewrite the heart of the app.** Phase 0's characterization tests are
  what keep that honest; they come first for exactly this reason.
- **XCUITest cannot see SKNodes.** Board interaction will be addressable only as far
  as the scene exposes accessibility elements for tiles. Where that gets impractical,
  board coverage stays in integration tests against `GameSession` plus a headless
  scene, and the UI tests cover the SwiftUI chrome. "Extensive UI tests" for a
  SpriteKit board means mostly-integration coverage with a UI smoke layer on top.
- **Online multiplayer and Elo are the least testable areas** and the easiest to
  regress silently. Phase 4's protocols are what bring them under test.
- Suggested review point: stop after Phase 1 and look at the harness before
  committing to Phase 3 onward.
