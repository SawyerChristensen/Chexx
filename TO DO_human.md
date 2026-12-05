# Hex Chess — Human To Do

Things only a person can do: artwork, App Store Connect, credentials and deploys, real-device checks, product decisions.
Each `##` heading matches a feature in `TO DO.md`. Check a box when it's done and auto-dev takes it from there.

---

## Game Center accounts
- [x] **Turn on Game Center sign-in in Firebase** (done 2026-12-04): console ▸ the Hex Chess project ▸ Authentication ▸ Sign-in method ▸ Add new provider ▸ Game Center ▸ Enable ▸ Save. Until then nobody's account moves to Game Center, and players without one stay guests.
- [x] **Deploy `firestore.rules`** (deployed 2026-12-04; `firebase deploy --only firestore:rules`): they now let a player put their Game Center photo (`avatar`) on the leaderboard. **Fails quietly if skipped:** every row shows the empty hexagon.
- [ ] Do part 6 of the 2.0 device pass (`docs/HEXCHESS_2.0_PLAN.md`) on the 2.0 TestFlight build, which plays on the Cloudflare staging server. Today's build still has the Firebase account code, which does not ship (see *Online on Cloudflare (2.0)*); the two Firebase steps above are done and harmless for 1.x.
- [ ] Review the five new profile strings' drafted translations (`Signed in with Game Center`, `Link Google Account`, …), marked *Needs Review*.

## Native Mac port
- [ ] Unlock the Mac and run the native macOS build. Check that the main menu and board render, the 550×550 window looks right, hover feedback feels right, and a local game is playable with the mouse.

## "Now supports macOS" App Store update notice
- [ ] Run `scripts/upload_metadata.py --whats-new-only` to push the translated update notice to App Store Connect.

## Remove "Designed for iPad" badge on Mac App Store
- [ ] After the next Mac submission, confirm the "Designed for iPad. Not verified for macOS" badge is gone from the live listing.

## App Store screenshots (iPad, Mac, localized)
- [ ] Better iPad screenshots (about 1/3 of users)
- [ ] Mac screenshots
- [ ] Decide whether the gaps in the listing canvas should be shorter
- [ ] Revise the Russian screenshot text
- [ ] Revise the Chinese screenshot text and add Traditional Chinese
- [ ] Dutch screenshots

## Book icon aspect ratio fix
- [ ] Decide whether to keep the book icon change or undo it.

## Push notifications & Live Activities for online moves
- [ ] On the 2.0 TestFlight build, confirm a move notification arrives on a real device, and that tapping it opens the game. The Cloud Functions are no longer to be deployed: 2.0 sends notifications from its Cloudflare server (see *Online on Cloudflare (2.0)*).

## Haptics on check and game win
- [ ] Verify on a physical iPhone that check and game-win haptics fire and feel right.

## CPU learned evaluation
- [x] ~~Decide whether to turn on `GameCPU.useLearnedEvaluation` by default.~~ No longer needed: 2.0's phase 6 deleted the 1.x CPU (`GameCPU`) and its learned evaluation. The game now plays `HexChessEngine`'s CPU.

