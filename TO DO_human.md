# Hex Chess — Human To Do

Things only a person can do: artwork, App Store Connect, credentials and deploys, real-device checks, product decisions.
Each `##` heading matches a feature in `TO DO.md`. Check a box when it's done and auto-dev takes it from there.
The game screen ships in 2.0, so its decisions come first: agents are waiting on them. The step-by-step for most of the 🚀 part is in `docs/HEXCHESS_2.0_PLAN.md` §11: *The 2.0 device pass* and *Before 2.0 ships*.

---

## Game screen: a player bar over and under the board, as chess.com has
The new game screen is built (December 2026). Nothing is committed until you say so.
- [ ] Quit Xcode with ⌘Q and open it again first: a file was added to the package (`BoardCoordinates.swift`), and an open Xcode says *"Cannot find 'BoardCoordinates' in scope"* until it is reopened.
- [ ] Look at a game on an iPhone, an iPad on its side and the Mac, against the CPU, in Pass & Play and online: the moves in a bar across the top ("Gliński's Variant" until the first move), the opponent's bar over the board and yours under it, each with its side's king (a player's photo online, in a hexagon), what each side has taken under the names with "+3" for who is ahead, "Your turn", "Thinking" and "Check!" at a bar's right, the last move's two tiles in pale gold, dots on the tiles a picked-up piece may go to and a ring round a piece it may take. Say what to change.
- [ ] Press ‹ and › under the board (the arrow keys on the Mac), and tap a move in the bar: the board should show the game as it was, and take no moves until you are back at the newest.
- [ ] In Pass & Play, watch the board turn: the letters and numbers round its edge go round with it. For Black the letters are over the board and the numbers down its right side.

## Game screen: coordinates on the board's edge tiles
- [ ] Claude chose: on by default, with Settings ▸ Show Coordinates to turn them off, and drawn outside the tiles rather than in their corners, which the pieces cover. Say if you would rather have them off by default.

## Game screen: Resign and Offer Draw online, Undo against the CPU and in Pass & Play
Built December 2026. Nothing is committed until you say so. You decided (2026-12-06): a move can be taken back against the CPU, a game with an undo earns achievements as usual, and a game against the CPU can be resigned too.
The buttons are under the board, left of ‹ and ›, where a thumb reaches them: an arrow (Undo) against the CPU and in Pass & Play, a flag (Resign) online, nearby and against the CPU, a ½ (Offer Draw) online. They are pictures, with no words, and Pass & Play has the arrow alone. Resign and Offer Draw ask first: the row turns into Cancel beside Resign.
- [ ] On one phone, from Xcode: play a move against the CPU, wait for its reply and press the arrow: both moves go back and it is your turn. Play a move and press the arrow before the CPU answers: your move alone goes back, and the CPU plays nothing. In Pass & Play the arrow takes back one move and the board turns back. Say if you would rather have these buttons in a menu beside the gear.
- [ ] On one phone, against the CPU: press the flag, then Cancel: nothing happens. Press the flag, then Resign: the game-over card says the CPU won "by Resignation", with the losing sound, and "Resigned" is in your bar. Rematch starts a new game that is not over. Go back to the menu after resigning: Single Player has no Resume.
- [ ] Before trying it online, put the new server on staging: in Terminal, `cd ~/Documents/Chexx/Backend/cloudflare`, then `npm run deploy -- --env staging`. Nothing changes in the database. Until then the flag and the ½ do nothing online, and no notification of a resignation or a draw is sent: the server there does not know them yet. Then put this build on both phones: a build from before today does not know a resignation or a draw offer when it is sent one, and has no words for the new notifications.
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
- [ ] Look at the new card on a phone (finish a game against the CPU, and one online), and say if it reads well. It has Rematch and View Board, or View Board and Main Menu online; say whether it should also have Share and New Game.

## Add an option for app themes somewhere
Built December 2026: Settings ▸ Theme, with Beige (the default), Green and Blue. Nothing is committed until you say so.
- [ ] Quit Xcode with ⌘Q and open it again first: two files were added to the package (`AppTheme.swift`, `AppThemeTests.swift`), and an open Xcode says *"Cannot find 'AppTheme' in scope"* until it is reopened.
- [ ] On a phone, open Settings (the gear), tap Green, then Blue: the board, the menu's buttons, the top bar's icons and a game's bars change at once. Play a few moves in each, in light and dark mode, and say what to change: the names, or a colour.
- [ ] Decide: should the iMessage app follow the theme too? It cannot read the app's settings today. It would need an App Group, a capability you turn on for both the app and the iMessage extension (Xcode ▸ the target ▸ Signing & Capabilities ▸ + Capability ▸ App Groups) and that Apple registers for the app's identifier. Until then it stays beige.

## The 2.0 device pass: the Mac, iMessage, and what only a phone shows
These parts work on today's build, from Xcode; the rest of the pass waits for TestFlight.
- [ ] Part 1, the Mac (steps 1–5 and 7; step 6, signing in on the Mac, comes with TestFlight).
- [ ] Part 2, iMessage between the new phone and the old one (steps 8–12a).
- [ ] Part 4, things only a phone shows (steps 18–21): the Game Center photo, the home screen in light and dark and on an iPad, notifications, dragging while the computer thinks, the taps on check and on a win.
- [ ] Tell Claude the results, step by step. Anything that fails is fixed before going on.
- If there is time, three small looks while you're there:
  - [ ] Moves played quickly, and a check right after a move: the sounds don't cut each other off.
  - [ ] The iMessage app's Start Game! button, small and full height, with the phone in Spanish (the longest translation), and at a large text size: the words fit.
  - [ ] "Waiting for opponent" in the iMessage game, in French, Polish or Bengali: it stays inside its panel, and the text doesn't jump as the dots come and go.

## Words: What's New for 2.0, and the drafted translations
- [ ] Read the draft What's New (`scripts/metadata.json`, `whats_new`, English first) and say yes or what to change. Best read once Claude has added the game screen's line, after that work is in.
- [ ] Not a blocker: read the translations Claude drafted, marked **Needs Review** in Xcode. Open `HexChess/Resources/Localizable.xcstrings`, pick a language on the left, and read the rows marked Needs Review (a few more are in `HexChessMessages/Localizable.xcstrings` and `HexChess/Resources/InfoPlist.xcstrings`). Look hardest at the 11 new achievement names, which are puns. Type over any you want to change; right-click ▸ **Mark as Reviewed** when one is fine.

## App Store Connect: the 11 new achievements, the 2.0 versions, new screenshots
- [ ] Create the 11 new Game Center achievements: `TacticalHexcellence`, `HexclusionZone`, `UnHexcitingFinish`, `HexceptionalMorale`, `TheGreatHexcape`, `Hexplorer`, `HexpectTheUnexpected`, `Hexhausted`, `Hexathon`, `Hexperimenter`, `SeasonedHexpert`. Mark these **secret**: `UnHexcitingFinish`, `HexpectTheUnexpected`, `Hexhausted`, `SeasonedHexpert`.
- [ ] Give them their names and descriptions in all 22 languages, in Terminal: `python3 scripts/upload_metadata.py --skip-version --dry-run`. If it lists all 11 and none with a ⚠, run it again without `--dry-run`.
- [ ] Make a new version, 2.0, for iOS and one for macOS.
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
- [ ] Icons for the 11 new achievements (the ones without an icon in the table in `TO DO.md`), and new ones for the rest if you want them to match.

## Achievements: who earns Hexplorer, Hexecutioner and Hextreme Measures
- [ ] **Hexplorer** counts a tile as visited when *either* player moves onto it; starting tiles don't count until something moves onto them. Say if you want it stricter (only your own pieces): a one-line change.
- [ ] **Hexecutioner** and **Hextreme Measures** unlock when *either* side wins that way, so the CPU mating you with its king earns you Hextreme Measures. Every newer achievement goes only to the winner. Make these two match?

## A sound of its own for a draw
- [ ] A draw plays the loss sound, as it always has, which may read as "you lost". Want a neutral sound? If so, it needs a sound file.

## Country list: territories too?
- [ ] The country list has every sovereign state. 36 more codes the system knows are left out: mostly territories such as Gibraltar, Greenland, the Faroe Islands, the Falklands, French Polynesia and the US Virgin Islands. The list already has some territories (Puerto Rico, Hong Kong, Taiwan, the Cayman Islands), so this is a scope call. A few of the 36 aren't places at all (EU, UN), and two have no flag emoji (Bouvet, Heard & McDonald).
