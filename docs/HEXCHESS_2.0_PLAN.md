# HexChess 2.0 — plan

Written 2026-12-01 against `app-rewrite` @ `3f86371`. **Status: approved by Sawyer the same day, in
progress.** 1.5 is skipped (D1): everything goes into 2.0. The other defaults in section 10 stand.
Section 11 is the progress log.

This replaces the remaining phases of `REFACTOR_PLAN.md` (the rest of 4, 5 and 7). That file stays
as the record of how 1.x works and what its traps are.

---

## 1. The short answer

**Rewrite the core. Keep the shell.**

| Part | Verdict | Why |
| --- | --- | --- |
| Rules, position, moves | **Rewrite** | A move is played by four separate implementations that disagree with each other (section 2). |
| CPU search | **Port, then fix** | The techniques are sound. The port also removes two real bugs. |
| Board and game screen (`GameScene`, `MGameScene`) | **Rewrite** | 2,757 lines in two drifted copies. SpriteKit node names act as a second copy of the game state. |
| iMessage extension | **Rewrite on the shared board** | After the board is shared, only the Messages glue remains. |
| Online, auth, achievements, Elo | **Move and split** | The behaviour is fine. It needs fakes, smaller files, and no singletons. |
| Menu, profile, settings, tutorial | **Move and split** | Working SwiftUI in files that are too long. |
| Firebase, App Store identity, assets, localizations | **Do not touch** | Nothing to gain, everything to lose. |

It stays in the same repository and the same Xcode project. A brand-new project would mean
redoing signing, Game Center, Firebase, Sign in with Apple and the extension embedding, and none of
that makes code easier to find.

**Was the last refactor held back by adapting old code? Yes, for the core.** It did good work
(typed pieces and squares, 157 tests, synchronized folders, one achievement registry), but it was
required to preserve behaviour at every step. That is why it could not unify the four
move implementations: their behaviours differ, so any unification changes something.
Its tests are the most valuable thing it produced, and 2.0 reuses them as a specification.

**How it is built:** new packages go in beside the old code, one game mode switches over at a time,
and each phase deletes what it replaced. The app ships from any phase boundary.

---

## 2. What was measured

Everything below was run, not estimated. The 1.x rules and CPU were copied into a scratch Swift
package and exercised directly. No project file was changed.

### 1.x has four ways to play a move, and they disagree

| Implementation | Used by |
| --- | --- |
| `GameState.makeMove` / `unmakeMove` | CPU search, legality checks |
| `GameSession.apply` | Moves played in the app |
| `GameState.movePiece` | Resuming a save, catching up online, move history |
| `MGameScene.finalizeMove` | iMessage |

Counting every line of play from the opening ("perft"):

| Depth | CPU search path | App path | New table-driven generator |
| --- | --- | --- | --- |
| 1 | 51 | 51 | 51 |
| 2 | 2,586 | 2,586 | 2,586 |
| 3 | 137,858 | 137,858 | 137,858 |
| **4** | **7,282,757** | **7,282,632** | **7,282,418** |

The existing baselines stop at depth 2, so this never showed. After fixing only the en passant flag
in a scratch copy of `GameSession`, the app path gives **7,282,418**, matching the new generator.

### Bugs found

1. **The CPU cannot see checkmate.** A position with no legal moves is scored on material alone, so
   mate, stalemate and a quiet move look the same. With a mate in one on the board, Hard played it
   in **1 of 60** positions and Medium in 14 of 60; a random move scores about 1.2 of 60.
   `GameCPU.minimax`. The same logic is on `main` (1.3.2).
2. **En passant rights that never expire.** If one side double-steps a pawn and the other replies
   with a double-step, the first pawn stays capturable forever. In 90,000 random positions the app
   offered about 670 illegal moves, 18 of them onto an occupied tile. Present on `auto-dev` and
   `app-rewrite`, in the app and in iMessage. **Not** on `main`, which cleared every pawn.
3. **The CPU's search never clears en passant at all.** Its legal moves differed from the real
   game's in 1,681 of 12,000 random positions.
4. **Pondering mixes up sides.** Scores cached while pondering are from the human's point of view,
   and the CPU then reads them as its own. After 4 seconds of pondering, 2–3% of cached cutoffs had
   the wrong side's sign. Effect on strength: suggestive but not proven (120 positions, average loss
   2.2 pawns after pondering against 1.8 without).
5. **Resuming a save loses more than the 50-move clock.** Also the en passant right (174 of 11,916
   positions had different legal moves after resume), repetition history, and per-game achievement
   counters. Every one of these can be recomputed from the moves, **so old saves are fixed too.**
6. **Gliński's double-step rule is incomplete.** Officially, a pawn that captures onto another of
   its side's pawn starting tiles may still double-step. 1.x does not allow it. See decision D3.
7. **iMessage games never draw.** The 50-move and repetition rules are not recorded there.

Found while building phases 0 and 2:

8. **A king in check is never a draw.** 1.x reports "check" before looking at the draw rules, so
   perpetual check goes on for ever. It also does not count the starting position as a visit.
9. **The CPU gets worse the deeper it looks.** It picks at random among moves with the best score, but
   a deep search only gives a *bound* for moves no better than the best so far, so blunders can tie with
   it. Extra Hard scored 10.75 of 23 against Easy and 5.75 of 16 against Medium, and gave away 2.5 pawns
   or more in about a fifth of its moves. In a scratch copy with only that choice removed
   (`bestMoves.append(move)` in `GameCPU.minimax`), it did so in none of 40.
10. **Promoting does not restart the 50-move count**, though it is a pawn move.

2.0 fixes 8 to 10. Only `.extraHard` is ever used (`GameScene`), so every player will meet a stronger
CPU. See the strength note in section 7.

In those same 90,000 positions, the new generator and 1.x differed **only** on items 2 and 6.

### Variants as data costs nothing

The scratch generator takes a variant as a value and compiles it once into flat lookup tables
(0.6 ms). The search reads only the tables and never asks which variant it is.

| | 1.x | Table-driven |
| --- | --- | --- |
| Perft 4, release build | 4.0–4.3 s | **0.31 s** (about 13× faster) |
| Gliński, different pawn captures, 127-tile board | hardcoded | three values, no branches |

That speed is move generation only; total CPU speedup will be smaller. 1.x's generator is about
1,150 lines, mostly hand-unrolled left/centre/right cases.

### Corrections to the brief

| The brief says | Actually |
| --- | --- |
| 11 localizations | **25** (English + 24). `Localizable.xcstrings` has 162 keys, 123 translated. |
| A 535-line function mixing everything | Already split by the last refactor. |
| Port the engine as is | Port the *techniques*. Copying the code copies bugs 1, 3 and 4. |
| A test asserting both move paths agree | Right, and 1.x fails it at depth 4. |
| `swift test` under a second | Test execution, yes. Wall clock was 1.5–2.0 s for an empty suite, because SwiftPM itself takes that long. Perft 3 fits (0.4 s in debug); perft 4 takes 23 s in debug, so it goes in a separate release-mode check. |
| HexPgn is the only thing to preserve | Also the online document, the iMessage URL, settings keys and App Store identity (section 3). |
| SwiftUI Canvas | Canvas for the tiles, but ordinary views for the pieces (section 6). |

---

## 3. What must not break

**Data on players' devices (read forever):**
- Save files `currentSinglePlayer` and `currentPassAndPlay`: JSON with `date` (ISO 8601), `hexPgn`,
  and optional `cpuColor` (missing means Black).
- HexPgn v1: one variant byte, then two bytes per move. Promotion adds 91–94 to the destination,
  and White's promotion byte is offset by one from Black's.
- All `SettingsKey` names, `achievement_total_wins`, `achievement_winning_openings`, and the review
  prompt, per-achievement and iMessage win-count keys.

**Data shared with people still on 1.x (read *and* written):**
- iMessage URL items `hexPgn` (base64, **empty** in an invite), `blackPlayerID`, `over`.

> **Why this is separate from legacy save reading.** A save file belongs to one player, so a
> one-way legacy reader is enough. An iMessage thread has two players, and one may be on 1.x. So
> 2.0 must keep *writing* HexPgn v1 for Gliński games until 1.x is retired.

**Not shared any more: Firestore.** 2.0 plays online on its own server (`Backend/cloudflare`,
`docs/CLOUDFLARE_PLAN.md`), and 1.x and 2.0 cannot play each other online. The app neither reads
nor writes Firestore; FirebaseAuth stays in it for one thing, the claim: a 1.x player's old
Firebase sign-in, sent with 2.0's first sign-in so the server brings their account over (rating,
achievements, flag), then signed out of. The server reads 1.x's `users/{uid}` for the claim and
the launch-day import, so those fields still must not change in 1.x.

**Data shared with the server (read *and* written):** every request and answer between the app and
the server, an example of each in `Tests/Support/Wire`, which both sides' tests check
(`WireTests`, `wire.test.ts`). A move is `[from, to]` as HexPgn v1 writes it (promotion included),
the ply counted from 0. Each device's secret, in its keychain (`DeviceSecret`), is how the device
signs in to its account: a guest who loses it loses the account.

**Identity (permanent):** bundle ids `SawyerChristensen.Chexx`, `.HexChessLite`, `.ChexxWidgets`;
Firebase project `hexchess-2ca93` (for the claim, until phase C7 of `docs/CLOUDFLARE_PLAN.md`);
the Google sign-in URL scheme; the server's addresses, `https://hexchess.owlorchard.com/v1` and
staging's `https://hexchess-staging.owlorchard.com/v1` (the build setting `HEXCHESS_SERVER_URL`).

**Also:** the 20 Game Center ids exactly as spelled, the 25 localizations, macOS support, CPU
strength (measured by matches, section 7), and the iMessage app and Live Activity inside every iPhone
build (`AppBundleTests`).

---

## 4. Package boundaries

One Swift package, `HexChessKit`, at the top of the repository. Its `Package.swift` sits beside
`HexChess.xcodeproj`, so its tests and the app's share one `Tests/` folder.

```
Chexx/                             repository root (to be renamed HexChess, last)
├─ HexChess.xcodeproj
├─ Package.swift                   the HexChessKit package; swift test runs from here
├─ HexChessKit/                    everything more than one target shares
│  ├─ Core/                        HexChessCore: board, variants, position, moves, events, notation
│  ├─ Engine/                      HexChessEngine: search, evaluation, opening book, difficulty
│  ├─ Formats/                     HexChessFormats: saves, legacy readers, online/iMessage codecs
│  ├─ UI/                          HexChessUI: BoardView, pieces, promotion, shared strings and A11y ids
│  └─ CommandLine/                 hexchess: perft, benchmark, engine matches, self-play data
├─ HexChess/                       the app (section 6)
├─ HexChessMessages/               iMessage extension
├─ HexChessWidgets/                Live Activity
├─ Tests/
│  ├─ Core/ Engine/ Formats/ UI/   the package's tests: swift test, no simulator
│  ├─ Support/                     helpers, Fixtures/ (from 1.x), Oracle/ (1.x frozen)
│  ├─ App/                         the app's unit tests (Xcode)
│  └─ AppUI/                       XCUITest (Xcode)
├─ Backend/                        functions, firestore.rules
├─ docs/                           this plan and its history
└─ scripts/                        test.sh, localization and App Store scripts
```

**Dependency rule, one direction only:**

