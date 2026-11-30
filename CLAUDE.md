# Hex Chess (Chexx)

Glinski's hexagonal chess for iOS and macOS. SwiftUI shell, SpriteKit board, Firebase
for accounts and online play, Game Center for achievements and the leaderboard.

Targets: `Chexx` (app), `HexChessLite` (iMessage extension), `ChexxWidgets` (Live
Activity), `ChexxTests` (unit), `ChexxUITests` (XCUITest).

## Running the tests

```
./scripts/test.sh          # unit
./scripts/test.sh --ui     # UI
./scripts/test.sh --all    # both
```

Use the script, not a bare `xcodebuild test`. A `-destination` whose name/OS pair does
not exist makes xcodebuild print the device list and **exit 0** — a broken command that
looks like a passing run. The script resolves a concrete simulator UDID first and greps
for `** TEST SUCCEEDED **` rather than trusting the exit status.

After a UI run: `xcrun simctl shutdown all`. Simulator poster extensions otherwise pin
several cores. If you kill a UI run mid-flight it orphans `/usr/libexec/testmanagerd`,
which is worth killing too.

## In-flight work: the architecture refactor

**Read `REFACTOR_PLAN.md` before changing anything structural.** It holds the audit, the
seven-phase plan, and a "Where this left off" section with the verification state of each
suite. Work lives on the `app-rewrite` branch.

Phases 0 and 1 are done (characterization tests, a UI test target, an offline launch
mode). Phases 2–7 are not started. Do not redo phase 0 or 1 work — check `git log` on
`app-rewrite` first.

## Things worth knowing before you edit

- `GameScene.swift` (~1,970 lines) is effectively the application: rendering, input,
  game state, CPU scheduling, achievements, Elo, Firestore, audio, persistence.
  `finalizeMove` alone is ~535 lines with 10 positional parameters.
- There are **two live `AuthViewModel` instances** — `MainMenuView`'s `@StateObject` and
  `AuthViewModel.shared`. They agree only via shared `UserDefaults` keys. Phase 4 fixes
  this; until then, know which one you are touching.
- `GameScene` and `MGameScene` share **38 identically-named functions**. 16 files in
  `Chexx/` are built by more than one target. That is why `Chexx/` is still a grey
  classic group while the other folders are blue synchronized folders — a synchronized
  folder belongs to one target, so the shared code has to move to a framework first
  (Phase 5). `ChexxTests/` and `ChexxUITests/` are already synchronized, so test files
  need no `project.pbxproj` edit.
- The domain is stringly typed: `Piece.color`/`type` are `String`, squares are `"g10"`
  or `(Int, Int)`. Rules are free functions taking `inout GameState`.
- `isKingInCheck` and `generateAllMoves` in `PieceRules.swift` are commented out, and
  `generateAllMoves` no longer compiles. The live check detector is
  `isKingInCheckUsingKingSight`.
- Editing `project.pbxproj` is scriptable with the `xcodeproj` ruby gem (installed), which
  is far safer than hand-editing. Xcode reloads the project when you do, so expect a
  reindex.

## Test conventions

- UI tests address controls by **accessibility identifier** (`A11y` in
  `AccessibilityIdentifiers.swift`, compiled into both the app and the UI test target),
  never by visible text — every menu string is localized.
- UI tests launch the app with `-uiTesting`, which skips Firebase, Game Center and push,
  and isolates saved games to a Documents subfolder. See `AppEnvironment`.
- Individual board hexagons are SKNodes and **cannot** be reached from XCUITest. Board
  interaction belongs in unit tests against `GameScene`. The one end-to-end flow that
  needs no board tap is starting a game as Black, which makes the CPU open.
- `./scripts/test.sh` perft baselines pin move generation: depth 1 = 51 (matches the
  published Glinski figure), depth 2 = 2586 (measured). A change to either means move
  generation changed.

## Project conventions

- `TO DO.md` is the roadmap; `TO DO_agent.md` / `TO DO_human.md` split open tasks by who
  does them. Auto-dev works top to bottom and never starts anything under 💡 Ideas.
- End commit messages with:
  `Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>`
