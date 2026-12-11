# Hex Chess — To Do

`[ ]` not started · `[~]` in progress · `[x]` done (delete it once nobody needs to see it)
🤖 agent = open tasks in `TO DO_agent.md` · 👤 human = open tasks for humans in `TO DO_human.md`
Auto-dev works top to bottom. It never starts anything in 💡 Ideas; move an item into a section above to queue it.

2.0 is the next release. Updates 1.5 to 1.8 were folded into it (decision D1), and everything they
planned is built. How 2.0 was built and what is left: `docs/HEXCHESS_2.0_PLAN.md` §11 (the progress
log, the device pass, *Before 2.0 ships*). The server: `docs/CLOUDFLARE_PLAN.md`.

---

## 🎮 In 2.0: the game screen, as chess.com has it
Decided 2026-12-05: this ships in 2.0. The screenshots, the upload and TestFlight below wait for it.
- [x] Game screen: the moves in a bar under the top bar, the move on the board marked — 👤 human
- [x] Game screen: a player bar over and under the board, as chess.com has — 🤖 agent · 👤 human
- [x] Game screen: captured pieces and material lead in the player bars — 🤖 agent
- [x] Game screen: last move's two tiles tinted  (tastefully, our board is beige)— 🤖 agent
- [x] Game screen: step back and forward through the moves — 🤖 agent
- [x] Game screen: coordinates round the board's edge, with a setting — 🤖 agent · 👤 human
- [x] Game screen: dots on the tiles a piece may move to, a ring where it may take — 🤖 agent
- [x] Game screen: Resign and Offer Draw online, Undo against the CPU and in Pass & Play — 🤖 agent · 👤 human
  - [x] built: beside the step buttons under the board, a flag (Resign, online, nearby and against the CPU) and a ½ (Offer Draw, online), which ask first, and an arrow (Undo) against the CPU and in Pass & Play; the server takes a resignation and a draw offer
  - [x] the server deployed to staging (2026-12-06), with notifications of a resignation, a draw offered or accepted, and the last move
  - [x] the checks on two phones (`TO DO_human.md`) — 👤 human