```
HexChessCore  ←  HexChessEngine
      ↑       ←  HexChessFormats
      └───────←  HexChessUI  ←  apps
```

- `HexChessCore` and `HexChessEngine` import **nothing**, not even Foundation. That is what makes
  the engine exportable to Android, Linux, the web (WebAssembly) or a server. The command-line tool
  is the first proof, and a Linux build in CI keeps it honest.
- `HexChessUI` is its own target, so nothing in Core, Engine or Formats can import SwiftUI. It is in
  the same package as the rules so that all tests live in one `Tests/` folder and one `swift test`
  runs them. The cost: a whole-package build needs SwiftUI, so a Linux job builds
  `--product hexchess` (which pulls in only Core, Engine and Formats) rather than everything.
- Replaces `Legacy/` (the 1.x `HexChessKit.framework`), `Shared/` and the shared half of
  `HexChessLite/`. Each target owns its strings and assets through `Bundle.module`, which removes
  the `Bundle.main` trap.
- The 1.x framework's module was also called `HexChessKit`, in `Legacy/`. Phase 8 deleted it, so
  `HexChessKit` means the package alone.
- Packages build in Swift 6 mode from day one. The app target follows once the old scene is gone.

### Core types

```swift
struct Game {                              // the truth: a variant and its moves
    let variant: Variant
    private(set) var moves: [Move]
    private(set) var position: Position    // derived; only init(replaying:) and playing(_:) set it
    private(set) var tally: GameTally      // checks, promotions, visited tiles, repetition: derived

    init(variant: Variant, replaying moves: [Move]) throws
    func playing(_ move: Move) throws -> (Game, [GameEvent])   // pure
}

enum GameEvent {
    case moved(MoveRecord)                 // piece, from, to, capture, promotion, en passant
    case check(Side, from: [Cell])
    case ended(Outcome)
}
```

The search uses a separate mutable `SearchBoard` with make/unmake and no allocation. A test plays
random games through both paths, for every variant, and compares legal moves, hash and status
after each move.

---

## 5. The variant type

```swift
struct Variant: Identifiable, Sendable {
    let id: ID                        // "glinski" — permanent, used in saves
    let rulesRevision: Int            // bump if a rule changes, so old games replay under old rules
    let board: BoardShape
    let pieces: [PieceKind]
    let setup: Setup                  // White's army + how Black mirrors it
    let promotion: PromotionRule      // which tiles, into which pieces
    let castling: [CastlingRule]      // empty for Gliński, McCooey
    let draws: DrawRules              // 50-move, repetition
    let scoring: Scoring              // stalemate: 0.75/0.25 in Gliński, 0.5/0.5 in McCooey
}

struct BoardShape {
    let cells: [HexCoordinate]        // any set of tiles; order defines the cell index
    let files: [Character]            // "abcdefghikl"
    static func hexagon(side: Int, files: String) -> BoardShape
}

struct PieceKind {
    let id: ID                        // "knight": also its art name and string key
    let letter: String                // "N"
    let value: Int
    let isRoyal: Bool
    let movement: Movement
}

enum Movement {
    case steps(slides: [HexVector], leaps: [HexVector])
    case pawn(PawnMovement)
}

struct PawnMovement {
    let push: [HexVector]
    let capture: [HexVector]          // Gliński: adjacent tile; McCooey: bishop direction
    let firstStep: [HexCoordinate: Int]   // tile → most steps allowed from it
    let enPassant: Bool
}
```

Gliński in full (this ran in the scratch build, in slightly rougher form):

```swift
static let glinski = Variant(
    id: "glinski", rulesRevision: 1,
    board: .hexagon(side: 6, files: "abcdefghikl"),
    pieces: .standard(pawn: .glinski),
    setup: Setup("Pb1 Pc2 Pd3 Pe4 Pf5 Pg4 Ph3 Pi2 Pk1 Rc1 Nd1 Qe1 Bf1 Bf2 Bf3 Kg1 Nh1 Ri1",
                 black: .flipped),
    promotion: .endOfFile(into: [.queen, .rook, .bishop, .knight]),
    castling: [], draws: .standard, scoring: .init(stalemateWinner: 0.75))
```

As built, names differ slightly: `longPushes` is keyed by tile name, a piece's `id` is a small number
the CPU can store in a byte, and its permanent `name` is what saved games use. `castling` is left out
until a variant that castles is added, because nothing could test it.

**Checked against real variants** (Wikipedia, *Hexagonal chess*):

| Variant | What differs | Covered by |
| --- | --- | --- |
| McCooey | 7 pawns, bishop-direction pawn captures, no double-step on the f-file, stalemate is a draw | values only |
| Shafran | 70-tile irregular board, triple steps, castling | values + `CastlingRule` |
| Grand Gliński | 169 tiles, new pieces (dragon, pegasus…), three-way pawns | values only |
| Mathewson | Not documented there. **Sawyer to supply the rules.** | unknown |
| Christensen | Sawyer's own. **Rules needed.** | unknown |
| Three-player variants | More than two sides | **not supported, on purpose** |

**One trade-off to know about.** The last refactor made piece types a Swift `enum` so a typo would
be a compile error. Here pieces are values, because a variant must be able to invent them. The
protection moves to a check that validates every variant, run by the tests: every setup letter,
direction and promotion target must exist.

---

## 6. The app

The app folder is grouped by feature. A feature folder holds its views, its logic and its models
together; there is no `Models/` folder, because the game's own types live in `HexChessCore`. Today's
files, with what phases 6 to 9 add in brackets:

```
HexChess/
├─ App/            HexChessApp, AppDelegate, QuickActionManager  [AppComposition, routing]
├─ Features/
│  ├─ Game/        GameView, GameScene, GameSession, GameCPU …  [GameController, GameScreen]
│  │  ├─ [Modes/]      CPUMode, PassAndPlayMode, OnlineMode — one file each
│  │  └─ [Reactions/]  Sound, Haptic, Save, Achievement, Online, LiveActivity, Review — one each
│  ├─ Achievements/  AchievementID, AchievementRules, AchievementManager
│  ├─ Online/      matchmaking, game links, leaderboard  [game document, Elo]
│  ├─ Profile/     profile, country list and picker  [the country list as a data file]
│  ├─ Home/        the home screen: tabs, top bar, Profile tab
│  └─ Menu/        the Play tab and its pages, settings, tutorial
├─ Services/       long-lived objects that talk to the outside world: auth, Game Center,
│                  notifications, Live Activity, review prompts  [protocol + live + fake each]
├─ Design/         small views and modifiers used across features
├─ Platform/       iOS/macOS differences
└─ Resources/      Assets.xcassets, the icon, Info.plist, entitlements, strings, music
```

**Folder rules.** No Swift file sits loose at the top of a target. A folder needs at least two files;
a feature that has one goes in its nearest neighbour until it grows. A file used by more than one
target goes in `HexChessKit/`, not in a shared folder. Each folder belongs to exactly one set of
targets, so the Xcode project needs no per-file exceptions.

