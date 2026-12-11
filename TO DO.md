# Hex Chess — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete it once nobody needs to see it)
🤖 agent: Claude does it · 👤 human: Sawyer does it (on a phone, in Xcode, in App Store Connect, a deploy, a decision)
This is the only list. An item's steps and notes sit under it; where an item has both kinds, each step is tagged.
Auto-dev works top to bottom. It never starts anything in 💡 Ideas; move an item into a section above to queue it.

2.0 is the next release. Updates 1.5 to 1.8 were folded into it (decision D1), and everything they
planned is built. How 2.0 was built and what is left: `docs/HEXCHESS_2.0_PLAN.md` §11 (the progress
log, the device pass, *Before 2.0 ships*). The server: `docs/CLOUDFLARE_PLAN.md`.

---

## 🎮 In 2.0: the game screen, as chess.com has it
Decided 2026-12-05: this ships in 2.0.
- [x] Game screen: the moves in a bar under the top bar, the move on the board marked — 👤 human
- [x] Game screen: a player bar over and under the board, as chess.com has — 🤖 agent · 👤 human
- [x] Game screen: captured pieces and material lead in the player bars — 🤖 agent
- [x] Game screen: last move's two tiles tinted  (tastefully, our board is beige)— 🤖 agent
- [x] Game screen: step back and forward through the moves — 🤖 agent
- [x] Game screen: coordinates round the board's edge, with a setting — 🤖 agent · 👤 human
- [x] Game screen: dots on the tiles a piece may move to, a star where a pawn is promoted, and a red glow round a piece it may take — 🤖 agent
- [x] Game screen: Resign and Offer Draw online, Undo against the CPU and in Pass & Play — 🤖 agent · 👤 human
  - [x] built: beside the step buttons under the board, a flag (Resign, online, nearby and against the CPU) and a ½ (Offer Draw, online), which ask first, and an arrow (Undo) against the CPU and in Pass & Play; the server takes a resignation and a draw offer
  - [x] the server deployed to staging (2026-12-06), with notifications of a resignation, a draw offered or accepted, and the last move
  - [x] the checks on two phones — 👤 human
- [x] Game screen: game-over card with player names, Rematch, New Game, Review and Share — 👤 human
  - [x] rebuilt: both players, the score, Rematch and View Board (which is the review: step back through the game)
  - [x] New Game, back to the menu page the game was started from: beside View Board under Rematch, and under View Board online and nearby, where it replaces Main Menu
  - [x] Share, the arrow at the card's top corner, to the system's share sheet: the game's link, alone, which a message shows as one bubble with a picture of the finished board (Sawyer, 2026-12-08: "why dont we just send a link that has a picture built in like the game invite?")
  - [x] after View Board, a checkered flag in the row under the board brings the card back
  - [x] the link opens the game in Hex Chess to step through: the whole game is in the link (nothing is kept on a server), with who played; opened, the players show by the names in the link, or by their name and picture as the server has them now
  - [x] the Worker that draws a shared game's board is live, and the studio's site names `/hexchess/game` in its association file, so a tap on a link opens the app (both 2026-12-10)
  - [x] the link's preview in a message is that game's board, with how it ended for its title: a small Worker of its own on the studio's site, `hexchess-share`, plays the link's moves again and draws it, and keeps nothing (`Backend/cloudflare/src/share`). The picture is beige and from White's side, the title in English. The share sheet leaves out Reminders
  - [x] a look on a phone — 👤 human
- [x] Add an option for app themes somewhere. default to beige, but allow a green color scheme thats like chess.com's. maybe a third color scheme as well. possibly but this in settings?
  - [x] Settings ▸ Theme: Honey (the beige of before, the default), Fern and Navy, as a row of swatches. The board, the menu's buttons and pickers, the top bar's icons, a game's bars and game-over card, the Puzzles tab, the Learn tab's boards and the Live Activity follow it
  - [x] The iMessage app follows it: the app and the iMessage app share the theme and four switches through an App Group (`group.SawyerChristensen.Chexx`), and a change in one is the other's