- [x] Game screen: game-over card with player names, Rematch, New Game, Review and Share — 👤 human
  - [x] rebuilt: both players, the score, Rematch and View Board (which is the review: step back through the game)
  - [x] New Game, back to the menu page the game was started from: beside View Board under Rematch, and under View Board online and nearby, where it replaces Main Menu
  - [x] Share, the arrow at the card's top corner, to the system's share sheet: the game's link, alone, which a message shows as one bubble with a picture of the finished board (Sawyer, 2026-12-08: "why dont we just send a link that has a picture built in like the game invite?"; before that a picture from the app, a line and the link, which arrived as three things, and before that the game as text, which `GameTranscript.text` still writes and nothing sends)
  - [x] after View Board, a checkered flag in the row under the board brings the card back
  - [x] the link opens the game in Hex Chess to step through: the whole game is in the link (nothing is kept on a server), with who played; opened, the players show by the names in the link, or by their name and picture as the server has them now
  - [x] put the Worker that draws a shared game's board live, and on the studio's site name `/hexchess/game` in the association file, so a tap on a link opens the app (both 2026-12-10; a phone's check is in `TO DO_human.md`)
  - [x] the link's preview in a message is that game's board, with how it ended for its title (Sawyer chose 2026-12-08: one link with its board): a small Worker of its own on the studio's site, `hexchess-share`, plays the link's moves again and draws it, and keeps nothing (`Backend/cloudflare/src/share`); the app no longer sends a picture of its own. The picture is beige and from White's side, the title in English. The share sheet leaves out Reminders — 👤 only a phone shows the bubble in Messages, once the Worker is live
  - [x] a look on a phone (`TO DO_human.md`) — 👤 human
- [x] Add an option for app themes somewhere. default to beige, but allow a green color scheme thats like chess.com's. maybe a third color scheme as well. possibly but this in settings?
  - [x] Settings ▸ Theme: Beige (as before, the default), Green and Blue, as a row of swatches. The board, the menu's buttons and pickers, the top bar's icons, a game's bars and game-over card, the Puzzles tab and the Live Activity follow it
  - [x] The iMessage app follows it: the app and the iMessage app share the theme and four switches through an App Group (`group.SawyerChristensen.Chexx`), and a change in one is the other's
  - [x] The Learn tab's diagrams stay beige: they are pictures; drawn with the board, they would follow — 🤖 agent
- [x] Puzzles tab: a year of checkmates in two and three moves, in place of "win material" — 🤖 agent
  - [x] every puzzle has one answer (proved by trying every move), the defender holds out as long as it can, and the side to move is never ahead in material; the heading says "Mate in 2"
  - [x] Show next move, in place of Show solution: each press makes one move of the solution, so a mate in three becomes a mate in two to find
  - [x] Hint, left of Show next move: the piece to move wiggles twice where it stands, untinted, and nothing moves
  - [x] Settings ▸ Show Coordinates puts the letters and numbers round the puzzle's board too
- [x] Checkmate: the mated king hops, turning over in the air, lands upside down, and its tile fades to red, in games, puzzles and the iMessage app — 🤖 agent
  - [x] a look on a phone, in a game and in an iMessage bubble — 👤 human
- [x] The iMessage app, rebuilt for 2.0 — 🤖 agent · 👤 human
  - [x] built: one live board that glides from the menu to the game, a gear with the theme and the shared switches, bubbles drawn by the app close up on the move just made, and captions that say the move ("Bishop to a4 · Your turn" to whoever receives it, "Waiting for opponent…" to whoever sent it)
  - [x] in a game: the moves in a bar at the top, step buttons that only look back, and a flag that resigns (asks first; 1.x reads past it)
  - [x] the checks on two phones (`TO DO_human.md`) — 👤 human
- [x] New Game Center achievements
  - [x] built: Hexcuse Me, Hexcommunicated, Hexodus, Hexistential Crisis, Close Hexcounters, Sixth Sense and Hextraordinary, and Hexecutioner renamed Hexterminator in English (📎 Reference) — 🤖 agent
  - [x] in App Store Connect: the 18 that 2.0 adds, created 8 December 2026 by `scripts/create_achievements.py`, to go to review with 2.0; the seven newest at first in English only and with no badge, in all 29 languages with their badges since 9 December 2026 — 🤖 agent
  - [x] Hexclusion Zone (a smothered mate) taken out of the app, 8 December 2026: far too hard to earn on Gliński's board. Deleted from App Store Connect on 9 December 2026, never having been live: 930 points in all — 🤖 agent
- [x] Update the Game Center achievement icons: the nine live achievements have the new badges, all 29 languages and Hexterminator's English name in a version 3 of each, made 8 December 2026 by `scripts/create_achievements.py --new-versions`, which goes to review with 2.0. The seven newest were drawn the same day (*New achievement icons*, below) and have been in App Store Connect since 9 December 2026 — 🤖 agent
- [x] Ask for ratings when a user gets a puzzle streak of two, a first win online or against the cpu
- [x] SharePlay: play a friend over FaceTime — 👤 human
  - [x] built: on a FaceTime call the main menu has SharePlay; one press, the other takes FaceTime's Join, and both are at the board. Rematch swaps sides. Unrated, as over Bluetooth
  - [ ] the checks on two devices (`TO DO_human.md`) — 👤 human
- [ ] Graphics for all listings
- [x] Updated "Whats New" text: rewritten for 2.0 as it is (2026-12-08), in English and the 28 other store languages, and uploaded to version 2.0 in App Store Connect — 🤖 agent

## 🚀 Ship 2.0
In the order of *Before 2.0 ships*. Claude never uploads, deploys, merges into `main`, tags or pushes.
- [ ] The 2.0 device pass: the Mac, iMessage, and what only a phone shows — 👤 human
- [ ] Words: What's New for 2.0, and the drafted translations — 👤 human
- [ ] App Store Connect: the 2.0 versions (the achievements are in 2.0's draft submission since 9 December 2026), new screenshots — 👤 human
- [ ] App Privacy answers and the privacy policy — 👤 human
- [ ] Upload 2.0, and the TestFlight checks on staging — 👤 human
- [ ] A longer TestFlight with friends — 👤 human
- [ ] Launch day (C6): production, review with manual release, the import, release — 👤 human

## 🌙 After 2.0 is out
- [ ] Shadow mode off, two weeks after launch — 🤖 agent · 👤 human
- [ ] 2.0 into `main`, tagged `v2.0` — 🤖 agent · 👤 human
- [ ] 1.x wind-down (C7) — 🤖 agent · 👤 human
- [ ] Mac App Store listing without the "Designed for iPad" badge — 👤 human
- [x] New achievement icons: the seven newest, drawn 8 December 2026 — 🤖 agent

## ❓ Open questions (not blocking)
- [ ] Achievements: who earns Hexplorer — 👤 human
- [ ] A sound of its own for a draw — 👤 human
- [ ] Country list: territories too? — 👤 human

## 💡 Ideas
- [ ] Android version (the server is ready for it: `docs/CLOUDFLARE_PLAN.md` §8)
- [ ] Apple Games app multiplayer invites
- [ ] Game history in profile
- [ ] Alternate board color schemes
- [ ] Mirror-match option for local play (iPad)
- [ ] Favorite opening in profile
- [ ] Variants: the picker back on (McCooey's is built), then Mathewson's, McQuay's and Christensen's (decision D5: their rules)
- [ ] The moves in the iMessage app too
- [x] Delete the storyboards: the launch screen is `UILaunchScreen` in `Info.plist`, 1.x's hex grid redrawn with the white king logo (`scripts/launch-grid.swift`), which no build had shown since September 2026; Messages makes the iMessage app's controller by its class name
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

### Resources
- [Ways to update chess AI / increase computational efficiency](https://web.archive.org/web/20071026090003/http://www.brucemo.com/compchess/programming/index.htm)
- [General Chess Programming Info](https://www.chessprogramming.org/Main_Page)
- [Glinski's Hexchess (Hexagonal chess)](https://en.wikipedia.org/wiki/Hexagonal_chess)
