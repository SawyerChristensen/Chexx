# Hex Chess — Human To Do

Things only a person can do: artwork, App Store Connect, credentials and deploys, real-device checks, product decisions.
Each `##` heading matches a feature in `TO DO.md`. Check a box when it's done and auto-dev takes it from there.
The game screen ships in 2.0, so its decisions come first: agents are waiting on them. The step-by-step for most of the 🚀 part is in `docs/HEXCHESS_2.0_PLAN.md` §11: *The 2.0 device pass* and *Before 2.0 ships*.

---

## Game screen: a player bar over and under the board, as chess.com has
The new game screen is built (December 2026). Nothing is committed until you say so.
- [ ] Quit Xcode with ⌘Q and open it again first: a file was added to the package (`BoardCoordinates.swift`), and an open Xcode says *"Cannot find 'BoardCoordinates' in scope"* until it is reopened.
- [ ] Look at a game on an iPhone, an iPad on its side and the Mac, against the CPU, in Pass & Play and online: the moves in a bar across the top ("Gliński's Variant" until the first move), the opponent's bar over the board and yours under it, each with its side's king (a player's photo online, in a hexagon), what each side has taken under the names with "+3" for who is ahead, "Your turn", "Thinking" and "Check!" at a bar's right, the last move's two tiles in pale gold, dots on the tiles a picked-up piece may go to and a red glow, swelling and fading, round a piece it may take. Say what to change.
- [ ] Press ‹ and › under the board (the arrow keys on the Mac), and tap a move in the bar: the board should show the game as it was, and take no moves until you are back at the newest.
- [ ] In Pass & Play, watch the board turn: the letters and numbers round its edge go round with it. For Black the letters are over the board and the numbers down its right side.

## Online: the Lock Screen's Live Activity follows the opponent's moves
Built 2026-12-09: a locked phone kept saying "Waiting on …" after the opponent had moved, because the app was asleep and only it updated the activity. Now the server pushes each of the opponent's moves to it. Nothing is committed until you say so.
- [x] Done 2026-12-09 (Claude deployed staging at your yes, version `c2eb6cba`). The server on staging sends the pushes. Nothing changed in the database.
- [ ] With two phones on a build from Xcode with this change (an older build never gives the server the activity's token), start a game by code. On one phone make a move, then lock it. Move on the other phone: within a few seconds the locked phone's Lock Screen should show "Your turn!", the new board and the move ("Rook to i5"), without opening the app. Do it a few times, and once with a capture and once with a check.
- [ ] Mate, resign or agree a draw while the other phone is locked: its activity should say how the game ended, "You lost" or "You won!", and go away after about 15 minutes.

## Game screen: coordinates on the board's edge tiles
- [ ] Claude chose: on by default, with Settings ▸ Show Coordinates to turn them off, and drawn outside the tiles rather than in their corners, which the pieces cover. Say if you would rather have them off by default.

## Game screen: Resign and Offer Draw online, Undo against the CPU and in Pass & Play
Built December 2026. Nothing is committed until you say so. You decided (2026-12-06): a move can be taken back against the CPU, a game with an undo earns achievements as usual, and a game against the CPU can be resigned too.
The buttons are under the board, left of ‹ and ›, where a thumb reaches them: an arrow (Undo) against the CPU and in Pass & Play, a flag (Resign) online, nearby and against the CPU, a ½ (Offer Draw) online. They are pictures, with no words, and Pass & Play has the arrow alone. Resign and Offer Draw ask first: the row turns into Cancel beside Resign.
- [ ] On one phone, from Xcode: play a move against the CPU, wait for its reply and press the arrow: both moves go back and it is your turn. Play a move and press the arrow before the CPU answers: your move alone goes back, and the CPU plays nothing. In Pass & Play the arrow takes back one move and the board turns back. Say if you would rather have these buttons in a menu beside the gear.
- [ ] On one phone, against the CPU: press the flag, then Cancel: nothing happens. Press the flag, then Resign: the game-over card says the CPU won "by Resignation", with the losing sound, and "Resigned" is in your bar. Rematch starts a new game that is not over. Go back to the menu after resigning: Single Player has no Resume.
- [x] Done 2026-12-06 (Claude deployed staging at your yes, version `c4d56b87`). Before trying it online, put the new server on staging: in Terminal, `cd ~/Documents/Chexx/Backend/cloudflare`, then `npm run deploy -- --env staging`. Nothing changes in the database. Until then the flag and the ½ do nothing online, and no notification of a resignation or a draw is sent: the server there does not know them yet. Then put this build on both phones: a build from before today does not know a resignation or a draw offer when it is sent one, and has no words for the new notifications.
- [ ] Online, with two phones on this build in a game by code (the steps are in `docs/HEXCHESS_2.0_PLAN.md` §11, part 3c):
  - [ ] Resign: the flag, then Cancel, does nothing. The flag, then Resign: both phones show the game-over card, won "by Resignation"; "Resigned" is in the loser's bar; both ratings change as for a win and a loss.
  - [ ] Offer Draw, declined: press ½, then Offer Draw. "Draw offered" is in your bar, and on the other phone the ½ lights up, with a tap. Press it there, then Decline: the offer is gone on both, and your ½ is dimmed until two more moves are made.
  - [ ] Offer Draw, accepted: after two moves offer again, and on the other phone press the lit ½, then Accept Draw. Both show "Draw by Agreement!" and "Draw agreed" in both bars, and the ratings change as for a draw.
  - [ ] An offer the other phone answers with a move instead: it goes away on both.
  - [ ] Resign while the other phone is on its home screen: a notification arrives there, "<your name> resigned. You won!", in that phone's language. Tap it: the game opens with the card, and its sound. Leave, and open the game again by typing its code under Join: the card is there, without its sound the second time, and the win is not counted again.
  - [ ] Offer a draw while the other phone is on its home screen: "<your name> offers a draw." arrives there. Tap it: the game opens with the ½ lit. Put the first phone on its home screen and accept on the other: "<name> accepted your draw offer." arrives on the first.
  - [ ] Play a game to checkmate, with the losing phone on its home screen for the last move: "<name> made a move. The game is over." arrives instead of "It's your turn!". Tap it: the game opens on the mate.
  - [ ] With Settings ▸ Online Turn Notification off on a phone, none of these arrive there. The switch covers all of a game's notifications now, not only turns.
  - [ ] After a game ended by resignation or agreement, lock the phone: the Lock Screen's picture of the game says who won, or that it was drawn, with "Resignation" or "Agreement" under it.
- [ ] Bluetooth, two phones (part 3b): the flag is under the board and the ½ is not. Resign on one: both show the card.
- [ ] Not a blocker: the new words are drafted in every language and marked **Needs Review** in Xcode: Undo, Resign, Offer Draw, Accept Draw, Decline, Draw offered, Draw agreed, Resigned, Resignation, Agreement.

## Game screen: game-over card with player names, Rematch, New Game, Review and Share
- [ ] Quit Xcode with ⌘Q and open it again first: two files were added to the package (`SharedGame.swift`, `SharedGameTests.swift`), and an open Xcode says *"Cannot find 'SharedGame' in scope"* until it is reopened.
- [ ] On a phone, finish a game against the CPU (the quickest way: Single Player, New Game, make one move, press the flag under the board, then Resign). The card has Rematch, and under it New Game beside View Board. Say if it reads well.
- [ ] The same card in dark mode (Control Centre, or Settings ▸ Display & Brightness): the two kings stand on the card with a thin white line round them and no black blot behind them. The iMessage app's card at the end of a game, in dark mode, the same.
- [x] Done 2026-12-10 (Claude deployed it at your word, version `d895f28a`). The Worker that draws a shared game's board is live, on the route `owlorchard.com/hexchess/game*`: the game's page, its picture and its icon answer there, and the site's other pages are as they were. To see it, open this in Safari: `https://owlorchard.com/hexchess/game?g=glinski&w=Sam&b=Ada&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw`. "Sam wins by Checkmate!" over a board with Black's king fallen on its side on a red tile.
- [ ] After that, on a phone: finish a game, press the arrow at the card's top right corner, choose Messages and send it to yourself. One bubble arrives (you chose this, 2026-12-08: one link with its board): the board as the game ended, and under it how it ended, "… wins by Checkmate! · Hex Chess". The share sheet's own top shows the same picture after a second or two, and Reminders is not among its apps. Then share to Notes and to Mail and say what arrives in each: it is the link, which Notes shows with its picture. The picture is always the beige board seen from White's side, whatever your theme and side, and the words under it are in English, as the invite's are: tell Claude if you want your theme, your side, or the phone's language.
- [ ] Press View Board: the card goes. Step back and forward through the game with the arrows under the board. Where the flag was there is now a checkered flag: press it, and the card is back.
- [ ] Press New Game: you are on the Single Player page, where the game was started, and it has no Resume.
- [ ] Finish a game online (the ½ under the board offers a draw). The card has View Board, and under it New Game, which goes back to the page the game was started from (Host, Join or Online). It was called Main Menu before: say if you would rather have that name back.
- [ ] On the Mac, the arrow opens the Mac's own share menu: check that it opens beside the arrow, that Copy puts the game's link on the clipboard, and that Messages or Mail from that menu gets the link.
- [ ] The link, `https://owlorchard.com/hexchess/game?…`, is the whole game (nothing is kept on a server), so it is long: about 400 characters for a game of 60 moves a side. In Messages it is hidden behind the picture. Share a finished game to Notes or Mail, where it may show in full, and say if it is too much to look at.
- [x] Done 2026-12-10, published at your word (the OwlOrchardWebsite repository's commit `1fb2755`, pushed to `main`): the association file names `/hexchess/game` beside `/hexchess/join/*`, so a tap on a game's link can open the app, and Hex Chess's privacy policy has a section *Sharing a finished game* (what a link holds, that owlorchard.com reads it to draw the board and keeps nothing), dated 10 December 2026. Read it on the policy's page and say if you want it worded otherwise. The app needs no change.
- [ ] The website, for the icon beside an invite's link (you asked 2026-12-08: a shared link shows Owl Orchard's two O's, and said to use `flatIcon512.png` from HexChessCollection). Made and published at your word ("Yes, edit it", "Yes, push it"; the OwlOrchardWebsite repository's commit `5775202`, pushed to `main`): `public/assets/hexchess-flat-192.png` (your flat icon at 192 pixels), and Hex Chess's three pages (the invite, the app's page, its privacy policy) name it as their favicon and their `apple-touch-icon`, in place of the app's glass icon and the owl (`tools/build.py`, `README.md`). Every other page is as it was. To see it: send yourself a new invite from Hex Chess (Online ▸ Host ▸ Share Code ▸ Messages): the small icon beside the link, and at the top of the share sheet, is Hex Chess's. A message already sent keeps the icon it was sent with. A finished game's link has the same icon once the Worker above is live: the Worker serves it itself.
- [ ] After the website is published, on a phone with the build from Xcode: finish a game against the CPU, press the arrow on the card and send the game to yourself in Messages. Tap the link in the message. Hex Chess opens on the Play tab with the finished game on the board, no card over it. (If Safari opens instead, the association file is not live yet: iPhones fetch it when the app is installed, so delete the app, install it again and try once more.)
- [ ] In that opened game: the bar under the board has your name and picture, the other bar says "CPU" and its level. The arrows under the board step back and forward through the game; no piece can be picked up. The checkered flag brings the card: it has View Board and New Game, no Rematch. The chevron at the top left goes back to the menu. No sound plays, and afterwards your wins and achievements are as they were.
- [ ] Host a game with a friend who has a Game Center photo, finish it (the ½ offers a draw), share it and open its link on either phone: both bars have the right name and picture. Then turn on Airplane Mode, tap the link again: the names are still there, without the pictures.
- [ ] Play a Random Match to the end, share it, open the link: the stranger has their name and no picture, as during the game.
- [ ] On the Mac (once the website is published): click a game's link in Messages or Notes. Hex Chess opens with the game. If the browser opens instead, say so.
- [ ] Paste a link into Notes, delete its last ten characters and tap it: the app opens and shows no game, since a link that is not whole is not shown.

## Puzzles tab: Hint
Built December 2026. Nothing is committed until you say so.
- [ ] On a phone, open the Puzzles tab and press Hint, left of Show next move: the piece to move rises a little and rocks twice where it stands, with no tint, and nothing moves. Press it again: it rocks again. Say if it should rock more, less, or more slowly.

## Checkmate: the king falls over
Built December 2026. Nothing is committed until you say so.
- [ ] On a phone, mate the CPU at its easiest level, or play a puzzle out with Hint and Show next move: after the mating piece lands, the king hops, turns over in the air, lands upside down, and its tile fades to red. Only then does the game-over card come up. Say if the hop, the red or the wait before the card should change.
- [ ] In iMessage, with two phones, play a game to mate: the same happens in the window, and in the mating move's bubble as it replays.

## Add an option for app themes somewhere
Built December 2026: Settings ▸ Theme, with Beige (the default), Green and Blue. Nothing is committed until you say so.
- [ ] Quit Xcode with ⌘Q and open it again first: two files were added to the package (`AppTheme.swift`, `AppThemeTests.swift`), and an open Xcode says *"Cannot find 'AppTheme' in scope"* until it is reopened.
- [ ] On a phone, open Settings (the gear), tap Green, then Blue: the board, the menu's buttons, the top bar's icons and a game's bars change at once. Play a few moves in each, in light and dark mode, and say what to change: the names, or a colour.
- [x] The iMessage app follows the theme too (December 2026, at your word): it has a gear of its own, and a theme chosen in either is the other's. See the next section for what to check.

## The iMessage app, rebuilt for 2.0
Built December 2026. The simulator shows the menus and the board but never a bubble, so these need phones.
- [ ] Quit Xcode with ⌘Q and open it again first: files were added to the package (`BoardCloseUp.swift`, `MoveLine.swift`, `MoveHistoryStrip.swift`, `GameRowButtons.swift`, and the folders `HexChessKit/UI/Settings` and `HexChessKit/UI/Game`), and an open Xcode says *"Cannot find … in scope"* until it is reopened. Then Product ▸ Clean Build Folder (⇧⌘K) once.
- [ ] App Group, once: in Xcode click the blue HexChess project at the top of the left column, pick the **HexChess** target, then **Signing & Capabilities**. There should be an **App Groups** box with `group.SawyerChristensen.Chexx` ticked. If it is listed in red or unticked, tick it (Xcode registers it with Apple). Do the same for the **HexChessMessages** target. Without it the app runs, and the two just don't share their settings.
- [ ] On your phone, in Messages: + ▸ Hex Chess. The board is the real board, tilted in the corner; Start Game! and Total Wins are beside it, not far apart in size; the king beside "Hex Chess" is large and level with the gear, which is the symbol alone, in no glass circle. Say what looks wrong.
- [ ] Tap the gear (top right): Theme, Show Legal Moves, Show Coordinates, Sound Effects. Pick Fern, close it, then open Hex Chess itself: it is green too. Change it back in the app's settings, and look in Messages again.
- [ ] Start Game!: the invitation appears in the message field and the menu says "Send the invitation". Press Start Game! again: it is sent (December 2026, at your word), the message field is empty, and the menu says "Waiting for opponent" over View Board. **If a copy of the invitation is left in the message field, tell Claude:** Apple's documents don't say whether Messages takes it out. The simulator leaves it there, but the simulator also sends nothing, so it proves nothing either way. Deleting such a copy with its ✕ leaves the game waiting, as it should. Sending it with the field's own ↑ still works too.
- [ ] In a game, in the keyboard's place, press New Game under View Board: View Board turns into Start Game! where it stands, its words blurring from one to the other, and New Game into "Send the invitation". No second button appears beside the first.
- [ ] In the keyboard's place, look at the right edge (December 2026, at your word): the point of Start Game!, View Board and Rematch is level with the right side of the gear, no nearer the edge. New Game, under View Board, and View Board, under Rematch, are smaller buttons with an outline, as the app's menu has them, their words close to the outline. Neither touches the board: on the iPhone 17e simulator there are about 3 points between New Game and the nearest tile. On a phone narrower than that, the menu moves right only as far as it must to keep clear. Say if New Game looks too close to the board or too small.
- [ ] With a second phone: the bubble in the conversation is the board close up, not a picture, and when a move arrives the piece slides from where it was to where it went. Under it, in the middle of a bar that is white (black in dark mode), as the conversation is: "Pawn to e5 · Your turn" on your side ("· Check!" or "· Checkmate!" when it is), and on theirs "Waiting for opponent" with its dots typed one after another, as in Decked Out and Pocket Poker. Say if the bubble should be shorter or taller still (it is 190 points now, from 216).
- [ ] Tap a bubble: the window opens at full height, the board glides to the middle, and the last move is played. Make a move: it is sent by itself and the opponent's bar, over the board, shows the waiting dots; back in the keyboard's place "Waiting for opponent" is in the middle of the window, over View Board, with the same typed dots as the bubble. If the move lands in the message field instead, tell Claude: that is the fallback, and it should not happen on a phone.
- [ ] In a game: the king and "Hex Chess" stay at the top left, level with the gear, and the moves are in a bar under them, half way down to the opponent's name. Tap one, or use ‹ and › under your bar: the board shows that move and no piece can be picked up until you are back at the newest (›| or a tap on the last move). While you look back, have the other phone move: the board comes back to the game as it stands.
- [ ] The flag under your king: it asks first, Cancel beside a red Resign. Resign: the other phone's bubble says "Resignation · You won!", yours "Resignation · You lost", your bar says Resigned, and the other phone's Total Wins goes up by one, once, however often the bubble is opened.
- [ ] With a game waiting on you, open Hex Chess in the keyboard's place: "Your turn" is words beside a dot now, with the move they made under it, and View Board is the only filled button. Say if it still reads as a button.
- [ ] Finish a game: the card with both kings, the score and Rematch; View Board puts it away and Rematch stays under the board, beside the step buttons.
- [ ] A 1.x phone still plays: it sees a picture and a caption in place of the live bubble, and its moves arrive as before (this is Part 2 of the device pass, below). 1.x has no resigning: if you resign against it, its bubble says who won but its game goes on, and a move it then makes carries the game on for you too.

## SharePlay: play a friend over FaceTime
Built 2026-12-08. Nothing is committed until you say so. SharePlay is on the main menu, under Pass & Play and Online, and only while you are on a FaceTime call. The simulator has no FaceTime, so only two devices can try it.
- [ ] Open the project in Xcode and run it on your iPhone. The app has a new capability, Group Activities. Xcode should add it to your developer account by itself. If it says the provisioning profile doesn't include it: click the project, then the HexChess target, then **Signing & Capabilities**, and press **Try Again**. Run once on **My Mac** too, so the Mac gets it.
- [ ] Put the same build on a second device signed in to another Apple Account, and FaceTime it from the first.
- [ ] On the first, open Hex Chess and press **SharePlay**. It should say "Waiting for opponent".
- [ ] On the second, press **Join** in FaceTime's banner. Hex Chess should open, and both should be at the board, each from their own side, with the other's name.
- [ ] Play a few moves. Put one phone on its home screen, move on the other, and come back: the move is there.
- [ ] Resign on one: both show the card with **Rematch**. Press it on one: a new game opens on both, sides swapped.
- [ ] Leave the call on one phone: the other's bar says "Your opponent left".
- [ ] Not a blocker: the four new lines are drafted in every language and marked **Needs Review** in Xcode.

## The 2.0 device pass: the Mac, iMessage, and what only a phone shows
These parts work on today's build, from Xcode; the rest of the pass waits for TestFlight.
- [ ] Part 1, the Mac (steps 1–5 and 7; step 6, signing in on the Mac, comes with TestFlight).
- [ ] Part 2, iMessage between the new phone and the old one (steps 8–12a).
- [ ] Part 4, things only a phone shows (steps 18–21): the Game Center photo, the home screen in light and dark and on an iPad, notifications, dragging while the computer thinks, the taps on check and on a win.
- [ ] Tell Claude the results, step by step. Anything that fails is fixed before going on.
- If there is time, three small looks while you're there:
  - [ ] Moves played quickly, and a check right after a move: the sounds don't cut each other off.
  - [ ] The iMessage app's Start Game! button, in the keyboard's place and at full height, with the phone in Spanish (the longest translation), and at a large text size: the words fit, and the board does not run under them.
  - [ ] "Waiting for opponent" in the iMessage app's menu (after you send an invitation), in French, Polish or Bengali: it fits beside the board, and the text doesn't jump as the dots come and go.

## Words: What's New for 2.0, and the drafted translations
- [ ] Read 2.0's What's New and say yes or what to change. Claude rewrote it on 2026-12-08 for 2.0 as it is (four tabs, the daily puzzle, the game screen, Undo and Resign, codes, Bluetooth and SharePlay, sharing a game, the iMessage app, Learn's boards, the Mac, Game Center, four new languages), in all 29 languages, and uploaded it to version 2.0 in App Store Connect, where you can read it on each language's page. It names no number of achievements, since that list was still changing. If the Mac version has to wait, the Mac line comes out. To change it: tell Claude, or edit `en` in `scripts/metadata.json` (`whats_new`) and ask for the translations; then from the Chexx folder, `scripts/run.sh --whats-new-only --version 2.0 --dry-run`, and the same without `--dry-run`.
- [ ] Not a blocker: read the translations Claude drafted, marked **Needs Review** in Xcode. Open `HexChess/Resources/Localizable.xcstrings`, pick a language on the left, and read the rows marked Needs Review (a few more are in `HexChessMessages/Localizable.xcstrings` and `HexChess/Resources/InfoPlist.xcstrings`). Look hardest at the 17 new achievement names, which are puns. Type over any you want to change; right-click ▸ **Mark as Reviewed** when one is fine.
- [ ] Not a blocker: Hungarian, Greek, Romanian, Slovak and Croatian came in on 9 December 2026, at your word, every string drafted and marked **Needs Review**. If you know someone who speaks one, have them read the achievement names first (puns), then the Learn tab. The game's name in each: Hexasakk, Εξαγωνικό σκάκι, Șah hexagonal, Hexašach, Heksašah (each fits whole under the Home Screen icon). Hungarian writes the rating "Élő-pont", as Hungarian chess does (Arpad Elo was Élő Árpád). 2.0's What's New, above, still says four new languages: it is nine now, if these ship with 2.0. They have no App Store pages yet.

## App Store Connect: the 2.0 versions, new screenshots
- [x] Create the 18 new Game Center achievements. Claude did, on 8 December 2026, with `scripts/create_achievements.py`: the points `TO DO.md` lists, the five secret ones (`UnHexcitingFinish`, `HexpectTheUnexpected`, `Hexhausted`, `SeasonedHexpert`, `HexistentialCrisis`) secret, the first eleven in all 29 languages with their badges, the seven newest in English with no badge.
- [x] Delete the Hexclusion Zone achievement, which the app no longer has (8 December 2026: far too hard to earn on Gliński's board). Claude did, on 9 December 2026, at your word: it had never been live, and App Store Connect now has 26 achievements, 930 points.
- [x] The last seven in all 29 languages, with their badges. Claude did, on 9 December 2026: their names (the app's) and descriptions are in `scripts/metadata.json`, sent with `scripts/create_achievements.py`. To read them: App Store Connect ▸ Hex Chess ▸ Game Center ▸ an achievement ▸ a language. It adds their languages and badges in App Store Connect.
- [x] Rename `Hexecutioner` to Hexterminator in English, and give the nine live achievements their new badges and all 29 languages. Claude did, on 8 December 2026, with `scripts/create_achievements.py --new-versions`: each has a version 3 waiting to go to review. Players see version 2 (13 languages, the old badges, Hexecutioner) until Apple approves it.
- [ ] Make a new version, 2.0, for iOS and one for macOS. iOS 2.0 is there. For the Mac: on Hex Chess's page in App Store Connect, **Add Platform** in the sidebar ▸ **macOS** ▸ **Add**, then change its version from 1.0 to 2.0. It is the same app, not a second listing: one bundle id, one price, and once both platforms pass review, one purchase for both (universal purchase, which can't be undone). Its description, promotional text and screenshots start empty; the rest is copied from iOS.
- [x] The 26 achievements put in for review with 2.0. Claude did, on 9 December 2026: a draft iOS submission holds the 17 new ones and the nine live ones' version 3 (App Store Connect ▸ Hex Chess ▸ **App Review**: "Draft Submission"). 2.0 itself can't join it until it has a build. Once it does, **Add for Review** on 2.0's page puts it in the same draft. Press **Submit for Review** only then: submitted without 2.0, the 17 new achievements would be reviewed against 1.4, which can't earn them.
- [ ] Screenshots, once the game screen's work is in (it ships in 2.0). 2.0's home screen and game screen look different, so every screenshot that shows the old menu or the old game screen needs taking again.
  - [ ] Mac screenshots (the Mac version can't be submitted without them)
  - [ ] Better iPad screenshots (about 1/3 of players)
  - [ ] Revise the Russian screenshot text
  - [ ] Revise the Chinese screenshot text, and add Traditional Chinese
  - [ ] Dutch screenshots
  - [ ] Decide whether the gaps in the listing canvas should be shorter

## App Privacy answers and the privacy policy
- [ ] App Store Connect ▸ Hex Chess ▸ App Privacy, and the privacy policy: online data is now kept by Cloudflare, not Google Firebase. The exact steps are in `docs/CLOUDFLARE_PLAN.md` §9.4, *App Store Connect*.

## Upload 2.0, and the TestFlight checks on staging
After the game screen's work is in: it ships in 2.0.
- [ ] In Xcode: **Any iOS Device**, Product ▸ Archive, then Distribute App ▸ App Store Connect. The same with **Any Mac**. Then in Terminal: `python3 scripts/upload_metadata.py --whats-new-only --version 2.0` (`--dry-run` first).
- [ ] TestFlight plays on the staging server. Add yourself as a tester, then, from the device pass:
  - [ ] Part 5 first, on the old phone: install 2.0 over 1.x. The saved game, the settings and your account come over.
  - [ ] Part 3, online between the two phones, and part 3b, Bluetooth.
  - [ ] Part 6, Game Center accounts.
  - [ ] Step 6, signing in on the Mac.
- [ ] With both phones on 2.0: Random Match on both at once (they find each other). During that game, leave Hex Chess on one phone while the other moves: a "your move" notification arrives, and tapping it opens the game.

## A longer TestFlight with friends
- [ ] A week or two, a few friends, on iPhone and iPad (decision D1).

## Launch day (C6): production, review with manual release, the import, release
- [ ] Set up the production server the way staging was set up (`docs/CLOUDFLARE_PLAN.md` §9.4), before submitting.
- [ ] Submit 2.0 for review with **Manually release this version** chosen.
- [ ] When Apple approves: run the import that brings 1.x players over and check its counts (`Backend/cloudflare/README.md`, *Launch day (phase C6)*), then release 2.0.

## Shadow mode off, two weeks after launch
- [ ] Two weeks after 2.0 is released, tell Claude, then deploy what it changes.

## 2.0 into `main`, tagged `v2.0`
- [ ] When 2.0 is live on the App Store, tell Claude to merge it into `main` and tag it. It asks before pushing.

## 1.x wind-down (C7)
- [ ] When D6 ends, deploy the closing Firestore rules Claude writes, and delete the functions. D6 is six months after 2.0 unless you say otherwise.
- [ ] 12 months after 2.0: delete the Firebase sign-ins and `users` (`docs/CLOUDFLARE_PLAN.md` §6.6).

## Mac App Store listing without the "Designed for iPad" badge
- [ ] Once the 2.0 Mac version is live, check the listing no longer says "Designed for iPad. Not verified for macOS".

## New achievement icons
- [x] Badges for the seven newest achievements (Hexcuse Me to Hextraordinary in `TO DO.md`). Claude drew them on 8 December 2026, beside the other 20 in `~/HexChessCollection/Achievement Icons` (`Overview.png` shows all 26), and the Game Center document has them.

## Achievements: who earns Hexplorer
- [ ] **Hexplorer** counts a tile as visited when *either* player moves onto it; starting tiles don't count until something moves onto them. Say if you want it stricter (only your own pieces): a one-line change.
- [x] **Hexterminator** (`Hexecutioner`) and **Hextreme Measures** go only to a winner on this device since 2026-12-10, as every newer achievement does (you said: the CPU mating you with its king is the CPU doing it). In Pass & Play either player can still earn them.

## A sound of its own for a draw
- [ ] A draw plays the loss sound, as it always has, which may read as "you lost". Want a neutral sound? If so, it needs a sound file.

## Country list: territories too?
- [ ] The country list has every sovereign state. 36 more codes the system knows are left out: mostly territories such as Gibraltar, Greenland, the Faroe Islands, the Falklands, French Polynesia and the US Virgin Islands. The list already has some territories (Puerto Rico, Hong Kong, Taiwan, the Cayman Islands), so this is a scope call. A few of the 36 aren't places at all (EU, UN), and two have no flag emoji (Bouvet, Heard & McDonald).