- [x] Puzzles tab: a year of checkmates in two and three moves, in place of "win material" — 🤖 agent
  - [x] every puzzle has one answer (proved by trying every move), the defender holds out as long as it can, and the side to move is never ahead in material; the heading says "Mate in 2"
  - [x] Show next move, in place of Show solution: each press makes one move of the solution, so a mate in three becomes a mate in two to find
  - [x] Hint, left of Show next move: the piece to move rises a little and rocks twice where it stands, untinted, and nothing moves
  - [x] Settings ▸ Show Coordinates puts the letters and numbers round the puzzle's board too
- [x] Checkmate: the mated king hops a little, turning a quarter of a circle in the air, lands on its side, and its tile fades to red, in games, puzzles and the iMessage app — 🤖 agent
  - [x] a look on a phone, in a game and in an iMessage bubble — 👤 human
- [x] The iMessage app, rebuilt for 2.0 — 🤖 agent · 👤 human
  - [x] built: one live board that glides from the menu to the game, a gear with the theme and the shared switches, bubbles drawn by the app close up on the move just made, and captions that say the move ("Bishop to a4 · Your turn" to whoever receives it, "Waiting for opponent…" to whoever sent it)
  - [x] in a game: the moves in a bar at the top, step buttons that only look back, and a flag that resigns (asks first; 1.x reads past it)
  - [x] the checks on two phones — 👤 human
- [x] New Game Center achievements
  - [x] built: Hexcuse Me, Hexcommunicated, Hexodus, Hexistential Crisis, Close Hexcounters, Sixth Sense and Hextraordinary, and Hexecutioner renamed Hexterminator in English (📎 Reference) — 🤖 agent
  - [x] in App Store Connect: the 18 that 2.0 adds, created 8 December 2026 by `scripts/create_achievements.py`, to go to review with 2.0, all in 29 languages with their badges since 9 December 2026 — 🤖 agent
  - [x] Hexclusion Zone (a smothered mate) taken out of the app, 8 December 2026: far too hard to earn on Gliński's board. Deleted from App Store Connect on 9 December 2026, never having been live: 930 points in all — 🤖 agent
- [x] Update the Game Center achievement icons: the nine live achievements have the new badges, all 29 languages and Hexterminator's English name in a version 3 of each, made 8 December 2026 by `scripts/create_achievements.py --new-versions`, which goes to review with 2.0. The seven newest were drawn the same day and have been in App Store Connect since 9 December 2026 — 🤖 agent
- [x] Ask for a rating after every win against the CPU or a person elsewhere (online, nearby), and when the puzzle streak reaches two days; the system shows it at most three times a year
- [x] SharePlay: play a friend over FaceTime — 👤 human
  - [x] built: on a FaceTime call the main menu has SharePlay; one press, the other takes FaceTime's Join, and both are at the board. Rematch swaps sides. Unrated, as over Bluetooth
  - [ ] the checks on two devices — 👤 human. The simulator has no FaceTime, so only two devices on two Apple Accounts can try it.
    - [ ] Run the app from Xcode on your iPhone. It has a capability, Group Activities, which Xcode should add to your developer account by itself. If it says the provisioning profile doesn't include it: click the project, then the HexChess target, then **Signing & Capabilities**, and press **Try Again**. Run once on **My Mac** too, so the Mac gets it.
    - [ ] Put the same build on a second device signed in to another Apple Account, and FaceTime it from the first.
    - [ ] On the first, press **SharePlay** on the main menu. It should say "Waiting for opponent".
    - [ ] On the second, press **Join** in FaceTime's banner. Hex Chess should open, and both should be at the board, each from their own side, with the other's name.
    - [ ] Play a few moves. Put one phone on its home screen, move on the other, and come back: the move is there.
    - [ ] Resign on one: both show the card with **Rematch**. Press it on one: a new game opens on both, sides swapped.
    - [ ] Leave the call on one phone: the other's bar says "Your opponent left".
- [x] Graphics for all listings
- [x] Updated "Whats New" text: rewritten for 2.0 as it is (2026-12-08), in English and the 28 other store languages, and uploaded to version 2.0 in App Store Connect — 🤖 agent

