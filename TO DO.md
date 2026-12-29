# Hex Chess — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete it once nobody needs to see it)
🤖 agent: Claude does it · 👤 human: Sawyer does it (on a phone, in Xcode, in App Store Connect, a deploy, a decision)
This is the only list. An item's steps and notes sit under it; where an item has both kinds, each step is tagged.
Auto-dev works top to bottom. It never starts anything in 💡 Ideas; move an item into a section above to queue it.

**2.0 went live on the App Store on Christmas Day, 25 December 2026**, on iPhone, iPad and Mac. Next is
2.1. How 2.0 was built: `docs/HEXCHESS_2.0_PLAN.md` §11. The server: `docs/CLOUDFLARE_PLAN.md`.
Claude never uploads, deploys, merges into `main`, tags or pushes: each of those waits for Sawyer's yes.

---
## 🔜 2.1
- [~] The iMessage app's games fill an iPhone Duo — 👤 human. Built 29 December 2026: a panel beside the board where the window is wide, a tighter layout where it is short, everything centred. Seen in the simulator, which cannot open a tapped bubble.
  - [ ] On a real Duo, with a build from Xcode: tap a game's bubble in Messages, closed and open, and turn and fold the phone while the game is up. The board should be there at once and never cut off.
- [~] Random Match's sheet says what to expect: the players today and the usual wait — 👤 human. Built 29 December 2026, and on production since. It gives a number only once there is one worth saying (ten players in a day, five matches in two weeks); until then it says that finding someone may take a while.
  - [ ] Look at Random Match in a build from Xcode.
- [~] Wins on a player's several devices add up toward Hexathon and Hextraordinary — 👤 human. Built 29 December 2026, on Android too. The server has it since that day, staging and production; it starts for players with 2.1. Wins from before the update stay the larger of two devices' counts.
  - [ ] Try it with a build from Xcode on two devices signed in to the same Game Center player: win a game on each. With 26 or more in all, Hexathon unlocks at the win, or as the profile opens.