## Implement remaining achievements
- [x] **Deploy `firestore.rules` (`firebase deploy --only firestore:rules`; deployed 2026-12-04).** The new cross-game progress (Hexathon's win count, Hexperimenter's openings) writes an `achievementProgress` field that the rules must whitelist. **Fails quietly if skipped:** achievements still unlock locally, so testing looks fine — only surviving a reinstall breaks.
- [ ] Create App Store Connect achievement entries for all 11 new IDs: `TacticalHexcellence`, `HexclusionZone`, `UnHexcitingFinish`, `HexceptionalMorale`, `TheGreatHexcape`, `Hexplorer`, `HexpectTheUnexpected`, `Hexhausted`, `Hexathon`, `Hexperimenter`, `SeasonedHexpert`. Mark the last four in that list plus `UnHexcitingFinish` as **secret**. Until these exist, the code reports them and Game Center silently ignores it — nothing breaks, they just don't show up.
- [ ] Once the 11 achievements exist in App Store Connect, run `python3 scripts/upload_metadata.py --skip-version` (try `--dry-run` first). Their names and descriptions are in `metadata.json` now, in all 22 Game Center languages (Claude's drafts, 2026-12-03).
- [ ] **Review the drafted translations of the 22 new achievement strings.** Claude drafted all 24 languages on 2026-12-03. They are in `HexChess/Resources/Localizable.xcstrings`, marked *Needs Review*, and ship as they are. The titles are puns on "hex", so check those most, in the languages you or a friend can read; right-click one ▸ Mark as Reviewed when it is fine.
- [ ] **Decide: does Hexplorer count a tile as visited when *either* player moves onto it, or only you?** Implemented as either-player, with starting squares not counting until something moves onto them. Say if you want it stricter — it's a one-line change.
- [ ] **Decide: should the older achievements be fixed to match?** Hexecutioner and Hextreme Measures currently unlock when *either* side wins by that method — so the CPU delivering a smothered-king mate can award you the achievement. Every new achievement is gated on you being the winner. Left alone rather than silently changing long-standing behaviour.

## 50-move no-capture draw rule
- [ ] Review the drafted translations of `Draw by %@!`, `Fifty-Move Rule` and `Threefold Repetition` (in `HexChess/Resources/Localizable.xcstrings` and `HexChessMessages/Localizable.xcstrings`, marked *Needs Review*). The two methods are written to fit inside "Draw by %@!", their only use.
- [ ] Decide whether a draw should have its own sound. It currently plays the loss stinger, because there is no neutral one — which may read as "you lost" for what is actually a draw.

## Threefold repetition draw rule
- [ ] Review the drafted draw strings (shared with the 50-move rule; see that section).
- [ ] Decide whether a draw should have its own sound (shared with the 50-move rule; see that section).

## Check for newly added Unicode flags
- [ ] **Decide how broad the country list should be.** Three sovereign states were genuinely missing and have been added (Côte d'Ivoire, Saint Kitts & Nevis, Saint Lucia). Another 36 codes the OS recognises are still absent — mostly territories like Gibraltar, Greenland, Faroe Islands, Falklands, French Polynesia, US Virgin Islands. The list already includes territories selectively (Puerto Rico, Hong Kong, Taiwan, Cayman Islands), so this is a scope call, not a bug. Some of the 36 aren't countries at all (EU, UN, Antarctica) and a couple have no flag emoji (Bouvet, Heard & McDonald).
- [ ] Optional: `VC` (Saint Vincent & Grenadines) is listed among the B's, between British Virgin Islands and Brunei — looks like a VG/VC slip, so it appears in the wrong place in the picker. Left as-is since reordering the picker is a visible change.

## Review StockFish and techniques it uses to run a normal chess engine. See if we can use them or if it makes sense to use them in Hexagonal Chess.
- [ ] **Read `docs/CPU_ENGINE_TECHNIQUES.md`** and pick what's worth building. Nothing from it has been implemented — it's a review-first deliverable.
  - Headline finding: **there is no quiescence search**, so the search can stop in the middle of a capture sequence and score the position on material alone. That's the classic horizon effect, and it's the cheapest large strength gain available. It's also a prerequisite for trusting any evaluation work — which may explain why the learned-evaluation experiment cost 6–12× per node for a modest gain.
  - Ordering is currently capture-only (every quiet move scores 0), so killer moves + history heuristic are cheap follow-ups.
  - Things the doc recommends **against** for a hex board: magic bitboards, endgame tablebases, and (for now) bitboards generally.
  - Also decide whether the transposition table needs a size cap — it's never cleared between moves, so it grows unbounded over a long game.

## iMessage: per-player animated captions live transcript layouts like in deckedout/pocketpoker
- [ ] On two real devices (or two Simulators), send an invite and a few moves in Messages. Check each bubble reads correctly for **both** players (sender sees "Waiting for opponent", receiver sees "Your turn in Hex Chess!"), that the bubble height fits, and that tapping it opens the game. Also finish a game and check the "I won" / "You won" wording, that the "Waiting for opponent" dots animate without the text shifting sideways, and that the game-over bubble's gold spring-in plays. Note anything wrong here.
- [ ] Have a native speaker skim the machine-drafted translations of `Your turn in Hex Chess!` and `You won in Hex Chess!` in `Shared/Localizable.xcstrings` (all 24 locales; each reuses that locale's existing game name).

## Update the project to the most recent frameworks
- [ ] Decide whether to raise the iOS/macOS deployment targets. That drops older devices, so it's a product call, not a cleanup.
- [ ] **Smoke-test sign-in and an online game.** (Since 2026-12-04 this is the 2.0 TestFlight checks: 2.0 plays online on Cloudflare and keeps only FirebaseAuth, to bring 1.x accounts over.) Firebase moved 11.3.0 → 11.15.0. Both platforms build and all 55 tests pass, but the suite barely touches Firestore/Auth, so those paths are unverified.
- [ ] Decide on **Firebase 12.x** (latest is 12.19.2). (Matters less since 2026-12-04: 2.0 links only FirebaseCore and FirebaseAuth, and drops them 12 months after launch.) The project's rule allows only 11.x, so this needs the version requirement changed and is a major bump — historically the one that needs code changes.
- [ ] Decide on **GoogleSignIn 10.x** (currently 8.0.0, two majors behind).
- [ ] Decide on the **Swift 6 language mode**. `SWIFT_VERSION` is still 5.0. This is a real migration, not a framework bump — strict concurrency will surface errors (one was already hit: `NSLock` in an async context is an error under Swift 6).

## Move history above the board in chess.com-style notation
- [ ] **Decide the notation.** chess.com shows SAN (`Nf3`, `Qxd5+`, `O-O`), which assumes an 8×8 board and castling — neither is true here, so it has to be a hex analogue. Pick the coordinate scheme. Note this is the same decision as "Optional row/column labels (A–L, 1–11)" in Ideas; settling it once covers both.
- [ ] Decide whether the move history appears in the iMessage extension too, or main app only (the extension has much less vertical room).
- [ ] Check the moves on iPhone, iPad and the Mac (2.0 game screen, 2026-12-05): a strip under the back arrow and the gear, over "White to move". The moves start at the left; once they reach the right edge, the oldest slide off the left and fade there, and swiping right brings them back. Resume a long game: it should open on the newest move. Online games have the opponent over the heading, so check one of those too.

## Game screen: a player bar over and under the board, as chess.com has
- [ ] Say yes or no to the plan before an agent builds it: the opponent's bar (photo, name, rating, flag) right over the board, yours right under it, the moves as a strip across the top, and whose turn it is shown by lighting a bar instead of the "White to move" heading. chess.com's phone screen is the model.

## Game screen: coordinates on the board's edge tiles
- [ ] Decide: coordinates on by default, or a setting you turn on?

## Game screen: Resign and Offer Draw online, Undo against the CPU and in Pass & Play
- [ ] Decide: may a player undo a move against the CPU? (chess.com allows it against its bots.)
- [ ] Decide: does a game with an undo still earn achievements?

## Game screen: game-over card with player names, Rematch, New Game, Review and Share
- [ ] Look at the new card on a phone once it is built, and say if it reads well.

## Whole-project folder reorganization (after both folders are blue)
- [x] **Decide: shared folder, or a local Swift package?** Done in HexChess 2.0: a package. The rules, CPU, formats and board are `HexChessKit/`, built by the `Package.swift` at the top of the repository. Original note: You picked a folder, which is fine. Worth revisiting only because of the tvOS/visionOS idea: a folder can't stop someone adding `import UIKit` to shared code, and you'd find out when the new target fails to build. A package makes that a compile error. The folder converts to a package later without moving files twice, so there's no cost to starting with it.
- [x] Confirm the proposed layout. Done (2026-12-02): the layout you approved is in `docs/HEXCHESS_2.0_PLAN.md` section 6 and in `CLAUDE.md`.

## Main app target folder is grey in Xcode while the iMessage extension is blue
- [x] **Done: every folder is now synchronized (blue).** Original note: **Do the grey→blue conversion in Xcode yourself** (right-click `HexChess` and `HexChessTests` → convert to a synchronized folder). It is a one-click action there, and Xcode writes the cross-target exception sets correctly. Doing it by hand in `project.pbxproj` means guessing undocumented semantics, and a wrong guess drops the iMessage extension's resources — which fails at runtime, not at build time.
- [x] Done: the shared files now live in `Shared/` and `HexChessKit/UI/`, and the extension and widget build. After converting, confirm these still belong to the extension targets. `Apps/HexChess/` is shared, so the conversion has to carry them across:
  - HexChessMessages: `AudioManager.swift`, `GameState.swift`, `HapticManager.swift`, `PieceNames.swift`, `PieceRules.swift`, `PlatformColor.swift`, `PromotionWindow.swift`, plus `Localizable.xcstrings` and the sound files.
  - HexChessWidgets: `GameLiveActivityAttributes.swift`.
- Good news: nothing new gets pulled into the build — all 40 compilable files under those folders are already members, so synchronizing adds no sources.
- [ ] **Check an uncommitted change that was already in your working tree.** `project.pbxproj` had `platformFilters` on the "Embed Foundation Extensions" entries for both `HexChessMessages.appex` and `HexChessWidgets.appex` changed from `(ios, ipados)` to `(ipados)`. Read literally that stops embedding the iMessage extension and widgets on iPhone while keeping them on iPad. It rode along in commit `a1b01fb` because it couldn't be separated from an unrelated edit to the same file. Confirm it was deliberate, or say the word and I'll revert just that hunk.

## Switch sound effects to PocketPoker's audio format
- [ ] Listen on a real device. The 2-voice round-robin pool for `piece_move`/`check` is a structural fix that couldn't be confirmed by ear in the run that made it — check that rapid moves and back-to-back checks don't clip each other.

## New achievement icons
- [ ] Design new icons for every achievement, including the unimplemented ones in the reference table.

## Secure online games
- [x] Deploy `firestore.rules` (`firebase deploy --only firestore:rules`; deployed 2026-12-04). The smoke test is no longer needed: 2.0 plays on its own Cloudflare server, which checks every move and works out ratings itself (see *Online on Cloudflare (2.0)*).

## Online on Cloudflare (2.0)
Decided 2026-12-04: 2.0 plays online on its own Cloudflare server, with a clean split from 1.x and no notice. The plan, with every step spelled out, is `docs/CLOUDFLARE_PLAN.md`.
- [x] Say yes, or what to change, to the open defaults in `docs/CLOUDFLARE_PLAN.md` section 12 (2026-12-04: yes to C5, C10 and C15; the rest stand at their defaults).
- [x] ~~Decide whether a Game Center account needs a Delete Account button.~~ Decided 2026-12-04: no. Pocket Poker has none, and Apple has not asked for one.
- [x] Make Hex Chess a push key of its own, limited to Hex Chess, and tell Claude its Key ID (`docs/CLOUDFLARE_PLAN.md` §9.4, *Apple Developer*). Done 2026-12-05: `527UTVYU3Z`, the `.p8` in `~/HexChessCollection`.
- [x] Phase C4: make the Google Cloud service account (`docs/CLOUDFLARE_PLAN.md` §9.4, *Google Cloud*) and run one Firebase export for the rehearsal. Done 2026-12-05: `hexchess-worker`, 61 players rehearsed into the Mac's database; the key file and the export were deleted afterwards. Staging gets a new key from the same account.
- [x] Phase C5: set up the staging server (`docs/CLOUDFLARE_PLAN.md` §9.4, *Cloudflare*, staging first) before the TestFlight upload. Done 2026-12-05: `https://hexchess-staging.owlorchard.com/v1/health` says ok; database `hexchess-staging` and bucket `hexchess-avatars-staging` in western North America; secrets SESSION_SECRET, APNS_KEY (key 527UTVYU3Z) and GOOGLE_SERVICE_KEY set. Next: the TestFlight upload and the device pass on it.
- [ ] Phase C6: set up production (§9.4) before submitting 2.0; submit with manual release; once approved, run the import and release (§9.4, *Launch day*).
- [ ] Update the App Privacy answers and the privacy policy (§9.4, *App Store Connect*).
- [ ] When D6 ends: deploy the closing Firestore rules Claude writes, and delete the functions. 12 months after 2.0: delete the Firebase sign-ins and `users` (`docs/CLOUDFLARE_PLAN.md` §6.6).

## Replace remaining width/height-scaled font sizes with standard text styles
- [ ] Look at the game-over card (main app and iMessage) once you next finish a game. Its `GeometryReader` was removed — it was only deriving font sizes — so the card's layout is worth one confirming glance. The two buttons are now the same width, where before they were 230 and 187 points.
- [ ] Check in-game text on **iPad or Mac**. Fonts no longer scale with screen size, so text is smaller there than before — intentional, but if it looks sparse the fix is a size-class bump, not a return to geometry scaling.

## iMessage: start game button sizing hardcoded per screen and language
- [ ] Check the "Start Game!" button in the iMessage extension, in **both compact and expanded** presentation, in Spanish (the longest translation at 1.64x English) and one of Indonesian/Polish/Italian. The Spanish-only duplicate button has been removed in favour of one that scales, so Spanish is now the real regression test.
- [ ] Also worth a look at a large accessibility text size — the button height is fixed, so growth is capped at `accessibility1`. Confirm the label isn't clipped at that cap.

## iMessage: "Waiting for opponent" wraps badly in Spanish
- [ ] Check the waiting badge on a device or simulator in a long locale — **French, Polish or Bengali**, not Spanish. Spanish turned out to be the mildest of the ten affected locales, so it's the weakest test. Confirm the pill stays inside the view and that the text size doesn't visibly jump as the animated dots cycle.

## iMessage: memory while resizing the window
- [ ] Profile memory in Instruments while repeatedly resizing the iMessage window in Messages.app. Note whether it really grows, and add what you saw here so the agent can fix it.

## Option to play as Black against the CPU
- [ ] Start a game as Black from the new "Play as" picker in the Single Player menu and check the CPU's opening move plays, the board is rotated with your side at the bottom, and the "Thinking…" text reads sensibly in the rotated layout.
- [ ] Translate the new English-only "Play as" string in Localizable.xcstrings (the "white"/"black" labels reuse existing translations), and check the picker looks right in the Single Player submenu on iPhone, iPad and Mac.

## iPad/macOS/iPhone Duo UI refinement (country picker, fonts, achievement stars)
- [ ] Tell the agent what "Duo" means here if it isn't the adaptive iPad/Mac vs. iPhone layout (the plan assumes that), and check the Profile and Leaderboard text sizes on iPhone, iPad and Mac (text is Dynamic Type-based and bumped one size up on iPad/Mac; say if it's still too small or now too big).
- [ ] Translate the new English-only VoiceOver labels "Unlocked" and "Locked" (achievement stars in the Profile screen) in `Shared/Localizable.xcstrings`, and check the star column lines up on iPhone, iPad and Mac.
- [ ] Check the country picker in the Profile screen on iPhone, iPad and Mac: the button should show the flag and country name ("Country" when none is chosen) and open a searchable list sheet (type to filter, tap a row to pick and close, Cancel to dismiss).
- [ ] Check the Profile achievements list on iPad and Mac: it should now show two columns when wide and stay one column on iPhone (the 320pt minimum column width is a guess).