## 🚀 Ship 2.0
Launch is **1 January 2027** (Sawyer, 2026-12-11). iOS 2.0 and Mac 2.0 are both set to release by
themselves after App Review, no earlier than **31 December at 3 p.m. Pacific** (midnight on
1 January in Central Europe), in place of a manual release; if Apple approves later, each goes live
the moment it is approved. Claude never uploads, deploys, merges into `main`, tags or pushes.
- [x] The 2.0 device pass: the Mac, iMessage, and what only a phone shows — 👤 human
- [x] Words: What's New for 2.0, and the drafted translations — 👤 human
- [x] App Store Connect: the 2.0 versions, new screenshots — 👤 human. iOS 2.0 and Mac 2.0 made (the Mac's renumbered from 1.0, 2026-12-11), the 26 achievements in 2.0's draft submission (2026-12-09), and screenshots in every store language for iPhone, iPhone Duo, iPad, the Mac and the iMessage app (2026-12-10 and 11)
- [x] App Privacy answers and the privacy policy — 👤 human
- [ ] Upload 2.0, and the TestFlight checks on staging — 👤 human. By about 14 December. The parts are those of the device pass, `docs/HEXCHESS_2.0_PLAN.md` §11.
  - [ ] In Xcode: **Any iOS Device**, Product ▸ Archive, then Distribute App ▸ App Store Connect. The same with **Any Mac**.
  - [ ] TestFlight plays on the staging server. Add yourself as a tester, then:
    - [ ] Part 5 first, on the old phone: install 2.0 over 1.x. The saved game, the settings and your account come over.
    - [ ] Part 3, online between the two phones, and part 3b, Bluetooth. In a game by code, lock one phone and move on the other: within a few seconds its Lock Screen shows "Your turn!", the new board and the move, without opening the app, and how the game ended once it does.
    - [ ] Part 6, Game Center accounts.
    - [ ] Step 6, signing in on the Mac.
  - [ ] With both phones on 2.0: Random Match on both at once (they find each other). During that game, leave Hex Chess on one phone while the other moves: a "your move" notification arrives, and tapping it opens the game.
- [ ] A longer TestFlight with friends — 👤 human. A week or two, a few friends, on iPhone and iPad (decision D1). With launch on 1 January there is no room for it before review: either friends test the review build while it waits for review and for launch day, or this is skipped. A serious bug they find then means a new build and a new review, over Christmas. Your call.
- [ ] Launch day (C6): production, review, the import, the scheduled release — 👤 human · 🤖 agent. The dates work back from 1 January, leaving room for a rejection and a second try before Christmas slows App Review. The server's commands: `Backend/cloudflare/README.md`, *Launch day (phase C6)*.
  - [ ] 👤 **11 December:** submit the featuring nomination, saved as a draft on 2026-12-11 (publish date 1 January): App Store Connect ▸ Hex Chess ▸ **Featuring** ▸ **Nominations** ▸ "Hex Chess 2.0: Chess on Hexagons, Rebuilt for Every Device". Read it, change what you like, press **Submit**. Apple wants three weeks' notice. It is separate from App Review: the app need not be submitted or approved first.
  - [x] 🤖 Production is set up (2026-12-11, at Sawyer's word): its database and photo bucket in eastern North America (`enam`: most of 1.x's players who chose a flag are in the Americas), the tables made, the server deployed (version `c66f0e8b`), and `https://hexchess.owlorchard.com/v1/health` says `ok`.
  - [ ] 👤 **Now:** production's three secret keys, which only you put in. Until they are in, signing in to production fails. In Terminal, in `~/Documents/Chexx/Backend/cloudflare`:
    1. In Finder, open the Bin, and drag `hexchess-2ca93-6b8b2a5a315e.json` (the Google key you kept) to Downloads. In Google Cloud ▸ IAM & Admin ▸ Service Accounts ▸ `hexchess-worker` ▸ **Keys**, check that a key whose ID starts `6b8b2a5a315e` is listed; if not, that key was deleted, and you make a new one there (Add key ▸ Create new key ▸ JSON) and use it instead.
    2. `openssl rand -base64 48 | npx wrangler secret put SESSION_SECRET`
    3. `npx wrangler secret put APNS_KEY < ~/HexChessCollection/AuthKey_527UTVYU3Z.p8`
    4. `npx wrangler secret put GOOGLE_SERVICE_KEY < ~/Downloads/hexchess-2ca93-6b8b2a5a315e.json`
    5. Keep the key file in Downloads if you run the import now, and delete it from Downloads and the Bin after.
    Then tell Claude.
  - [ ] 🤖 Check the three secrets are there (by name; nobody can read a secret back). Once the TestFlight checks on staging are done, switch the Release build's server address to production (`HEXCHESS_SERVER_URL`, `https://hexchess.owlorchard.com/v1`). Not before: a TestFlight build made after that plays on production.
  - [ ] 👤 **By about 17 December:** archive and upload the review build (iOS and Mac) from that change and attach each to its 2.0 version. Write a line of your own in the Mac version's review notes, which still say 1.x's "Added some localizations and fixed some bugs". **Add for Review** on each (iOS joins the draft that holds the 26 achievements), then **Submit for Review**. Not sooner: submitted without 2.0, the 17 new achievements would be reviewed against 1.4, which can't earn them.
  - [ ] 👤 **Before 31 December at 3 p.m. Pacific:** run the import that brings 1.x players over and check its counts (README steps 1 to 4 and 6; skip step 5: Apple releases 2.0 by itself). It must come first: a 1.x player who opens 2.0 before the import has a rating over 1200 brought in at 1000 and held (`docs/CLOUDFLARE_PLAN.md` §6.2, step 3), and the leaderboard lacks 1.x players who haven't updated. A day or two earlier is safe too: the nightly sync, and each player's claim when they update, bring along whatever changes on 1.x after it.
  - [ ] 👤 **1 January:** check the first night's sync ran (README step 7).

## 🌙 After 2.0 is out
- [ ] Shadow mode off, two weeks after launch — 🤖 agent · 👤 human
  - [ ] 👤 Two weeks after 2.0 is released, tell Claude, with the first two weeks' logs.
  - [ ] 🤖 Read the logs first: any end report that disagreed with the server's referee is a bug in one of the two rules ports, to fix before shadow mode goes. Then set `SHADOW_MODE = "false"` for production in `Backend/cloudflare/wrangler.toml` (and staging with it), and say what changes: an app's end report no longer takes back a rating, and the server's own referee decides (`docs/CLOUDFLARE_PLAN.md` §5).
  - [ ] 👤 Deploy what it changes.
- [ ] 2.0 into `main`, tagged `v2.0` — 🤖 agent · 👤 human
  - [ ] 👤 When 2.0 is live on the App Store, tell Claude to merge it into `main` and tag it.
  - [ ] 🤖 Merge the branch 2.0 shipped from into `main` and tag it `v2.0`; ask before pushing. The plan says `app-rewrite`, but 2.0's work has gone on in `menu-polish` since (it holds `app-rewrite` and the Cloudflare branches): ask Sawyer which branch the App Store build came from.
- [ ] 1.x wind-down (C7) — 🤖 agent · 👤 human
  - [ ] 🤖 At D6's end (six months after 2.0 unless Sawyer says otherwise): the closing Firestore rules (`Backend/firestore.rules`), one last nightly sync, then the sync off (`docs/CLOUDFLARE_PLAN.md` §6.3, §6.6).
  - [ ] 👤 Then deploy the closing rules, and delete the functions.
  - [ ] 🤖 12 months after 2.0: remove FirebaseAuth, `FirebaseLegacySession`, GoogleSignIn and `GoogleService-Info.plist` from the app, with "Signed in before 2.0?" (`GuestProfile`), then update `CLAUDE.md`. Firebase 12 and GoogleSignIn 10 were never taken: both leave the app then, so a major bump in between is not worth it.
  - [ ] 👤 12 months after 2.0: delete the Firebase sign-ins and `users` (`docs/CLOUDFLARE_PLAN.md` §6.6).
- [ ] Mac App Store listing without the "Designed for iPad" badge — 👤 human. Once Mac 2.0 is live, check the listing no longer says "Designed for iPad. Not verified for macOS".

## 🤖 Android
- [~] The Android app (`android/`, begun 11 December 2026: a native port of 2.0, which plays the iPhone online). It has a list of its own, `android/TO DO.md` — 🤖 agent · 👤 human
  - [ ] 👤 Say whether the package name `com.owlorchard.hexchess` is right, and try the app in Android Studio. None of it holds 2.0 up.

## ❓ Open questions (not blocking)
- [x] Achievements: who earns Hexplorer — 👤 human. Only the tiles the player's own pieces land on count (Sawyer, 2026-12-11; 1.x counted either side's)
- [ ] A sound of its own for a draw — 👤 human. A draw plays the loss sound, as it always has, which may read as "you lost". A neutral one needs a sound file.
- [ ] Country list: territories too? — 👤 human. The list has every sovereign state and some territories (Puerto Rico, Hong Kong, Taiwan, the Cayman Islands). 36 more codes the system knows are left out, mostly territories such as Gibraltar, Greenland, the Faroe Islands, the Falklands, French Polynesia and the US Virgin Islands; a few aren't places at all (EU, UN), and two have no flag emoji (Bouvet, Heard & McDonald).
- [ ] The game written out as text: delete it, or give it a Copy Moves button? — 👤 human. `GameTranscript.text` writes a finished game with its moves numbered, and is tested, but nothing has sent it since Share sends the link alone.

