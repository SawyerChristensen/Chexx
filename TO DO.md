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
  - [ ] the server deployed to staging, and the checks on two phones (`TO DO_human.md`) — 👤 human
- [ ] Game screen: game-over card with player names, Rematch, New Game, Review and Share — 🤖 agent · 👤 human
  - [x] rebuilt: both players, the score, Rematch and View Board (which is the review: step back through the game); Main Menu online
  - [ ] Share (the moves as text) and New Game
- [x] Add an option for app themes somewhere. default to beige, but allow a green color scheme thats like chess.com's. maybe a third color scheme as well. possibly but this in settings?
  - [x] Settings ▸ Theme: Beige (as before, the default), Green and Blue, as a row of swatches. The board, the menu's buttons and pickers, the top bar's icons, a game's bars and game-over card, the Puzzles tab and the Live Activity follow it
  - [x] The iMessage app follows it: the app and the iMessage app share the theme and four switches through an App Group (`group.SawyerChristensen.Chexx`), and a change in one is the other's
  - [ ] The Learn tab's diagrams stay beige: they are pictures; drawn with the board, they would follow — 🤖 agent
- [x] Puzzles tab: a year of checkmates in two and three moves, in place of "win material" — 🤖 agent
  - [x] every puzzle has one answer (proved by trying every move), the defender holds out as long as it can, and the side to move is never ahead in material; the heading says "Mate in 2"
  - [x] Show next move, in place of Show solution: each press makes one move of the solution, so a mate in three becomes a mate in two to find
- [ ] The iMessage app, rebuilt for 2.0 — 🤖 agent · 👤 human
  - [x] built: one live board that glides from the menu to the game, a gear with the theme and the shared switches, bubbles drawn by the app close up on the move just made, and captions that say the move ("Bishop to a4 · Your turn" to whoever receives it, "Waiting for opponent…" to whoever sent it)
  - [x] in a game: the moves in a bar at the top, step buttons that only look back, and a flag that resigns (asks first; 1.x reads past it)
  - [ ] the checks on two phones (`TO DO_human.md`) — 👤 human

## 🚀 Ship 2.0
In the order of *Before 2.0 ships*. Claude never uploads, deploys, merges into `main`, tags or pushes.
- [ ] The 2.0 device pass: the Mac, iMessage, and what only a phone shows — 👤 human
- [ ] Words: What's New for 2.0, and the drafted translations — 👤 human
- [ ] App Store Connect: the 11 new achievements, the 2.0 versions, new screenshots — 👤 human
- [ ] App Privacy answers and the privacy policy — 👤 human
- [ ] Upload 2.0, and the TestFlight checks on staging — 👤 human
- [ ] A longer TestFlight with friends — 👤 human
- [ ] Launch day (C6): production, review with manual release, the import, release — 👤 human

## 🌙 After 2.0 is out
- [ ] Shadow mode off, two weeks after launch — 🤖 agent · 👤 human
- [ ] 2.0 into `main`, tagged `v2.0` — 🤖 agent · 👤 human
- [ ] 1.x wind-down (C7) — 🤖 agent · 👤 human
- [ ] Mac App Store listing without the "Designed for iPad" badge — 👤 human
- [ ] New achievement icons — 👤 human

## ❓ Open questions (not blocking)
- [ ] Achievements: who earns Hexplorer, Hexecutioner and Hextreme Measures — 👤 human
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
- [ ] Delete the storyboards
- [ ] Timed games, with a clock in each player bar (online)
- [ ] Premoves in online games
- [ ] Quick chat or emotes in online games
- [ ] Game review with the CPU: best moves, mistakes, an accuracy score

---

## 📎 Reference

### Achievements
All 20 are in the app. The 11 marked *new* still need their App Store Connect entries (see 🚀) and an icon.

| Achievement | Description | Status | Icon graphic |
| --- | --- | --- | --- |
| Hexceptional Win! | Win your first game | In Game Center | 1 - Gold |
| Hex Machina | Checkmate the CPU | In Game Center | Robot emoji - Blue |
| Hexceeded Hexpectations | Win a joined game | In Game Center | Hands shaking emoji - Blue |
| Friendly Hexchange | Have a player join a game you created | In Game Center | Mail emoji - Blue |
| Hexcalibur | Underpromote a pawn to a knight | In Game Center | Knight icon - Green |
| Hexecutioner | Checkmate after capturing all enemy pieces | In Game Center | Swords emoji - Red |
| Hexperimenter | Win with 10 different openings | new | |
| Hexathon | Win 26 games | new | |
| Hexpedition | Move your king to the opposing king's starting position | In Game Center | Map emoji - Blue |
| Hexplorer | Visit every tile in a single game | new | |
| Hextra Power | Promote a pawn for the first time | In Game Center | Pawn icon - Green |
| Hexceptional Morale | Promote 3 pawns in a single game | new | |
| The Great Hexcape | Checkmate after being put in check 3 times | new | |
| Hexclusion Zone | Deliver a smothered mate | new | |
| Hextreme Measures | Checkmate using your own king | In Game Center | King icons - Red |
| Tactical Hexcellence | Checkmate without losing any pieces | new | |

#### Secret
| Achievement | Description | Status | Icon graphic |
| --- | --- | --- | --- |
| Hexpect the Unexpected | Open by moving your king | new | |
| Hexhausted | Have a game last over 100 turns | new | |
| Seasoned Hexpert | Complete all other achievements | new | |
| Un-Hexciting Finish | Deliver a stalemate | new | |

### Resources
- [Ways to update chess AI / increase computational efficiency](https://web.archive.org/web/20071026090003/http://www.brucemo.com/compchess/programming/index.htm)
- [General Chess Programming Info](https://www.chessprogramming.org/Main_Page)
- [Glinski's Hexchess (Hexagonal chess)](https://en.wikipedia.org/wiki/Hexagonal_chess)