```

- **`GameController`** (`@Observable`) holds the current `Game`, asks the mode who moves next, and
  hands each event to the reactions. It contains no sound, network or achievement code.
- **A reaction** is one small type with `func handle(_ event: GameEvent, in game: Game)`. "Where
  does the check sound happen?" has one answer.
- **`BoardView(position:, orientation:, highlights:, onMove:)`** owns no game state. Canvas draws the
  tiles once; each piece is a normal SwiftUI view. Reasons to keep pieces out of Canvas: animation
  is automatic, VoiceOver works, and **UI tests can finally tap the board**, which SpriteKit made
  impossible. Online catch-up of several moves at once then works too; 1.x only applies the last one.
- **No singletons.** 1.x has 68 `.shared` uses of its own types. `AppComposition` builds everything
  and passes it down.

### Where things live, and the cost of adding them

| To add | You touch |
| --- | --- |
| A variant | 1 file in `HexChessKit/Core/Variants/`, plus its name string |
| An achievement | 1 entry in `Achievements/`, plus 2 strings |
| A game mode | 1 file in `Modes/`, plus a menu row |
| A sound or haptic | 1 file in `Reactions/` |

These are the acceptance tests for 2.0. Phase 9 proves the first with McCooey.

---

## 7. Data formats and engine work

**New save format.** Versioned JSON: format version, variant id, rules revision, moves, players, CPU
settings, dates. Each move stores from, to and promotion separately, because HexPgn v1 cannot hold a
board much above 91 tiles: it folds promotion into the destination byte, which becomes ambiguous and
then overflows. Storing explicit moves, rather than an index into the legal-move list, means a future
rules fix cannot corrupt old games.

| Data | 2.0 reads | 2.0 writes |
| --- | --- | --- |
| Save files | v2, and v1 through `LegacyHexPgn` | v2. The v1 file is deleted only after v2 is written. |
| Online, iMessage: Gliński | v1 | v1 until 1.x is retired |
| Online, iMessage: other variants | v2 | v2, with a game status 1.x does not recognise |

HexPgn v1 is already compact, so this change is about correctness and variants. The efficiency gain
is in memory: 1.x's position stores notation, two board representations and counters; 2.0's is a flat
array of bytes plus a few integers.

**Non-Gliński online games need a guard.** The 1.x client joins any code without checking `status`;
only `firestore.rules` stops it, and those rules are still waiting to be deployed (`TO DO.md`).

**Engine order:** (1) port as negamax, which scores from the side to move and makes bug 4 impossible;
(2) mate and stalemate scores, fixing bug 1; (3) a fixed-size cache whose key includes side to move and
en passant, since 1.x's grows without limit; (4) then quiescence search, killer and history moves,
from `CPU_ENGINE_TECHNIQUES.md`.

**The search never runs on the main thread.** An Extra Hard search may take 3 seconds, and running it
on the main thread plays exactly the same move, so ordinary tests pass while the board freezes. In 2.0
the search lives in an `actor` in `HexChessEngine` that owns its cache outright. That replaces 1.x's
`@unchecked Sendable` on `GameCPU`, and one actor serves both pondering and the real search. Stopping a
ponder needs a flag *outside* the actor, since a running search blocks it, and requests must be queued
explicitly because actors do not promise first-in-first-out order (why `CPUSearchExecutor` exists). The app
target will default to the main actor, so nothing in the engine may inherit that. Port
`GameSceneThreadingTests.testCPUSearchRunsOffTheMainThread` (`3f86371`) **before** moving the CPU mode
over, and check that it fails when the search is deliberately put on the main thread. Until
`GameScene` is deleted, the 1.x rule in `CLAUDE.md` stands: never drop `nonisolated` from `cpuMakeMove`.

**Left in 1.x on purpose:** `GameScene.deinit` touching `ponderToken`, and the "Thinking…" `Timer`
closure. Both only matter if the app target moves to Swift 6, and phase 8 deletes `GameScene` first.

**Strength gate.** The 1.x rules and CPU are kept, frozen, in a test-only target (they compile as a
package after changing two import lines). Every engine change plays a match against it with
`hexchess match`. No change ships if it loses. Every level had to be set again: a CPU that looks past
captures is so much stronger that looking one move ahead beat 1.x's Medium 59 games to 0. The lower
levels now overlook a share of their moves, which still plays with a purpose. See decision D8.

**Beating 1.x is a weak test**, because of bug 9. Judge changes by `hexchess levels` too, and once the
engine is in the app, by matches between engine versions.

---

## 8. Naming: HexChess everywhere

Today "Chexx" names the project, app target, schemes, tests and widgets, while "HexChess" names the
kit and the extension. 2.0 uses **HexChess** for all of it.

| Now | 2.0 |
| --- | --- |
| `Chexx.xcodeproj`, target and scheme `Chexx`, `ChexxApp` | `HexChess.xcodeproj`, `HexChess`, `HexChessApp` |
| `HexChessLite` (iMessage) | `HexChessMessages` |
| `ChexxWidgets` | `HexChessWidgets` |
| `ChexxTests`, `ChexxUITests`, `ChexxUITestCase` | `HexChessTests`, `HexChessUITests`, `HexChessUITestCase` |
| `com.chexx.quickaction.*` | `com.hexchess.quickaction.*` (the plist and `QuickActionManager` together) |
| `Main.storyboard` | Deleted. It points at a `GameViewController` that no longer exists. |
| Dataset and weights filenames in `~/HexChessCollection` | Unchanged: they are outside the repository and scripts read them by name |

**Stays "Chexx" forever, invisibly:** the bundle ids in section 3. Changing them would make this a new
app with no players, Game Center scores or message history. The App Store name is already
"Hex Chess" and the Firebase project is already `hexchess`.

**Sawyer does, last:** the GitHub repository (old links redirect) and the `~/Documents/Chexx` folder.
Renaming the folder breaks open Claude sessions, Claude's project memory, and two lines of
`auto-dev.sh`, so do it when nothing is running.

---

## 9. Phases

Each ends with all tests passing on iOS **and** macOS, its own commit, and its old code deleted.
Size: S = one session, M = two or three, L = more.

| # | Phase | Size | Done when |
| --- | --- | --- | --- |
| 0 | **Freeze 1.x.** Export test fixtures from 1.x: saves, 200 games, achievements earned, Elo results. Commit the pending icon and string changes. | S | Fixtures committed, tag `v1-final` |
| 1 | **Rename to HexChess.** Mechanical, no logic. Done before new folders exist, so nothing is renamed twice. | S | No "Chexx" except bundle ids and history; a TestFlight build **upgrades** an installed copy and keeps its saves |
| 2 | **HexChessCore.** Rules, variants, notation. | M | Perft 1–4 = 51 / 2,586 / 137,858 / 7,282,418; differs from 1.x only where section 2 says |
| 3 | **HexChessFormats.** v2 saves, legacy reader, online and iMessage codecs. | S | Every phase 0 fixture loads; v1 output matches 1.x byte for byte |
| 4 | **HexChessEngine + command line.** | M | Beats frozen 1.x in a 200-game match; finds 60 of 60 mates in one; the search is proven to run off the main thread |
| 5 | **HexChessUI board.** Starts with a one-session trial on a real iPhone: drag feel, 120 Hz, iMessage memory. **If it feels worse than SpriteKit, stop and use a thin SpriteKit renderer behind the same `BoardView` interface.** | M | Playable in previews; UI tests tap tiles |
| 6 | **Pass-and-play, then CPU, on the new stack.** | M | Both modes off `GameScene`; a UI test plays a whole game |
| 7 | **iMessage on the new board.** Needs two real devices. | M | `MGameScene` deleted; 1.x ↔ 2.0 messages work both ways |
| 8 | **Online and services.** Protocols, fakes, composition root, no singletons. | L | `GameScene`, `MultiplayerManager`, `AuthViewModel` deleted; 1.x ↔ 2.0 online game works |
| 9 | **Menu, profile, settings; McCooey as proof.** Split long files, move the country list to data, Swift 6 in the app. | M | McCooey added by touching one file and one string |
| 10 | **Release.** Rewrite `CLAUDE.md` from scratch, device pass, TestFlight, 2.0. | S | Shipped |

Phases 2–4 touch nothing in the app, so 1.x bug fixes can ship while they happen.

**What no test here can verify, so a person must:** real Firebase, Game Center, push, Live Activities,
Messages between two devices, and how dragging a piece feels.

### Rules for agents during 2.0

- One subject per file. Target under 300 lines, hard limit 400, checked by `test.sh`. Data files exempt.
- New files go where section 6's folder rules say; shared code goes in `HexChessKit/`, never a new shared folder.
- A view `body` fits on one screen. Split it before the type-checker complains.
- Comments explain why the code is like this now. History belongs in git, not in file headers.
- Adding a variant never adds an `if variant ==`. Adding an achievement never edits a game mode.
- Build for macOS before calling anything done; iOS tests do not catch Mac breaks.

---

## 10. Decisions for Sawyer

D1 and D4 are decided. The rest use the default unless you say otherwise.

| | Decision | Default |
| --- | --- | --- |
| **D1** | `main` is at 1.3.2 (May); `app-rewrite` is 246 commits ahead and marked 1.5.0. Ship 1.5 first, or fold it all into 2.0? | **Decided: skip 1.5, go to 2.0.** Plan a longer TestFlight, since 2.0 now carries those commits too. |
| **D2** | Package boundaries and variant type (sections 4, 5) | As written |
| **D3** | Adopt Gliński's official double-step rule? Every old game still replays. | **Yes** |
| **D4** | SwiftUI board | **Decided: yes.** On an iPhone 17 on 2026-12-02 it felt the same as SpriteKit, ran at 100–120 updates a second with no gap over 17 ms, and settled at 40 MB in Messages. Tuning waits for 2.0's structure. |
| **D5** | Rules for Mathewson's and Christensen's | Needed from you, after phase 9 |
| **D6** | How long to support 1.x players online | Six months after 2.0, then require an update |
| **D7** | iOS minimum (now 17) | Keep 17 |
| **D8** | Which CPU level do people play? 1.x only ever uses Extra Hard, which bug 9 makes about as strong as 2.0's *Easy*. | **Medium, with a level picker in phase 6.** Easy is nearest to what players are used to. |

---

## 11. Progress log

| Phase | State |
| --- | --- |
| 0 — Freeze 1.x | **done.** Tag `v1-final`; 1.x rules and CPU in `Tests/Support/Oracle` (tests and matches only); 200 games, 4 save files and 210 Elo results in `Tests/Support/Fixtures`, all produced by 1.x code. |
| 1 — Rename | **done.** `HexChess.xcodeproj`, `Apps/`, `Tests/`, `Backend/`. Bundle ids, including the test bundles', unchanged; Mac, iMessage and widget builds checked. 165 unit and 14 UI tests pass. `scripts/` kept its name. **Sawyer:** part 5 of the 2.0 device pass below: install a TestFlight build over 1.x and check that a saved game, the settings and the sign-in survive. |
| 2 — HexChessCore | **done.** Perft 1–4 correct. The 200 saved 1.x games replay to the same board, move list, checks, promotions and result; random games differ from 1.x only by bugs 2 and 6. Playing in place and playing afresh agree in four variants, three of them invented for the tests. Run with `./scripts/test.sh --kit`. |
| 3 — HexChessFormats | **done.** `SavedGame` reads every shipped save and writes format 2; `HexPgnV1`, `OnlineMoves` and `MessageLink` give 1.x's bytes back for all 200 games. A game keeps the rules revision it began under, and older ones are replayed without legality checks. Online and iMessage formats for other variants wait until there is one (phase 9). |
| 4 — HexChessEngine, command line | **done.** Beat 1.x's Extra Hard 200–0, and, since bug 9 makes that a weak test, beat a scratch copy of 1.x with bug 9 repaired **96–0 with 3 draws** (0.1 s a move against its 3 s). 60 of 60 mates in one at every depth tried (1–4). The search is proven to run off the main thread; the test fails when forced onto it. 3.5 million positions a second on this Mac. Not done: a Linux or WebAssembly build, because no Swift SDK for either is installed here. Not tried on an iPhone. |
| 5 — HexChessUI board | **done (2026-12-02).** `BoardView` is playable in previews and in `BoardPlayground`, which measures drag smoothness and memory. Its tiles are accessibility elements (`A11y.Board.tile("f5")`), and a throwaway XCUITest host tapped, dragged, turned the board and promoted. Promotion is picked on the board. The app opens the playground when launched with `-boardTrial game`, and six app UI tests (`BoardTrialUITests`) tap, drag, refuse, turn, promote and undo on it. Debug builds of the iMessage extension have a Board trial button. The iPhone trial below passed, so D4 is yes: the SwiftUI board replaces SpriteKit. |
| Folders | **done (2026-12-02).** One package at the top (`Package.swift`, sources in `HexChessKit/`), every test in `Tests/`, no `Apps/` or `Packages/`. The app is grouped by feature (section 6), with no loose files; six oversized files were split, with no logic changes. `Shared/` and `Legacy/` are what is left of 1.x. 103 package, 165 unit and 14 UI tests pass; iOS, macOS, iMessage and widget builds succeed. |
| 6 — Pass-and-play and CPU | **done (2026-12-02).** `GameController` plays a `Game`, asks its `GameMode` (`Features/Game/Modes/`) for the moves nobody here makes, and hands each event to the reactions in `Features/Game/Reactions/`: sound, haptics, saves, achievements, review prompt. `EarnedAchievements` is 2.0's `AchievementRules`, and on every move and ending of the 200 recorded 1.x games it awards what 1.x awarded. Saves keep 1.x's file names; a 1.x game is read, continued, and written back in format 2 under the rules revision it began with. Pass & Play now runs on the new board (`GameScreen`, `GameTable`, `GameSetup`): the menu's three Pass & Play links open it, and a game in progress carries over from 1.x. Playing the CPU does too (`CPUMode`): the single-player menu has a level picker under "Play as" (Easy, Medium, Hard, Extra Hard; Medium until chosen, remembered in the new `SettingsKey.cpuLevel`, one line added to `Legacy/` so the UI tests' reset clears it). A resumed game keeps its level; a 1.x game takes the chosen one. The CPU ponders while the person thinks, never replies inside 0.35 s, and `CPUModeTests` times the main thread while Extra Hard thinks: a one-second stall there fails it. Both modes are off `GameScene`, which plays only online games now. 1.x's CPU is deleted (`GameCPU`, its learned weights, and the self-play and training tools that went with them), and the 1.x rules tests replay the 200 recorded games instead of games that CPU played at the start of every run. `GameUITests` plays a 17-move Pass & Play game to mate and a rematch by tapping tiles, and plays the CPU. That found a crash: under UI test, where Firebase is off, `AchievementManager.unlock` reached Firestore. It checks first now. 103 package, 190 unit and 21 UI tests pass; the macOS build succeeds. Not yet tried on an iPhone. |
| Menu spacing (from phase 9) | **done early (2026-12-02).** The main menu no longer checks width against height, which made the logo jump 105 points when a Mac window became taller than wide. The gap above the logo depends on the window's height alone, between 31 and 136 points, chosen so the main menu is centred and the logo stays put when a submenu opens (`MainMenuView.menuLogo`). The Mac window has a minimum size of 420 × 680 (`HexChessApp`), which fits the tallest submenu. When phase 9 splits `MainMenuView`, keep this: no orientation checks, and update `mainMenuHeight` if the main menu gains a button. |
| 7 — iMessage | **built; waiting on Sawyer's two-phone test (2026-12-02).** The iMessage app plays on `BoardView` over a `HexChessCore` `Game`. `MessageGame` (`HexChessFormats`) reads a bubble for the person on this device: their side (whoever invites plays Black), whose turn it is, the move they make, and the bubble to send next; `MessageBubble` is what a bubble in the transcript shows. Gliński bubbles stay in 1.x's format both ways: the recorded 1.x games, played bubble by bubble, give the links 1.x sent. One change: a draw no longer sets `over`, which 1.x reads as "the sender won" (bug 7); a 2.0 reader works draws out by replaying the moves. `MessagesGameModel` plays the moves, sounds and haptics; `MessagesViewController` only turns Messages' events into games and bubbles. `MGameScene` and `MGameView` are deleted, and so is `Shared/`: the sounds, haptics and `WaveText` are in HexChessUI, and the iMessage app has its own string catalog and no longer links 1.x's framework. The bubble pictures, the transcript view, the invitation, the menu, the "totalWins" count and the bundle ids are as they were. **The iOS 27 simulator cannot test bubbles:** Messages never activates a bubble's own view there, so bubbles are blank, for 1.x's code too. The board was checked in the simulator by opening it directly. 115 package, 191 unit and 21 UI tests pass; the macOS, iMessage and iPhone builds succeed, and the iPhone app carries both extensions. **Sawyer:** part 2 of the 2.0 device pass below. The phase is done when it passes. |
| 8 — Online and services | **built; waiting on Sawyer's online test (2026-12-02).** Online games play on `GameController` and `BoardView`, against players still on 1.x. `OnlineServer` is the server, with `FirestoreServer` live and `InMemoryServer` for tests and UI tests. `OnlineGameDocument` reads and writes `games/{code}` exactly as 1.x does (maker Black, joiner White, 1.x's `hexPgn` bytes, the two-step delete), `OnlineLobby` makes, joins, resumes and matchmakes, and `OnlineMatch` is one game; `OnlineMode` and `OnlineReaction` plug it into the controller, and `LiveActivityReaction` tells the Lock Screen. The opponent's moves are played on trust (`Game.playing(trusting:)`), since 1.x allows a few moves 2.0 does not. Ratings change as 1.x changed them, checked against the 210 recorded results. `OnlineTests` plays whole games between two devices, and against a simulated 1.x writing its own bytes, including a late en passant only 1.x allows. `GameScene`, `GameView`, `GameSession`, `MultiplayerManager`, `AuthViewModel` and `Legacy/` (the 1.x framework) are deleted. `AppComposition` builds `Account`, achievements, Game Center, review prompts, quick actions and the lobby once and hands them down; no type of the app's has a `.shared` but the iMessage app's `WinTracker`. It is the only place that chooses Firebase: under UI test and while the app hosts the unit tests, Firebase is never configured; until now the unit tests' host signed in to the real project at every run. `Account` replaces `AuthViewModel` behind `AccountBackend`, with 1.x's user-defaults keys. Found on the way: on `app-rewrite`, 1.x's `GameScene` had not sent its own moves since refactor phase 3 (the App Store version is fine). Random Match needs the matchmaking Cloud Function, which is not deployed (TO DO.md). 117 package, 65 unit (92 tests of 1.x code went with it) and 23 UI tests pass; the macOS, iMessage and iPhone builds succeed, and the iPhone app carries both extensions. **Sawyer:** part 3 of the 2.0 device pass below. The phase is done when it passes. |
| 9 — Menu, profile, settings; McCooey | **done (2026-12-03).** **McCooey's hexagonal chess came in one commit that changes one shipping file, `HexChessKit/Core/Variants/McCooey.swift`, and one string, `variant_mccooey`** (plus its tests). `VariantCatalogTests` fails if anything else that ships names a variant, so the next one costs the same. How: the VariantCatalog build plugin (`HexChessKit/Plugins/`; SwiftPM wants each plugin part in a folder of its own, hence two one-file folders) writes `Variant.all` from the files in `Core/Variants` as Core builds. McCooey's rules: the setup from the Wikimedia Commons diagram; pawns take diagonally, as a bishop moves; the f-pawns push one, the others two from where they start; en passant as Gliński; a stalemate is a draw. No source states promotion, so it is Gliński's. Its move counts, 31 / 947 / 33,307 / 1,157,852 (depths 1–4), are published nowhere: a second generator written from the rules alone agrees, and gives every Gliński figure too; depth 1 was also counted by hand. The single-player and Pass & Play menus have a variant picker ("Gliński \| McCooey", remembered in `SettingsKey.variant`); with more than one variant, Pass & Play opens its menu instead of starting at once. A saved game keeps its variant; online and iMessage stay Gliński's. Found on the way: a stalemate that scores as a draw still counted as a win everywhere (the result, sounds, haptics, achievements, review prompt); `Variant.winner(of:)` decides now. `MainMenuView` (568 lines) and `ProfileView` (728) are split by feature, and the 224 countries are `Countries.json`, read once. A new UI test checks that the tallest menu page, single player with a game to resume, fits under a full-size logo: the picker made the logo shrink by 20–30 points on an iPhone 17 and 17e, so it lost its heading, and the Mac window's smallest size went from 420 × 680 to 420 × 750. That figure is worked out from the iPhone's measurements, not measured on a Mac. `WinTracker.shared` is `WinCount`, handed down; the one `.shared` left among the app's own types is `ImageCache.shared`. The app and the iMessage app no longer copy `Pieces.xcassets`; `AppBundleTests` checks every piece picture is in HexChessUI's bundle in both. **Swift 6:** the app, the iMessage app and the widget build in the Swift 6 language mode with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, with no `@preconcurrency`, `@unchecked` or `nonisolated(unsafe)`; the test targets stay Swift 5. What is left is a risk at run time that no test here reaches: a callback from Firebase, Game Center, push or Messages arriving off the main thread would now stop the app. Each one either hops to the main actor itself or relies on Firestore's documented main-queue callbacks, so the phase 7 and 8 phone tests are now Swift 6 tests too. 128 package, 75 unit and 25 UI tests pass; the macOS, iMessage, widget and iPhone builds succeed, and the iPhone app carries both extensions. **`CLAUDE.md` is out of date** (the automatic permission check stopped this phase from editing it; phase 10 rewrites it): it still says the app is Swift 5, describes the old `MainMenuView`, and says nothing of the variant plugin, the menu-height test or the SDK callback rule. The hand-over note lists the lines. **Sawyer:** parts 1 and 4 of the 2.0 device pass below. |
| 10 — Release | **ready; shipping waits on Sawyer (2026-12-03).** `CLAUDE.md` is rewritten from scratch for 2.0 as it is now: shorter, without the history, and with phase 9's changes (Swift 6 and the rule for SDK callbacks, a variant as one file and one string, the tallest-menu test and the Mac's 420 × 750 window). The app, the iMessage app and the widget are version 2.0, build 3 (1.3.2 on `main` is build 2). `ImageCache.shared`, the last `.shared` among the app's own types, is handed down through `AppComposition` like the rest. A draft What's New for 2.0 is in `scripts/metadata.json`, in all 22 App Store languages, replacing 1.5's macOS notice; nothing is uploaded. Release builds succeed for iPhone (both extensions in `PlugIns`, all three at 2.0 build 3) and Mac. **The Mac app had no App Sandbox**, which the Mac App Store requires; at Sawyer's yes it has one now, with entitlements of its own (`HexChessMac.entitlements`: the sandbox, the internet, Sign in with Apple, Game Center, and the keychain groups Firebase and Google sign-in use on a Mac). A copy with another bundle id, signed ad hoc, ran sandboxed and offline with a seeded save and did not crash; signing in on the Mac is step 6 of the device pass, since no test here may reach Firebase. Push notifications are not enabled on the Mac. Also found: 46 strings were English-only in the 23 other languages; at Sawyer's yes they have machine-drafted translations now, marked Needs Review in Xcode for him to check. The App Store version on Sawyer's Mac is 1.4.0 (build 2), not `main`'s 1.3.2. 128 package, 78 unit and 25 UI tests pass; the macOS, iMessage, widget and iPhone builds succeed. **Sawyer:** the 2.0 device pass and *Before 2.0 ships*, below. The phase is done when 2.0 is on the App Store. |
| Home screen (2.0's new look) | **done (2026-12-03).** At Sawyer's word the menu of stacked hexagon buttons and four corner icons is replaced, and the new home screen is one of 2.0's big features. Three tabs along the bottom: **Play**, **Learn** (How to Play, which was a sheet and, on the Mac, a window of its own) and **Profile**. The bar is drawn by hand (`HomeTabBar`), not `TabView`, so that a game covers it and the Mac has the same bar. A top bar holds the page's title or the back arrow, the gear for settings on every tab, and on Play a trophy with the player's rating beside it, which opens the leaderboard (`LeaderboardButton`; until 2026-12-04 a profile icon that opened the Profile tab, with the leaderboard behind a trophy on that tab). Each page has one filled button: Single Player on the first page, with Pass & Play and Online outlined side by side under it; New Game in Single Player and Pass & Play; Random Match, or Resume when there is a game to resume, in Online, where Create Game and Join Game now sit side by side. The options carry a caption each (Variant, Play as, Level). The background is plain white, and the system's dark grey in dark mode (`MenuBackground`); Sawyer tried a warm paper colour and a faint hex grid and chose neither. A page is centred by spacers and scrolls only if it does not fit, so nothing is sized by the window's height any more. Gone: `MainMenuView`, `MenuCornerButtons`, the Mac's How to Play window. `testTheTallestSubmenuFitsOnScreen` replaces the logo test (single player with a game to resume: the back arrow on screen, Resume above the tab bar, with no scrolling), and new UI tests open each tab and the leaderboard. Play, Learn, Profile and Back have drafted translations in all 24 languages, marked Needs Review. 78 unit tests, the package's tests and the UI tests pass (`BoardTrialUITests.testPromotionIsPickedOnTheBoard`, which this does not touch, lost its runner twice before passing); the macOS, iMessage and widget builds succeed. Checked by eye on an iPhone 18 Pro, light and dark. **Not checked:** an iPad, and the Mac window at its smallest (420 × 750 is worked out, not measured); both are in the device pass. The draft What's New (`scripts/metadata.json`) now opens with it, in all 22 languages: "A new look: Play, Learn and Profile tabs, and a cleaner, lighter design." |
| Leaderboard's new look | **done (2026-12-04).** At Sawyer's ask, the leaderboard he had built by hand is redrawn in the home screen's style. The title sits where every tab has its own, with a round close button where the settings have theirs (the hexagon Close button at the bottom, `CloseButtonLabel`, is gone). The top three stand on a podium (`LeaderboardPodium`): hexagons in gold, silver and bronze around each player's flag, first in the middle under a crown. Fourth place on is one card with a hairline between rows (`LeaderboardRow`), ranks and ratings in figures of one width, names lined up whether or not a player has chosen a country. The player's own row carries a You tag, and while it is out of sight it is pinned along the bottom in the menu's outlined button shape; a tap there scrolls to it. The board loads as its own shape greyed out, and a failed load says so, with Try again. Found on the way: the page took the top bar's large accent-coloured font, so every name and rating was orange. `-uiTestingSeedLeaderboard` fills the in-memory server with sixty made-up players and puts the player 45th; a new UI test checks the pinned place and the scroll to it. Three new strings (You, the failed load, an empty board) have drafted translations in all 24 languages, marked Needs Review. 146 package, 86 unit and the 12 menu UI tests pass; the macOS, iMessage and widget builds succeed. Checked by eye on an iPhone 17 (light and dark) and a 13-inch iPad. **Not checked:** the Mac, where it opens as a sheet (built, not run). |
| Game Center accounts | **built; waiting on Sawyer (2026-12-04).** At Sawyer's word, Game Center is how a player signs in: download, open, and they are someone, with no sign-in page. Each time GameKit says who is signed in, `Account.adoptGameCenter` (`Account+GameCenter`) makes the account on this device that player's, in Firebase, where the rating and the leaderboard stay, so that Android can share them. A guest's account becomes the player's. Every Game Center player goes by their Game Center alias, a 1.x name included, on the server too, and again if they change it (`takeGameCenterName`); the profile shows it under their picture, with nothing to edit. A 1.x account keeps its id and everything with it (rating, achievements, flag); Apple and email sign-in come off it, Google stays for Android. If the player already has an account from another device, the older of the two is kept, with its rating, and the newer's achievements, win count and flag are added before it is deleted (a second Firebase app reaches the other account without signing out of this one). A different Game Center player on the device gets their own account, and the last one's achievements leave the device. Achievements earned before are reported to Game Center without banners. A player without Game Center is a guest: they play, online too, without a rating, and earn achievements, which join their Game Center account when they sign in. Their Profile tab asks them to sign in to Game Center (GameKit's own sheet if it offered one this launch, else where to find Game Center in Settings); 2.0 makes no new accounts with Apple or Google, which sit folded under "Signed in before 2.0?" for 1.x players coming back to theirs (email sign-in is gone). A Game Center account has no Sign Out and no Delete Account, and a Link Google Account button for Android. The Profile tab was redesigned on 2026-12-04: the picture in a hexagon with the name under it, Rating and Representing as two cards, and the achievements in one card, earned first, with Game Center's artwork beside each one earned. The leaderboard shows each player's Game Center photo in a hexagon (`avatar`, a 128-pixel JPEG in their document; Android will put the Play Games one there), with the flag after the name; a player who has not moved over gets the empty hexagon. 11 new unit tests (`GameCenterAccountTests`) cover each path with a fake server; nothing here can reach Game Center or Firebase, so none of it has run for real. Five new strings have drafted translations in all 24 languages, marked Needs Review; the six email strings are gone. Game Center sign-in is on in Firebase and the rules are deployed (2026-12-04; the Firebase command-line tool is installed on Sawyer's Mac, signed in as him). **Sawyer:** part 6 of the device pass. |
| Online on Cloudflare | **planned (2026-12-04).** At Sawyer's word, 2.0 plays online on a Cloudflare server of its own instead of Firebase, with a clean split from 1.x (the two cannot play each other) and no notice. The plan is `docs/CLOUDFLARE_PLAN.md`; its phases C1 to C7 are now the road to 2.0, about five weeks from the start of the server work. The Firebase Game Center account code above does not ship: its rules move to the server (that plan's §3.6), and the screens stay as they are. 1.x players keep their rating, achievements and flag, by an import on launch day and a claim on first launch. Nothing is built yet. **Sawyer:** the open defaults in that plan's section 12. |
| Host and Join (Pocket Poker's flow) | **built; waiting on Sawyer's phones (2026-12-04).** At Sawyer's word the Play pages work as Pocket Poker's do. Back is a button of each page's own, in its last row, and the top bar is the same on every page, with no title or back arrow: Single Player is New Game over Back and Resume, Pass & Play New Game over Back (and Resume when there is a game), Online Random Match over Host and Join, with Back (and Resume) under them. Every page is a featured button over a pair, and opening a page turns each button over into the one in the same place (`MenuSlot`); a second press while a page turns is ignored, since one used to land on New Game half way through and open a game. **Host:** Game Code makes the game and turns into its code, a letter to a slot, which shares it when pressed; Start then opens the board, which also opens by itself when a friend joins; leaving the page deletes a code nobody used. iMessage sends a Hex Chess bubble into a conversation from the app (`MessagesInvite`), to be played in the iMessage app; the app cannot know the sender's Messages id, so the bubble names its Black player `inviter`, and the iMessage app works out the sides from who sent it (`MessageGame`). 1.x reads it as an invitation and plays White, as it does any. There is no iMessage on a Mac, so Host there is Game Code over Back alone. **Join:** Enter Code turns into six slots with the keyboard up and Bluetooth into Join; or Bluetooth looks for someone nearby who pressed it too, with no code or internet: `NearbyMatch` over CoreBluetooth (`BluetoothLink`; MultipeerConnectivity is deprecated in the iOS 27 SDK), every device central and peripheral at once, messages as JSON (`NearbyMessage`) cut into 180-byte pieces. Each device puts the tokens of those looking in order and chooses its neighbour (first with second, third with fourth), and two pair once each knows the other has heard it choose; the lower token plays White, in White's variant if Black can play it. Every message carries all the moves, so a link that drops and comes back catches up. The app asks for Bluetooth (`NSBluetoothAlwaysUsageDescription`), and the Mac's sandbox allows it. Under UI test someone called Ada is always looking (`NearbyLobby.pretend`). `NearbyTests` pairs and plays devices in a room in memory. Two earlier rules failed it with three devices looking at once: the first paired all three with each other, the second had them choose round in a circle for ever; the rule as it is now was also run in a model of the messages, 2 to 7 devices in 7,200 random orders, some giving up part way, with no device paired on its own and none left looking that could have played. The new strings are English only so far. Checked by eye in the simulator on an iPhone 17 Pro: every page, typing a code, a code nobody made, Bluetooth against Ada, Host's code, Start and back. Fitted since around the iPhone Duo menu (`MenuArrangement`, `MenuLayout`): a page's pickers are its options, and these buttons the page's buttons under them. The Duo work's corner button stays too, the trophy on the main menu and a chevron back to it on a submenu (`MenuCornerButton`), so a submenu has both: that chevron, and its own Back, one page back, in its last row (`A11y.Menu.pageBack`). `testJoinTakesACode` now types into the code's field, which is drawn clear rather than at no opacity, since a field at no opacity is out of VoiceOver's reach and the tests'. Changed since at Sawyer's word (2026-12-05): where the chevron is at the top left (iPhone, iPad, Mac) a submenu has no Back of its own; the chevron goes one page back, on Join first putting away the code or the search. Only an iPhone Duo, which moves the chevron, keeps both. **Not checked:** Bluetooth between two phones and the iMessage bubble sent from the app (Part 2 step 12a and Part 3b of the device pass), an iPad, the Mac. **Sawyer:** quit Xcode with ⌘Q and open it again (two new files in the package). |
| Online on Cloudflare, C3: the app | **built (2026-12-05); the staging server (C5) went live the same day, so a build from Xcode or TestFlight plays online.** The app plays on the Cloudflare server. `HexChessAPI` (`Services/`) holds the session and the device's secret (in the keychain) and sends every request; `WorkerAccountBackend` and `WorkerServer` are built on it, and the opponent's moves come over a websocket (`GameSocket`, which reconnects and pings). `AccountBackend` and `OnlineServer` are narrower than Firebase's were: the server decides what a sign-in does (`signedIn`, `new`, `linked`, `switched`, `merged`) and the app takes its word; the app sends its own moves and the end it saw, and the server referees and rates both players. Firebase is down to FirebaseAuth, for a 1.x player's old sign-in, sent once with the first sign-in and then signed out of (`FirebaseLegacySession`); Firestore, Messaging, Crashlytics, Analytics and Dynamic Links are gone, with `FirestoreServer`, `OnlineGameDocument` and `FirebaseAccountBackend`, so the Firebase Game Center code above never ships. Push goes to the server as this device (`setDevice`), with Settings ▸ Online Turn Notification, and a turn notification's tap opens its game. `HEXCHESS_SERVER_URL` picks the server: staging for Debug and, until launch day, Release; `-serverURL` and `-devPlayer` put a Debug build on `npm run dev` as a made-up player. `InMemoryServer` keeps the server's rules: it referees, rates both players, makes a game against a guest count for neither, gives the same two players three rated games (the server: a day), and takes the ratings back when the two apps report different ends. `Tests/Support/Wire` holds every request and answer, recorded from `npm run dev`; `WireTests` and the server's `wire.test.ts` both read it. Found on the way: the game screen stopped the online mode the moment a game ended, which dropped the last move and the end report unsent, so the opponent never saw the mate and neither side saw its rating; a mode now hears `gameEnded()`, the online one keeps sending, and a move or report waiting for the network is tried again for half a minute after the screen closes. Two simulators played a whole game on `npm run dev` (`LocalServerUITests`), 17 moves to mate, each showing its rating change (+16 and −16), and the server's leaderboard agreed. 155 package, 159 unit and 40 UI tests pass (two skip: Learn's iPad test, and `LocalServerUITests` without a server), and the server's 566; the macOS, iMessage and widget builds succeed. Six new strings have drafted translations in all 24 languages, marked Needs Review. **Not checked:** Game Center's proof, push and the 1.x claim, which need a phone and the staging server. **Sawyer:** quit Xcode with ⌘Q and open it again (new files in the package's tests). |
| Photo in a game nearby | **built; waiting on Sawyer's phones (2026-12-05).** As Pocket Poker's nearby tables do it: the Game Center photo is kept on the device, 112 px and about 3 KB (`NearbyPhoto`), each time GameKit says who is signed in, since a game nearby may have no internet; a paired device sends it to its partner (`NearbyMessage` `photo`), and again whenever a link is remade. The receiver takes at most 8 KB and 512 px. `BluetoothLink` now keeps the pieces that are written and notified apart, and sizes pieces only by links in use. |
| Resign, Offer Draw, Undo | **built; waiting on Sawyer's phones and a staging deploy (2026-12-06).** Under the board, before the step buttons (`GameControls`), stands what the game's mode offers (`GameMode.actions`): an arrow that takes a move back against the CPU and in Pass & Play, a flag that resigns online, nearby and against the CPU (where nobody is asked: `CPUMode` ends the game at once, as the person's loss, and its saved file goes), a ½ that offers a draw online. Sawyer decided that the CPU allows Undo and that a game with one earns achievements as usual, so nothing about it is kept: `GameController.undo` goes back to before the last move made on this device (the CPU's reply too, or the person's move alone while the CPU thinks), the saved game follows, and a finished game is not undone, so a win is counted once. Resign and Offer Draw ask first, in the row's own place. Online they are requests (`POST …/resign`, `…/draw`, or the socket's `resign` and `draw`): the server ends the game (`resignation`, rated as a win and a loss; `agreement`, a half each) and both apps end it when they hear `over` (`GameMode.ending(after:)`), never by a report of their own. An offer stands until the other player answers or moves, and the offerer then waits two moves (`tooSoon`). `InMemoryServer` keeps the same rules; nearby a `resign` message carries the moves. A players' end is announced once on a device (its sound, its achievements, its win): a game opened again from its code is shown already over. The wire's new examples are in `Tests/Support/Wire`, checked from both sides. Since built (2026-12-06): a player away from the game is sent a notification of a resignation ("<name> resigned. You won!"), a draw offered and a draw accepted, and of the move that ends a game, which had none; every game notification is now in the phone's own language (a `loc-key` into `Localizable.xcstrings`, drafted in all 24 languages and marked Needs Review), and `WireTests` checks every one the server sends against the catalog (`Tests/Support/Wire/pushes.json`). |
| Ukrainian and Vietnamese | **done (2026-12-07).** At Sawyer's word, the app speaks 26 languages besides English. Every string with a translation in the five catalogs (the app's, its `InfoPlist`, `HexChessKit/UI`'s, the iMessage app's and its `InfoPlist`; 293 strings) has a Ukrainian and a Vietnamese draft, marked Needs Review. The app's name is a local one, as in the other languages: «Гекс-шахи» and «Cờ lục giác», on the Home Screen, the main menu's title and the iMessage bubbles. `uk` and `vi` are in the project's known regions, and in `scripts/metadata.json` and `upload_metadata.py`. `LiveGameTests`, `ArtworkTests` and `WireTests` count 26 translations. Their store pages are written since (Store pages, below). **Sawyer:** have a Ukrainian or Vietnamese speaker read the drafts if you can, the achievement names first. |
| Thai and Czech | **done (2026-12-07).** At Sawyer's word, the app speaks 28 languages besides English. Every string with a translation in the five catalogs has a Thai and a Czech draft, marked Needs Review, and so have the 21 Online, Host, Join and Bluetooth strings that are English only in the other languages so far. The app's name: «หมากรุกเฮกซ์» (the literal «หมากรุกหกเหลี่ยม» was cut off under the icon) and «Hexašachy». Czech's CPU picker says «Obtížnost» alone, as the CPU-named form was half as wide again as the English; Czech sentences are in the present tense («vyhrává», «táhne»), so that none depends on the player's gender. `th` and `cs` are in the project's known regions; the three tests count 28. Checked in the simulator on an iPhone 17 in both languages: the Home Screen, every tab, Settings, a game against the CPU and its game-over card, with nothing clipped (Thai's marks above and below the line included). 226 unit tests and the package's pass; the Mac, iMessage and widget builds were not run, at Sawyer's word. **Not done:** Czech typesetting binds one-letter words («v», «s») to the next word, and the Learn tab's text does not; move notation stays English («Qc3», where Czech writes «Dc3»). **Sawyer:** a Thai and a Czech speaker for the drafts, if you can. |
| Store pages | **uploaded but for What's New (2026-12-07).** `scripts/upload_metadata.py` now sends the app's Portuguese to Brazil's page (pt-BR, the page the store has and the Portuguese the app speaks), where it sent it to a Portugal page that does not exist, so 2.0's What's New would never have reached Brazil. It makes a page for every language new to the store, with what `metadata.json` holds for it: the name and subtitle (a new `app_info` section, sent as the app info's localizations), the description, the keywords and What's New, and en-US's support, marketing and privacy links. A language already on the store keeps inheriting its description and keywords from the version before, as it did. Seven new pages are written: Portugal (pt-PT), Mexico and Latin America (es-MX), Quebec (fr-CA), Ukrainian, Vietnamese, Thai and Czech, each with its achievements' Game Center text too. A dry run (2026-12-07) would create those seven, version page and app info, and send What's New to the 22 existing pages, Brazil's included, changing no description or keywords. `--whats-new-only` now skips a language new to the store rather than make it a page with What's New alone, and an achievement's update sends only the fields that changed. At Sawyer's word, everything but What's New went up, since 2.0 is still gaining features: `--skip-whats-new` leaves that field as it is. `scripts/run.sh --skip-whats-new --version 2.0` created the seven pages on version 2.0 (description, keywords, support and marketing links) and their name and subtitle (App Store Connect makes an empty one, with en-US's privacy link, as a version page is created, so the script updates it), and updated the nine live achievements' text in 13 languages; a read afterwards found every field in place and What's New empty everywhere. The new pages show on the store once 2.0 is released. **Not done:** screenshots, which Sawyer does later. The achievements' text cannot reach a new language until `metadata.json` has an image for each achievement (`_default_image`, null for all of them), and 11 of the 20 achievements are not yet in App Store Connect. The English What's New still names McCooey's variant and Extra Hard. **Sawyer:** once 2.0's features are settled, correct the English What's New, have it translated, and send it with `scripts/run.sh --whats-new-only --version 2.0` (`--dry-run` first). |
| The iMessage app, rebuilt | **built; waiting on Sawyer's phones (2026-12-07).** At Sawyer's word the iMessage app, his first, is rebuilt for 2.0. **One scene** (`MessagesScene`, `MessagesSceneModel`) in place of a menu view and a game view: one live `BoardView`, which `MessagesLayout` places large and tilted in the corner of the keyboard's place with the menu beside it, running off the bottom at full height with no game, and in the middle with a `MessagesSeatBar` over and under it with one, so opening a game is the board gliding forward. The menu is one large button and a line (`MessagesMenuPanel`): Start Game! over Total Wins, or whose move it is over View Board, or the result over Rematch. Start Game puts an invitation in the message field and says to send it; sent, its game is on the table. **Settings:** a gear at the top right opens the theme and three switches, shared with the app through a new App Group, `group.SawyerChristensen.Chexx` (`SharedSetting`, `UserDefaults.appGroup`; 1.x's values are copied over once); the theme picker, the material count, the piece outline and the hexagon-edged button moved into `HexChessKit/UI` to be shared. **Bubbles** are live layouts (`MessagesBubbleView`): the board close up on the move just made (`BoardCloseUp`, `BoardFraming`), the piece sliding in as the bubble appears, over "Your turn · Bishop to a4" (`Game.lastMoveLine`, `MoveLine.swift`); the other layout, which a Mac and 1.x see, is the same close-up as a picture with the move as its caption. The link is unchanged, byte for byte. Checked by eye in the simulator on an iPhone 18 Pro, light and dark, in three themes: every menu, the table, a move, the game-over card, the settings, both ways of the shared theme, and every kind of bubble drawn in the window (`MessagesTrial`, a Debug hook: the simulator's Messages draws no bubble and sends no move by itself). **Not checked:** bubbles in a real conversation, a move sent without the fallback, 1.x on the other end. **Sawyer:** quit Xcode with ⌘Q and open it again (new files in the package), and look once at App Groups under Signing & Capabilities for both targets. **Later the same day, at Sawyer's word:** a game in Messages is laid out as the app's are, with the app's own views, moved to `HexChessKit/UI/Game` (`MoveHistoryStrip`, `MoveSteps`): the moves in a bar at the top beside the gear, and under the player's bar a flag and the step buttons (`MessagesControls`). Looking back only looks (`MessagesGameModel.show(ply:)`), as in the app, where `GameController.play` now refuses a move outright while an earlier one is shown and `OnlineEndingTests` plays it online. **Resigning:** the flag asks first; the bubble carries the moves of the one before and `resigned=white` or `black`, which 1.x passes over, so for a friend on 1.x the game goes on, as after a draw (`MessageGameTests`). In the menu, whose move it is is words beside a dot, not a filled shape over View Board, which read as a second button. **Then the bubble's caption, as Decked Out's and Pocket Poker's:** one line in the middle of the bar; to whoever receives a move, the move first ("Pawn to e5 · Your turn", "· Check!", "· Checkmate!"); to whoever sent it, "Waiting for opponent" with its dots typed one after another (`WaitingWords`), which the menu shows too; the bubble 190 points tall, from 216; Total Wins a size larger. **Then, the same day:** the bubble on white, or black in dark mode, as the conversation is; the gear the symbol alone, out of its glass circle, and the small name level with it, its king larger; "Waiting for opponent" in the middle of the window in the keyboard's place, not over the menu's button (`MessagesWaitingLine`, `MessagesLayout.waitingLine`), with the menu 12 points lower and the line as far over its button as it was; the button's words a little smaller (24 and 28 points, from 26 and 30) with New Game and Total Wins larger under them (`title3`), so the three are nearer one size; and over a game the king and "Hex Chess" stay at the top left, level with the gear, with the moves' bar under them, half way down to the opponent's bar, where it was beside the gear. |
| Game-over card: New Game and Share | **built; waiting on Sawyer's phone (2026-12-08).** The card (`GameOverCard`) has Rematch over New Game and View Board; online and nearby, which have no rematch, View Board over New Game, which replaces Main Menu there: it does what the corner's chevron does, back to the menu page the game was started from. **Share** is the arrow at the card's top corner, a `ShareLink` to the system's share sheet with the game written out (`GameTranscript`): the app's name and the variant's, a line for each seat with a name of its own ("White: Sam (1512)", "Black: CPU (Hard)"; none in Pass & Play, and none for a player with no name), how it ended, and the moves numbered in pairs with the score after them ("1. e5 Ng9 2. Nf4 1–0"). It is for people to read: 1.x's notation does not tell apart two pieces able to reach the same tile, so nothing reads it back. **After View Board**, a checkered flag stands in the row under the board where the flag and the arrow were (`GameControls`, `A11y.Game.showResult`) and brings the card back, so Rematch, New Game and Share are not lost to a look at the board. No new words: the arrow is the system's symbol, the checkered flag is read as "Game Over!". `GameTranscriptTests` covers the text; `GameUITests` the card's buttons, the checkered flag and New Game's way back. Checked by eye in the simulator on an iPhone 17, light and dark, in English and German: the card against the CPU and online, the share sheet, View Board and back. The simulator's share sheet lists Reminders alone, the only app there that takes text; a phone lists its own. **The kings' black blot in dark mode, fixed (2026-12-08):** the card's shadow falls from every layer on it, and a king with its white outline was nine layers (`PieceOutline`: the piece over eight silhouettes), so nine shadows; the outlined piece is now one picture (a compositing group in `PieceOutline`), which mends the iMessage app's card too. Seen in the simulator, dark and light; the iMessage card's not looked at. `GameUITests.testAGameIsStillThereAfterAnotherTab` now waits for the tab bar: after a first launch its buttons have their labels at once and their identifiers up to six seconds later, and the test failed whenever it ran first. **Not checked:** what a real app receives from the share sheet, and the Mac's share menu. **Since, the same day:** Share sends a picture of the finished board (`GamePicture`) and a short message, how the game ended over a link that opens the game in Hex Chess to step through (`GameTranscript.message`, `SharedGame`, `GameReplay`); the game written out is no longer sent. The sheet is `UIActivityViewController` (`GameShare`, `ShareAnchor`), not a `ShareLink`, and leaves out Reminders. **Later that day:** Sawyer asked for one link with a picture built in, as an invite has, so Share sends the link alone, the game is after the link's `?`, and a Worker of its own on the studio's site, `hexchess-share` (`Backend/cloudflare/src/share`), draws that game's board for the link's preview; the app's own picture (`GamePicture`) is gone. Sawyer deploys the Worker (`npm run deploy:share`). `CLAUDE.md`'s Games paragraph and `TO DO.md` have the rest. |
| Hungarian, Greek, Romanian, Slovak and Croatian | **done (2026-12-09).** At Sawyer's word, the app speaks 33 languages besides English: chess countries in Europe where Gliński's game was played, with phones in their own language. Every string with a translation in the five catalogs (351) has a draft in each, marked Needs Review, written by one agent per language from the English, the developer's comments and the Czech, German, French, Polish, Italian and Russian drafts. The game's name: Hexasakk, Εξαγωνικό σκάκι, Șah hexagonal, Hexašach, Heksašah. Register as Apple's own in each language (Hungarian informal, the others formal); Slovak and Croatian use the present tense where the past would give the player a gender, as Czech does; Greek and Romanian avoid gendered adjectives. Hungarian writes the rating "Élő-pont", as Hungarian chess does, and White and Black "Világos" and "Sötét". The themes are each language's own short words for the colour (Méz, Moha, Tenger; Μέλι, Ελιά, Θάλασσα; Miere, Salvie, Ocean; Med, Mach, More; Med, Maslina, More), and Greek keeps "Online". The five are known regions; `WireTests`, `ArtworkTests` and `LiveGameTests` count 34 languages. Checked in the simulator on an iPhone 17e: Hungarian's menu, single-player page, a game, Resign and the game-over card; Greek's menu, Online, Join and Profile; Romanian's Settings and Learn; Croatian's menu and Online; Slovak's menu. Nothing clipped; the Greek name, the longest, fits whole under the Home Screen icon (iPhone 17e, the simulator itself in Greek). Each language adds about 35 KB to the app. **Not done:** App Store pages for the five (all five are store languages). Apple's serif font draws Romanian's ș and ț with a mark like a cedilla at text sizes, though the text has the comma-below letters. 2.0's What's New still says four new languages. **Sawyer:** a speaker of any of the five for the drafts, the achievement names first. |

### The 2.0 device pass (Sawyer)

Everything left that only a person with phones can check, in one sitting of about an hour and a
half. It replaces the separate phase 7, 8 and 9 tests that were here; parts 1, 2 and 4 need no
upload.

**Since 2026-12-04, 2.0 plays online on its own Cloudflare server** (`docs/CLOUDFLARE_PLAN.md`),
and 1.x and 2.0 cannot play each other. Parts 1, 2 and 4 don't touch the server and can be done
on today's build, all but step 6. Step 6 and parts 3, 5 and 6 need the TestFlight build that plays
on the server (phase C5 of that plan). It plays on the staging server, not the real one.

**You need:** the Mac; the **new phone**, your iPhone, plugged into the Mac, which gets 2.0 from
Xcode; and the **old phone**, a second iPhone that keeps Hex Chess from the App Store (1.x), is
signed in to Hex Chess with a *different* account from the new phone, and can iMessage the new
phone. Both need the internet.

**Before you start, on the Mac**

1. Quit Xcode with ⌘Q and open it again, then Product ▸ Clean Build Folder (⇧⌘K) once.
2. If Xcode asks about a plugin called **VariantCatalog**, choose **Trust & Enable**: it is this
   project's own, and it lists the variants.

**Part 1: the Mac**

3. At the top of the Xcode window, pick the **HexChess** scheme and **My Mac**, and press Run (▶).
   The Mac app now runs in Apple's App Sandbox, as the Mac App Store requires. Two things may look
   new: games you played on the Mac from Xcode before are not there (the sandbox keeps its own
   folder), and macOS may ask whether Hex Chess may use data from other apps, because the iPad
   version from the App Store is installed on this Mac too. Choose Allow, and note that it asked.
4. **The new home screen fits.** Make the window as small as it will go. Play, Puzzles, Learn and
   Profile are in the window's toolbar, at the top; the gear for settings is at the top right.
   Single Player ▸ New Game: the tabs leave the toolbar while the game is up. Make one move, then
   go back with the back arrow: the tabs come back. Open Single Player again: it now shows Back
   and Resume side by side under New Game. Are both fully visible, without scrolling?
   Open Puzzles, Learn and Profile too: does anything look cut off or squashed?
5. **McCooey.** In Single Player the top row says Gliński and McCooey. Pick McCooey, then New Game.
   Each side has seven pawns in a V; the pawn in the middle of the V moves one step, the others can
   move two. Go back: is McCooey still picked? Pass & Play now opens a small menu with the same row.
6. **Signing in on the Mac.** Open the Profile tab (top of the window) and sign in with Google, then sign out
   and sign in with Apple. Quit with ⌘Q, open it again with Run: are you still signed in, with your
   name, flag and rating? This is the one thing the sandbox could break that no test here reaches.
   If a sign-in fails, write down the message it shows.
7. Quit the app with ⌘Q.

**Part 2: iMessage** (the simulator cannot show bubbles; only two phones can)

8. In Xcode pick the **HexChess** scheme and the new phone, and press Run. Wait until Hex Chess
   opens on the phone.
9. **New phone invites.** In Messages, open a conversation with the old phone, tap + ▸ Hex Chess ▸
   Start Game!. The invitation goes in the message field: send it. On the new phone the bubble is
   the board itself, close up on Black's pieces; on the old phone (1.x) it is a picture with
   "Let's Play Hex Chess!" under it. Does each show?
10. The old phone taps the bubble (it plays White, at the bottom) and moves. On the new phone the
   newest bubble shows that move close up, the piece sliding to where it went, over the move in
   words and "· Your turn". Tap it: the window opens at full height, the board glides to the middle
   (Black at the bottom) and the move slides in, with its sound; reply, and the reply is sent by
   itself. About five moves each. The pieces must stand the same on both phones.
11. **Old phone invites.** The same the other way round: now the new phone plays White.
12. If there is time, finish a game. Both phones agree on the winner, and the winner's Total Wins
    (in the Hex Chess menu inside Messages) goes up by one.
12a. **Invite from the app.** On the new phone, open Hex Chess itself: Online ▸ Host ▸ iMessage.
    Messages opens inside Hex Chess with a Hex Chess bubble ready: pick the old phone and send.
    Does the bubble show its picture on both phones? The old phone taps it: it plays White (at the
    bottom) and moves. The new phone taps the newest bubble and plays Black. A few moves each.

**Part 3: online.** After part 5, on the TestFlight build, when both phones have 2.0. It plays on
the staging server: real games, on a test leaderboard.

13. On each phone, open the Profile tab at the bottom and write down its Elo rating.
14. **New phone makes the game.** New phone: Online ▸ Host ▸ Game Code. A spinner shows on the
    button at once; then a six-letter code takes the place of the title under the king, and the
    button says Share Code. Tap Share Code and send it to the old phone in Messages: the code in
    words and a link. Tap Start. Old phone: tap the link in Messages. Hex Chess should open on
    Join with the code already in and join at once. (If Safari opens instead, the website change
    is not live yet: in the app press Online ▸ Join, type the code, Join.) The old phone plays White and
    moves first. The new phone should show the old phone's name and flag above the board, and its
    move a moment later. About five moves each; the pieces must stand the same on both phones.
15. **Old phone makes the game.** The same the other way round: the new phone joins with Online ▸
    Join ▸ Enter Code, types the code into the slots and presses Join, and plays White.
16. **Leave and come back.** In the middle of a game, leave it with the back arrow on the new phone,
    then Online ▸ Resume. The game comes back as it was and carries on.
17. **Finish a game** (a quick fool's-mate style game is fine). Both phones say the same winner, and
    each shows "Your ELO rating changed from … to …". On the profiles, the winner's rating went up
    and the loser's down, by about the same amount.

Random Match is checked in step 7 of *Before 2.0 ships*.

**Online play is on the staging server** (phase C5 of `docs/CLOUDFLARE_PLAN.md`, live since
2026-12-05 at `hexchess-staging.owlorchard.com`). Since phase C3 the app plays online and signs in
on the Hex Chess server, and a build run from Xcode or TestFlight talks to staging: real games, on a
test leaderboard that 1.x never sees.

**Part 3b: Bluetooth** (needs two phones with 2.0. If the old phone stays on 1.x, borrow a second
phone, or run the HexChess scheme on the old phone too, just for this part, and put 1.x back from
the App Store afterwards.)

17a. On both phones: Online ▸ Join ▸ Bluetooth. The first time, each asks to use Bluetooth: allow
    it. Within a few seconds both should open the board, each with the other's name above it if
    signed in, and a second or two later their Game Center photo beside it. (Each phone has to
    have opened this build once, online and signed in to Game Center, to have its photo kept.) One
    plays White, the other Black. Turn Wi-Fi and mobile data off on one phone first
    if you can: it needs no internet.
17b. A few moves each; the pieces must stand the same on both. Walk one phone out of the room
    and back mid-game: the moves made meanwhile catch up.
17c. Leave the board on one phone: the other says "Your opponent left".
17d. On one phone, Bluetooth with the other phone not looking: it says Searching Nearby. Press
    Back: it stops. With Bluetooth off in Control Center, it says Bluetooth Is Off.

**Part 3c: resigning, a draw, Undo** (two phones with this build, and staging deployed since:
`npm run deploy -- --env staging` in `Backend/cloudflare`).

17e. **Undo**, on one phone. Against the CPU: play a move, wait for its reply, press the arrow under
    the board, left of ‹ and ›. Both moves go back and it is your turn. Play a move and press the
    arrow at once, before the CPU answers: your move alone goes back and the CPU plays nothing. In
    Pass & Play it takes back one move, and the board turns back to whoever made it.
17e2. **Resigning to the CPU**, on one phone. Press the flag beside the arrow, then Cancel: nothing
    happens. Press the flag, then Resign: the card says the CPU won "by Resignation", with the
    losing sound, and "Resigned" is in your bar. Rematch starts a new game that is not over. Back
    at the menu after resigning, Single Player has no Resume.
17f. **Resign**, in an online game by code. Press the flag under the board, then Cancel: nothing
    happens. Press the flag, then Resign: both phones show the game-over card, won "by
    Resignation", with "Resigned" in the loser's bar, and both ratings change as for a win and a
    loss.
17g. **A draw declined.** In a new game, press ½, then Offer Draw. Your bar says "Draw offered";
    on the other phone the ½ lights up, with a tap. Press it there, then Decline. The offer is gone
    on both phones, and the first phone's ½ is dimmed until two more moves have been made.
17h. **A draw accepted.** After those two moves, offer again; on the other phone press the lit ½,
    then Accept Draw. Both phones show "Draw by Agreement!", "Draw agreed" in both bars, and the
    ratings change as for a draw.
17i. **An offer answered with a move.** Offer a draw, and on the other phone just make a move:
    the offer goes away on both.
17k. **Resigning on someone who is away.** Put one phone on its home screen and resign on the
    other. On the first phone open Hex Chess and go back to the game (Online ▸ Resume): the card,
    with its sound. Leave, and open the game again by typing its code under Join: the card is
    there, without its sound the second time. Lock a phone after any of these games:
    the Lock Screen's picture of it says who won, or that it was drawn, with "Resignation" or
    "Agreement" under it.
17l. **Bluetooth** (with part 3b): the flag is under the board and the ½ is not. Resign on one
    phone: both show the card.

**Part 4: things only a phone shows.** 2.0 is built with Swift 6, which closes the app at once if
Game Center, notifications, Firebase or Messages answer it in an unexpected way. No test on the
Mac can reach those, so:

18. On the new phone, signed in to Game Center: open the Profile tab. Does your photo show? Then
    look over the new home screen (Play, Learn, Profile and the Single Player, Pass & Play and
    Online pages) in light and in dark mode, and on an iPad if you have one: is anything cramped,
    cut off or hard to read?
19. Settings ▸ turn on Online Turn Notification, and allow notifications when asked.
20. Single Player on Extra Hard: while the computer thinks, can you still drag a piece around
    smoothly? When you give check, and when a game is won, do you feel a tap?
20a. **Your own music.** Ring/Silent switch on ring. Start a song in Spotify or Music, then open
    Hex Chess: the menu's music stays off and your song keeps playing. Pause your song (Control
    Center or headphones): within a few seconds the menu's music fades in. Play your song again:
    the menu's music fades out. Start a game with your song playing: the pieces' sounds are heard
    over it.
21. All through parts 2 to 4: if Hex Chess or the iMessage app ever closes by itself, write down
    what you had just done.

**Part 5: upgrading keeps your things.** This needs a TestFlight build, so it comes after step 7 of
*Before 2.0 ships*. Use the old phone, which still has 1.3.2. It also checks that a 1.x account
comes over to the new server: on first launch, 2.0 finds it through the Firebase sign-in the phone
still has.

22. Before upgrading: start a Single Player game, make three or four moves, and go back to the menu
    (Single Player now shows Resume). In Settings, turn Background Music and Show Legal Moves off.
    Check the Profile shows your name, flag and rating. Write all of this down.
23. In the TestFlight app, install Hex Chess 2.0. It installs over the App Store version, which is
    the point.
24. Open it. Single Player ▸ Resume brings back the same game, move for move. Settings still have
    music and legal moves off. The Profile shows the same name, flag, picture and rating, without
    signing in again.

**Part 6: Game Center accounts.** On the TestFlight build, against the staging server: these steps
check the server's Game Center accounts (`docs/CLOUDFLARE_PLAN.md` §3.4 and §3.6), which replace
the Firebase ones. The new phone needs to be signed in to Game Center (Settings ▸ Game Center).

25. On the new phone, open Hex Chess, wait ten seconds, and open the Profile tab. It says "Signed in
    with Game Center", with your Game Center photo, and the same name, flag, rating and
    achievements as before. There is no Sign Out button.
26. Tap Link Google Account and pick your Google account. The button becomes "Google Account
    Linked". (If that Google account already had a Hex Chess account of its own, from 1.x on some
    other device, the two become one and the older keeps its rating: write down the rating you see.)
27. Play tab ▸ the trophy: your row shows your Game Center photo in a hexagon, and your flag after
    your name. Players who have not updated show an empty hexagon.
28. On an iPad or another device signed in to the same Game Center: install 2.0 from Xcode, open
    it, and open the Profile tab. It is the same account, with the same rating.
29. Sign out of Game Center in Settings on that device and open Hex Chess again: the Profile tab
    says to sign in to Game Center, with Apple and Google underneath. Sign back in to Game Center
    afterwards.

**What to report.** Each step's number with yes or no; the two Elo ratings before and after step
17; whether bubbles showed their pictures and opened when tapped; anything that looked or sounded
different from the App Store version; and every time an app closed by itself, with what you had
just done. Tell any Claude session in this project: it passes the iMessage part to the phase 7
session and the online part to the phase 8 session, which built them.

### Before 2.0 ships (Sawyer)

In order. Claude never uploads, deploys, merges into `main`, tags or pushes; each of those waits
for your yes.

**The game screen ships in 2.0 too** (Sawyer, 2026-12-05): the player bars, captured pieces, the
last move tinted, stepping through the moves, coordinates, Resign and Offer Draw, Undo, and the new
game-over card (`TO DO.md`, *In 2.0: the game screen*). Steps 1 to 4 can go ahead meanwhile;
the screenshots in step 5, and steps 6 on, wait for it, and the What's New gains a line for it.

1. **The device pass,** parts 1, 2 and 4 above (all but step 6), and tell Claude the results.
   Anything that fails is fixed before going on. Step 6 and parts 3, 5 and 6 come with the
   TestFlight build, in step 7.
2. **The Mac App Sandbox** is on (you said yes on 2026-12-03); the Mac App Store refuses a Mac app
   without it. Step 6 of the device pass is the check only you can do: signing in on the Mac. If
   it fails and the Mac has to wait, ship the iPhone and iPad app alone and take the Mac line out
   of the What's New.
3. **Words.** Read the draft "What's New" (`scripts/metadata.json`, `whats_new`, English first; the
   other 21 languages follow it) and say yes or what to change. The 46 strings that showed in
   English in every other language (the new achievements, the draw messages, Random Match, Play
   as, the computer's levels, Leaderboard, How to Play, the Home Screen quick actions and a few
   more) now have translations Claude drafted on 2026-12-03, in all 24 languages. Each draft is
   marked **Needs Review**: it ships as it is, and Xcode can find it. To look at them, open
   `HexChess/Resources/Localizable.xcstrings` in Xcode, pick a language in the list on the left,
   and read the rows marked Needs Review (three more are in `HexChessMessages/Localizable.xcstrings`,
   one in `HexChess/Resources/InfoPlist.xcstrings`). The 11 achievement names are puns, so look
   hardest at those, in the languages you or a friend can read. Type over any you want to change;
   right-click one ▸ **Mark as Reviewed** when it is fine. Unreviewed drafts are not a blocker.
4. **The server.** 2.0 plays online on its own Cloudflare server, not on Firebase (your decision of
   2026-12-04; the plan is `docs/CLOUDFLARE_PLAN.md`). `firebase deploy --only functions` is no
   longer needed: nothing in 2.0 uses the functions. What was done in Firebase on 2026-12-04
   (Game Center sign-in turned on in the console, the rules deployed) stays as it is, and is
   harmless for 1.x. What shipping 2.0 needs now, in that plan's order:
   - Claude builds the server and moves the app onto it (its phases C1 to C4). Its section 12 is
     settled (2026-12-04): you took C5, C10 and C15, and the rest stand at their defaults.
   - For phase C4: the *Google Cloud* steps in its §9.4, and one Firebase export for the
     rehearsal.
   - Before the upload in step 6: set up the staging server (§9.4, *Cloudflare*, staging first).
     TestFlight builds and builds run from Xcode play on it.
   - Before step 9: set up production the same way (§9.4).
5. **App Store Connect:** create the 11 new Game Center achievements (the list is in `TO DO.md`,
   under *Implement remaining achievements*). Then give them their names and descriptions in all
   22 languages, in Terminal: `python3 scripts/upload_metadata.py --skip-version --dry-run`. If it
   lists all 11 and none with a ⚠ ("not found"), run it again without `--dry-run`. The words are in
   `scripts/metadata.json` under `achievements`: Claude's drafts of 2026-12-03, the same names as in
   the app. Then make a new version, 2.0, for iOS and one for macOS. The Mac version needs Mac
   screenshots (`TO DO.md`, *App Store screenshots*), and any iPhone or iPad screenshot that
   shows the old menu needs taking again: 2.0's home screen looks different.
6. **Upload.** In Xcode: pick **Any iOS Device**, Product ▸ Archive, then Distribute App ▸ App Store
   Connect. Do the same with **Any Mac** for the Mac version. The version is 2.0, build 3; if App Store Connect already has a build 3, let Xcode raise
   the number when it offers. Then, in Terminal: `python3 scripts/upload_metadata.py
   --whats-new-only --version 2.0` (try `--dry-run` first).
7. **TestFlight** (it plays on the staging server): add yourself as a tester and do part 5 of the
   device pass, then parts 3 and 6 and step 6. Then, with both phones on 2.0: tap Random Match on
   both at once (they should find each other), and during that game leave Hex Chess on one phone
   while the other moves (a "your move" notification should arrive; tapping it opens the game).
   `docs/CLOUDFLARE_PLAN.md` §9.3 lists the same checks in short.
8. **A longer TestFlight** (decision D1): a week or two with a few friends, on iPhone and iPad.
9. **Submit for review,** with **Manually release this version** chosen
   (`docs/CLOUDFLARE_PLAN.md` §9.4, *App Store Connect*); production must be set up first. When
   Apple approves, launch day (§9.4, *Launch day*): run the import that brings 1.x players over,
   check its counts, then release 2.0. When 2.0 is live, tell Claude to merge `app-rewrite` into
   `main` and tag it `v2.0`; it will ask before pushing.

Not blocking: D5 (the rules for Mathewson's and Christensen's variants) and D6 (how long 1.x keeps
playing online) in section 10.

### The phase 5 trial (Sawyer)

Over: the HexChess Board Trial scheme it used was removed on 11 December 2026, at Sawyer's word.
What follows is kept as it was run.

D4 hung on this: if the new board feels worse than the SpriteKit one, it is replaced by a thin
SpriteKit renderer behind the same `BoardView`. About 20 minutes, with the iPhone plugged in.

1. **Feel.** In Xcode pick the **HexChess Board Trial** scheme (the menu just right of the Run
   button) and the iPhone, and press Run. It is a Release build with no debugger, so it runs at App
   Store speed, and it opens straight onto the board, with no menu and three large numbers under it.
   If the main menu appears instead, the scheme did not take; say so. Drag pieces slowly, quickly, and in circles; play some moves by tapping; turn the board;
   push a pawn to the far edge and promote. Then play a few moves in the App Store version and
   compare. Does the piece stay under your finger? Does anything stutter?
2. **Numbers.** Under the board: updates a second while dragging (about 120 on a ProMotion iPhone
   is right; 60 means it is capped), the longest gap between two updates (under about 17 ms is
   smooth; a visible hitch is 30 or more), and the memory used. The old board shows SpriteKit's own
   counter in its bottom corner, frames a second and "nodes", in Debug builds only (the HexChess
   scheme, not the trial's). Sawyer read it on 2026-12-02 as 128 nodes, about 46 at rest and in
   the 70s while a piece moved, with the debugger attached; started again from the home screen,
   without it, 120 throughout. Compare boards only without the debugger. The new board's own figure
   is its updates a second while dragging: SwiftUI draws nothing while the board is still, so there
   is no resting rate to show.
3. **iMessage memory.** Pick the **HexChessMessages** scheme and run it on the iPhone, choosing
   Messages when asked. Open Hex Chess in a conversation and tap **Board trial** at the top right
   (debug builds only). Switch between the small and full-height window ten times and watch the
   MB figure. Then do the same with a 1.x game, reading memory in Xcode's Debug navigator (⌘7).
4. Tell the agent what you found: feels the same, better or worse, and the numbers.

**Results so far.** First run, 2026-12-02, iPhone 17: the new board used 28 MB, and its updates a
second switched between 60 and 120 mid-drag. Nothing was asking the ProMotion screen for 120 while
a piece moved, so `FrameRateRequest` now does, only while a finger is on the board. Second run, the
same day: 100 to 120. That is the screen held at 120. The figure counts the drag's updates, and a
finger moving slowly skips a frame now and then because it has not moved. The longest gap read 8 to
17 ms: one frame at 120 Hz is 8.3 ms, so at worst a single frame went by without an update, and
nothing near a visible hitch (30). Still to hear: how it feels next to the App Store version.

Step 3 first found that the iPhone build had no iMessage app at all, and no Live Activity either.
Since 17 September (`a1b01fb`) the platform filter that keeps both out of the Mac build had read
`ipados` alone, which leaves them out of iPhone builds too. `v1-final` has it, so a 1.5 built from
1.x would have shipped without both. The filter reads `(ios, ipados)` again, and
`AppBundleTests` checks that the app carries both.

Then, in Messages on the same iPhone: the board trial settled at about 40 MB in both the compact
and the expanded window, and rose to about 70 MB while switching between them. Dragging gave 95 to
105 updates a second. Sawyer chose not to measure a 1.x game for comparison: the new board's figures
are low enough, and memory is better tuned once 2.0's structure is in place.

**For phase 6.** Opening the old game screen logs SwiftUI's *"Modifying state during view update"*:
`GameScene.didMove(to:)` reports its status text to `GameView`'s state while `AdaptiveSpriteView`
is still inside `makeUIView`. `MGameView` has the same shape. Shipped 1.x does the same, so it is
left alone in code that phase 7 deletes. The new board does not do this
(checked on the simulator: tap, drag and turn log nothing). The new game screen must not feed state
back from inside a view update either.