## 💡 Ideas
- [ ] Apple Games app multiplayer invites
- [ ] Game history in profile
- [ ] Mirror-match option for local play (iPad)
- [ ] Favorite opening in profile
- [ ] Variants: the picker back on (McCooey's is built), then Mathewson's, McQuay's and Christensen's (decision D5: their rules)
- [ ] Timed games, with a clock in each player bar (online)
- [ ] Premoves in online games
- [ ] Quick chat or emotes in online games
- [ ] Game review with the CPU: best moves, mistakes, an accuracy score

---

## 📎 Reference

### Achievements
26 in the app. Game Center allows 1,000 points in all: these come to 930. *Secret* ones stay hidden
in Game Center until earned. Hexecutioner is called Hexterminator in English since December 2026;
its Game Center id is still `Hexecutioner`.

#### On Game Center (345 points)
Live in 13 languages with their first badges. Version 3 of each, made on 8 December 2026, has the
new badges, all 29 languages and Hexterminator's English name, and goes to review with 2.0.

| Achievement | Description | Points |
| --- | --- | --- |
| Hexceptional Win! | Win your first game | 10 |
| Hex Machina | Checkmate the CPU | 40 |
| Hexceeded Hexpectations | Win a joined game | 40 |
| Friendly Hexchange | Have a player join a game you created | 30 |
| Hexcalibur | Underpromote a pawn to a knight | 20 |
| Hexterminator (`Hexecutioner`) | Checkmate after capturing all enemy pieces | 80 |
| Hexpedition | Move your king to the opposing king's starting position | 40 |
| Hextra Power | Promote a pawn for the first time | 15 |
| Hextreme Measures | Checkmate using your own king | 70 |

#### In App Store Connect, going to review with 2.0 (585 points)
Created on 8 December 2026 by `scripts/create_achievements.py`, with these points; App Store
Connect holds them now. Hexplorer and Hexperimenter went from 60 to 50 and Seasoned Hexpert from
100 to 70 to make room for the last seven,
created in English only and with no badge and given all 29 languages and their badges on
9 December 2026. Hexclusion Zone (a smothered mate, 50) went
on 8 December 2026, far too hard to earn on Gliński's board, and out of App Store Connect the next
day: it is under Ideas now.

| Achievement | Description | Points |
| --- | --- | --- |
| Hexpect the Unexpected · *secret* | Open by moving your king | 10 |
| Tactical Hexcellence | Checkmate without losing any pieces | 40 |
| Un-Hexciting Finish · *secret* | Deliver a stalemate | 30 |
| Hexceptional Morale | Promote 3 pawns in a single game | 40 |
| The Great Hexcape | Checkmate after being put in check 3 times | 40 |
| Hexhausted · *secret* | Have a game last over 100 turns | 30 |
| Hexplorer | Visit every tile in a single game | 50 |
| Hexathon | Win 26 games | 50 |
| Hexperimenter | Win with 10 different openings | 50 |
| Seasoned Hexpert · *secret* | Complete all other achievements | 70 |
| Hexcuse Me | Capture a pawn en passant | 10 |
| Hexcommunicated | Capture all three of your opponent's bishops | 25 |
| Hexodus | Move every one of your pieces off its starting tile in a single game | 30 |
| Hexistential Crisis · *secret* | Play a game down to the two kings alone | 10 |
| Close Hexcounters | Win a game over Bluetooth | 15 |
| Sixth Sense | Solve the daily puzzle six days in a row | 25 |
| Hextraordinary | Win 100 games | 60 |

Hexplorer counts only the tiles the player's own pieces land on (Sawyer, 11 December 2026);
1.x counted either side's. A tile a piece began on counts once one of the player's pieces lands there.

#### Ideas
Not built. 70 points are left of Game Center's 1,000, so adding one means lowering others' proposals.
Seasoned Hexpert asks for every other achievement, so the list should be settled before 2.0 ships.

| Achievement | Earn it by |
| --- | --- |
| Double Hex | Giving double check (a hex is a curse) |
| Déjà Hex | A draw by threefold repetition |
| Rage Against the Hex Machine | Checkmating the CPU on Extra Hard (Hexterminator, its first name, went to Hexecutioner) |
| The Hexorcist | Winning after being a queen down in material |
| Hex Marks the Spot | Solving your first daily puzzle |
| Hexposed | Giving a discovered check |
| Hexcentric | Underpromoting to a rook or a bishop (Hexcalibur is the knight) |
| Hexsurrection | Promoting to a queen after losing yours |
| Hexclusion Zone | A smothered mate: a knight mates a king boxed in by its own pieces. In the app until 8 December 2026, taken out as far too hard to earn on Gliński's board, and deleted from App Store Connect on 9 December 2026; its badge is drawn |
| Queen of Hexes | Having two queens on the board at once |
| Hexplosive | Checkmating with a pawn |
| Hexpress Lane | Checkmating within 15 of your moves |
| Royal Hexemption | Winning without ever moving your king |
| Hexcelerate · *secret* | Pushing a pawn two tiles after it captured onto another pawn's starting tile, as only Gliński's rules allow |
| Six of One | Agreeing a draw ("…half a dozen of the other") |
| Hexit Stage Left | Your opponent resigning |
| Six Appeal | Winning six games in a row |
| Hexcelsior | Reaching a rating of 1800 |
| Six Degrees | Playing opponents from six countries (the flags in the player bars) |
| Hexes and Ohs | Playing 10 games with the same friend |
| Hexcore | Winning a rematch |
| Hexpress Delivery | Finishing a game in iMessage (the iMessage app would have to tell the app) |
| Hexactly | Solving a mate in three with no hint and no wrong move |
| Hive Mind | Solving 91 daily puzzles, one for each tile |
| Hex Ed | Reading every page of Learn |
| Hexed · *secret* | Losing three games in a row |

Spare puns: Holy Hex (en passant, after the meme), Hexquisite, Hexemplary, Hexhilarating,
Hexhibition, Hexalted, Hexponential, Hexile, Mass Hextinction, Hexa-gone, Hex Appeal, The Hex Files,
Generation Hex, Hexclamation Point, Hexpat.

### Online on Cloudflare (2.0)
- C1 to C5 are done and merged into `menu-polish`: the server (`Backend/cloudflare`), the rules port,
  the app on the Worker, the 1.x import and claim (rehearsed 2026-12-05 with Sawyer's real export: 61
  players), and staging (`https://hexchess-staging.owlorchard.com/v1`). Production is set up since
  2026-12-11 (`https://hexchess.owlorchard.com/v1`); what is left of C6 is under *Launch day*, above.
- Never run `wrangler deploy`, `wrangler secret`, `wrangler d1 … --remote` or any `firebase` command:
  Sawyer runs those. Never rename or remove a Durable Object class or a `[[migrations]]` tag: it
  deletes the storage.
- 1.x never signed in to Firebase with Game Center: a 1.x player is found by uid (the claim), Apple
  `sub` and Google `sub` only. Android's push (FCM) is still stubbed (`Backend/cloudflare/src/push/fcm.ts`).

### Tooling gotcha: an Xcode build can miss an edit
After editing a test file with a script, `xcodebuild build-for-testing` once reported success with the
new test method absent from the built bundle, and `-only-testing:` naming a method that isn't there
exits 0 having run nothing. Compare the executed test count against what you expect; `touch` edited
files before building if it is short.

### Resources
- [Ways to update chess AI / increase computational efficiency](https://web.archive.org/web/20071026090003/http://www.brucemo.com/compchess/programming/index.htm)
- [General Chess Programming Info](https://www.chessprogramming.org/Main_Page)
- [Glinski's Hexchess (Hexagonal chess)](https://en.wikipedia.org/wiki/Hexagonal_chess)
