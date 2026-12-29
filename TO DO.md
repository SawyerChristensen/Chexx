# Hex Chess — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete it once nobody needs to see it)
🤖 agent: Claude does it · 👤 human: Sawyer does it (on a phone, in Xcode, in App Store Connect, a deploy, a decision)
This is the only list. An item's steps and notes sit under it; where an item has both kinds, each step is tagged.
Auto-dev works top to bottom. It never starts anything in 💡 Ideas; move an item into a section above to queue it.

2.0 is the next release. Updates 1.5 to 1.8 were folded into it (decision D1), and everything they
planned is built. How 2.0 was built and what is left: `docs/HEXCHESS_2.0_PLAN.md` §11 (the progress
log, the device pass, *Before 2.0 ships*). The server: `docs/CLOUDFLARE_PLAN.md`.

---

## 🎮 In 2.0
- [~] SharePlay: play a friend over FaceTime — 👤 human
  - [ ] the checks on two devices — 👤 human. The simulator has no FaceTime, so only two devices on two Apple Accounts can try it.
    - [ ] Run the app from Xcode on your iPhone. It has a capability, Group Activities, which Xcode should add to your developer account by itself. If it says the provisioning profile doesn't include it: click the project, then the HexChess target, then **Signing & Capabilities**, and press **Try Again**. Run once on **My Mac** too, so the Mac gets it.
    - [ ] Put the same build on a second device signed in to another Apple Account, and FaceTime it from the first.
    - [ ] On the first, press **SharePlay** on the main menu. It should say "Waiting for opponent".
    - [ ] On the second, press **Join** in FaceTime's banner. Hex Chess should open, and both should be at the board, each from their own side, with the other's name.
    - [ ] Play a few moves. Put one phone on its home screen, move on the other, and come back: the move is there.
    - [ ] Resign on one: both show the card with **Rematch**. Press it on one: a new game opens on both, sides swapped.
    - [ ] Leave the call on one phone: the other's bar says "Your opponent left".

## 🚀 Ship 2.0
Launch is **1 January 2027** (Sawyer, 2026-12-11). iOS 2.0 and Mac 2.0 are both set to release by
themselves after App Review, no earlier than **31 December at 3 p.m. Pacific** (midnight on
1 January in Central Europe), in place of a manual release; if Apple approves later, each goes live
the moment it is approved. Claude never uploads, deploys, merges into `main`, tags or pushes.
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
  - [ ] 👤 **Now:** production's three secret keys, which only you put in. Until they are in, signing in to production fails. In Terminal, in `~/Documents/Chexx/Backend/cloudflare`:
    1. In Finder, open the Bin, and drag `hexchess-2ca93-6b8b2a5a315e.json` (the Google key you kept) to Downloads. In Google Cloud ▸ IAM & Admin ▸ Service Accounts ▸ `hexchess-worker` ▸ **Keys**, check that a key whose ID starts `6b8b2a5a315e` is listed; if not, that key was deleted, and you make a new one there (Add key ▸ Create new key ▸ JSON) and use it instead.
    2. `openssl rand -base64 48 | npx wrangler secret put SESSION_SECRET`
    3. `npx wrangler secret put APNS_KEY < ~/HexChessCollection/AuthKey_527UTVYU3Z.p8`
    4. `npx wrangler secret put GOOGLE_SERVICE_KEY < ~/Downloads/hexchess-2ca93-6b8b2a5a315e.json`
    5. Keep the key file in Downloads if you run the import now, and delete it from Downloads and the Bin after.
    Then tell Claude.
  - [ ] 🤖 Check the three secrets are there (by name; nobody can read a secret back). Once the TestFlight checks on staging are done, switch the Release build's server address to production (`HEXCHESS_SERVER_URL`, `https://hexchess.owlorchard.com/v1`). Not before: a TestFlight build made after that plays on production.
  - [ ] 👤 **By about 17 December:** archive and upload the review build (iOS and Mac) from that change and attach each to its 2.0 version. Write a line of your own in the Mac version's review notes, which still say 1.x's "Added some localizations and fixed some bugs". **Add for Review** on each (iOS joins the draft that holds the 25 achievements), then **Submit for Review**. Not sooner: submitted without 2.0, the 16 new achievements would be reviewed against 1.4, which can't earn them.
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