- [~] Games in the iMessage app earn achievements — 🤖 agent · 👤 human (Sawyer, 11 December 2026). Since 29 December 2026 a game won there counts toward Hexathon (26 wins) and Hextraordinary (100 wins), those won before the update too; nothing else is earned there.
  - [ ] 👤 On your phone, with a build from Xcode: win a game in Messages (a friend's resignation counts), then open Hex Chess. There is no number to see in the app, so with 26 wins or more in all, Hexathon unlocks and Game Center says so.
  - [ ] 👤 Decide which of the board's achievements count there too (a promotion, en passant, a mate…).
  - [ ] 🤖 Those you pick, handed to the app through the App Group as the wins are (`MessagesWins`), which unlocks and reports them the next time it opens. "Hexpress Delivery" (Ideas) could come with it.
- [ ] Better brackets of five places in the leaderboard — 🤖 agent · 👤 human (Sawyer, 12 December 2026). The list under the podium should make places easy to count in fives. The first try, a line three hairlines thick after every fifth place (twice as thick was barely seen), is commented out in `LeaderboardList` (`HexChess/Features/Online/LeaderboardRow.swift`), on every platform: today every row has the same single hairline.
  - [ ] 🤖 Try a better way on iPhone, iPad and the Mac, and show Sawyer screenshots of each.
  - [ ] 👤 Pick one, or none.

## 🧹 Left over from 2.0
Nothing here holds 2.1 up.
- [~] SharePlay: play a friend over FaceTime — 👤 human
  - [ ] the checks on two devices — 👤 human. The simulator has no FaceTime, so only two devices on two Apple Accounts can try it.
    - [ ] Run the app from Xcode on your iPhone. It has a capability, Group Activities, which Xcode should add to your developer account by itself. If it says the provisioning profile doesn't include it: click the project, then the HexChess target, then **Signing & Capabilities**, and press **Try Again**. Run once on **My Mac** too, so the Mac gets it.
    - [ ] Put the same build on a second device signed in to another Apple Account, and FaceTime it from the first.
    - [ ] On the first, press **SharePlay** on the main menu. It should say "Waiting for opponent".
    - [ ] On the second, press **Join** in FaceTime's banner. Hex Chess should open, and both should be at the board, each from their own side, with the other's name.
    - [ ] Play a few moves. Put one phone on its home screen, move on the other, and come back: the move is there.
    - [ ] Resign on one: both show the card with **Rematch**. Press it on one: a new game opens on both, sides swapped.
    - [ ] Leave the call on one phone: the other's bar says "Your opponent left".
- [ ] Empty the Bin — 👤 human. `hexchess-2ca93-6b8b2a5a315e.json`, the server's Google key, is in it. Leave the key of that name in Google Cloud: the server may be using it.
- [ ] 2.0 into `main`, tagged `v2.0` — 🤖 agent, once Sawyer says go. What shipped is build 3, the last one uploaded, archived on 12 December 2026 and committed that evening on `menu-polish` as `068e8f4`. `main` has no commit that it lacks, so `main` only moves forward to it. Ask before pushing.
- [ ] The checks on two phones, now with the App Store's 2.0 — 👤 human. The steps are the device pass's, `docs/HEXCHESS_2.0_PLAN.md` §11. Delete what you did before the release. The App Store's 2.0 plays on the real server, so a finished game counts for both ratings.
  - [ ] Part 5 first, if the old phone still has 1.x: install 2.0 over it. The saved game, the settings and your account come over.
  - [ ] Part 3, online between the two phones, and part 3b, Bluetooth. In a game by code, lock one phone and move on the other: within a few seconds its Lock Screen shows "Your turn!", the new board and the move, without opening the app, and how the game ended once it does.
  - [ ] Random Match on both at once: they find each other. During that game, leave Hex Chess on one phone while the other moves: a "your move" notification arrives, and tapping it opens the game.
  - [ ] Part 6, Game Center accounts.
  - [ ] Step 6, signing in on the Mac.
- [ ] Shadow mode off, from 8 January 2027, two weeks after launch — 🤖 agent · 👤 human
  - [ ] 👤 On 8 January 2027 or after, tell Claude, with the first two weeks' logs.
  - [ ] 🤖 Read the logs first: any end report that disagreed with the server's referee is a bug in one of the two rules ports, to fix before shadow mode goes. Then set `SHADOW_MODE = "false"` for production in `Backend/cloudflare/wrangler.toml` (and staging with it), and say what changes: an app's end report no longer takes back a rating, and the server's own referee decides (`docs/CLOUDFLARE_PLAN.md` §5).
  - [ ] 👤 Deploy what it changes.
- [ ] 1.x wind-down (C7) — 🤖 agent · 👤 human
  - [ ] 🤖 At D6's end (25 June 2027, six months after 2.0, unless Sawyer says otherwise): the closing Firestore rules (`Backend/firestore.rules`), one last nightly sync, then the sync off (`docs/CLOUDFLARE_PLAN.md` §6.3, §6.6).
  - [ ] 👤 Then deploy the closing rules, and delete the functions.
  - [ ] 🤖 25 December 2027, 12 months after 2.0: remove FirebaseAuth, `FirebaseLegacySession`, GoogleSignIn and `GoogleService-Info.plist` from the app, with "Signed in before 2.0?" (`GuestProfile`), then update `CLAUDE.md`. Firebase 12 and GoogleSignIn 10 were never taken: both leave the app then, so a major bump in between is not worth it.
  - [ ] 👤 The same day: delete the Firebase sign-ins and `users` (`docs/CLOUDFLARE_PLAN.md` §6.6).

## 🤖 Android
- [~] The Android app (`android/`, begun 11 December 2026: a native port of 2.0, which plays the iPhone online). It has a list of its own, `android/TO DO.md` — 🤖 agent · 👤 human
  - [ ] 👤 Say whether the package name `com.owlorchard.hexchess` is right, and try the app in Android Studio.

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
new badges, all 29 languages and Hexterminator's English name, and went to review with 2.0.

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

#### New in 2.0 (585 points)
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
Seasoned Hexpert asks for every other achievement, so each one added makes that one harder to earn.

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
  2026-12-11 (`https://hexchess.owlorchard.com/v1`), and 2.0 plays on it since 25 December 2026. C6,
  launch day, is done too: the import, the three secret keys and the nightly sync.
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