## 🔜 2.1
- [ ] Random Match's sheet says what to expect: the players today and the usual wait — 👤 human. Built 29 December 2026. Until the server has it, the sheet says only that finding someone may take a while.
  - [ ] Put the server up, in Terminal, in `~/Documents/Chexx/Backend/cloudflare`: staging with `npx wrangler deploy --env staging`, look at Random Match in a build from Xcode, then production with `npx wrangler deploy`. The 2.0 already on people's phones plays on as before.
- [ ] Games in the iMessage app earn achievements — 🤖 agent · 👤 human (Sawyer, 11 December 2026). Today the iMessage app (`HexChessMessages/`) earns nothing, as 1.x's never did: its wins don't count toward Hexathon or Hextraordinary, and nothing played there earns anything else.
  - [ ] 🤖 A game won in the iMessage app counts toward Hexathon (26 wins) and Hextraordinary (100 wins), as a game won in the app does (Sawyer, 11 December 2026). Once per game, however many times its bubbles are opened: the iMessage app already counts its wins so, for its menu's Total Wins (`WinCount`, in its own defaults on this device), and those are the wins to hand over.
  - [ ] 👤 Decide which of the board's achievements count there too (a promotion, en passant, a mate…).
  - [ ] 🤖 Find out whether the extension may report to Game Center itself. If not, it hands what it earned to the app through the App Group, as the five shared settings go, and the app unlocks and reports it the next time it opens. "Hexpress Delivery" (Ideas) could come with it.
- [ ] Better brackets of five places in the leaderboard — 🤖 agent · 👤 human (Sawyer, 12 December 2026). The list under the podium should make places easy to count in fives. The first try, a line three hairlines thick after every fifth place (twice as thick was barely seen), is commented out in `LeaderboardList` (`HexChess/Features/Online/LeaderboardRow.swift`), on every platform: today every row has the same single hairline.
  - [ ] 🤖 Try a better way on iPhone, iPad and the Mac, and show Sawyer screenshots of each.
  - [ ] 👤 Pick one, or none.

## 🤖 Android
- [~] The Android app (`android/`, begun 11 December 2026: a native port of 2.0, which plays the iPhone online). It has a list of its own, `android/TO DO.md` — 🤖 agent · 👤 human
  - [ ] 👤 Say whether the package name `com.owlorchard.hexchess` is right, and try the app in Android Studio. None of it holds 2.0 up.

## ❓ Open questions (not blocking)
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
25 in the app. Game Center allows 1,000 points in all: these come to 930. Hexplorer (50) is in
App Store Connect too, but out of 2.0 (Ideas, below). *Secret* ones stay hidden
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
| Hexathon | Win 26 games | 50 |
| Hexperimenter | Win with 10 different openings | 50 |
| Seasoned Hexpert · *secret* | Complete all other achievements | 100 |
| Hexcuse Me | Capture a pawn en passant | 10 |
| Hexcommunicated | Capture all three of your opponent's bishops | 25 |
| Hexodus | Move every one of your pieces off its starting tile in a single game | 30 |
| Hexistential Crisis · *secret* | Play a game down to the two kings alone | 10 |
| Close Hexcounters | Win a game over Bluetooth | 15 |
| Sixth Sense | Solve the daily puzzle six days in a row | 25 |
| Hextraordinary | Win 100 games | 80 |

The Great Hexcape's Game Center text said "Win a game after being put in check three times" until
11 December 2026, when it became "Checkmate after being put in check three times", which is what
the app has always counted (Sawyer).

#### Ideas
Not built. 20 points are left of Game Center's 1,000 while Hexplorer stays in App Store Connect
(70 without it), so adding one means lowering others' proposals.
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
| Hexplorer | Your own pieces landing on all 91 tiles in one game (50 points). In 2.0 until 11 December 2026, then taken out before review (Sawyer): only Pass & Play could realistically earn it. Still in App Store Connect with its 29 languages and badge, out of 2.0's review draft; its code and texts are in git before that day's commit. 1.x counted either side's pieces; 2.0 counted only the player's own, a tile a piece began on once one of theirs landed there |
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
