# Hex Chess on Android — To Do

`[ ]` not started · `[~]` in progress · `[x]` done
🤖 = Claude writes it · 👤 = only Sawyer can do it (an account, a deploy, a real phone)

Everything left for the Android app, in the order it is worth doing. What is already built and
how it was checked is in `WHATS-MISSING.md`; how the Swift becomes Kotlin is in `PORTING.md`.
None of this holds 2.0 for iPhone up.

The server is the one the iPhone plays on: the Cloudflare Worker in `Backend/cloudflare`. Android
adds no second server and keeps nothing in Firebase.

---

## Which iPhone this matches

**Android matches the iPhone app as of commit `6da5fb8`** (11 December 2026, 21:58, branch
`menu-polish`, "Game-over card: fades out over the board at View Board"), **plus the uncommitted
iPhone changes that were in the working folder that evening**, listed below.

Whoever brings Android up to a newer iPhone commit moves that line, and only then: it is how
Sawyer sees what the iPhone has that Android does not yet. To see what the iPhone has gained
since, from the top of the repository:

    git log --oneline 6da5fb8..HEAD -- HexChess HexChessKit Backend/cloudflare/src Tests/Support
    git diff --stat 6da5fb8 -- HexChess HexChessKit     # uncommitted work included

A change to the rules, the CPU, the formats or what is sent to the server goes into
`android/core`, with its test; a view's goes into the Kotlin file of the same name. The iMessage
app (`HexChessMessages/`), the Live Activity, the Mac and anything behind `#if os(macOS)` have no
Android side. Then `tools/check.sh --test`, and move the commit above.

The port was written from the working folder, not from a commit, so these iPhone changes, not
yet committed at 22:10 on 11 December, are already counted (once they are committed, the line
above moves to that commit without more work, unless they changed again first):

| iPhone file (uncommitted on 11 Dec) | What changed | On Android |
| --- | --- | --- |
| `Design/MenuBackground`, `MenuButtonLabel`, `MenuPicker`, `Features/Game/GameOverCard` | Dark mode: the page the system's own background, a raised grey for cards and the buttons on them, an outlined button's words white, the picker's track | Yes, with Android's dark grey page where the iPhone's is black |
| `Features/Home/HomeTab` | Learn's tab icon | Yes |
| `Features/Learn/RulesPage` | Softer white for a long read in dark mode | Yes |
| `Features/Menu/MenuRating` | The Elo line in the accent | Yes |
| `Features/Online/LeaderboardRow` | The rows' grey in dark mode | Yes |
| `HexChessKit/UI/Board/PromotionPicker` | The promotion question as a card, bare pieces | Yes |
| `Features/Game/GameShare`, `Features/Online/Elo`, `Tests/App/GameReplayTests` | Swift-only (an import, actor isolation) | Nothing to do |
| `HexChessMessages/*` | The iMessage app's buttons and card | No Android side |

The three commits after `3df3485` (the game-over card: the flag on the player's picture and
`Country.split`, the flag's place, the card's fade at View Board) are in, the last having no
Android side: there the card is a window of its own.

Also in, ahead of the commit above: wins on a player's several devices add up
(`AchievementManager.tally`, 29 December 2026), but for the iMessage app's, which Android has none of.

Found on the way, in the iPhone's own files: about twenty strings of the Online, Host, Join and
Bluetooth pages are in only 7 of the 33 languages (`HexChess/Resources/Localizable.xcstrings`).
Android reads the same catalogs, so it shows them in English too until the iPhone's are filled in.

---

## 0. The iPhone's look
Sawyer, on the first screenshots (11 December 2026): the corner and tab bar icons were far too
small, and the app's own hexagon-ended buttons were missing. The Swift is now the specification
for the look too (`PORTING.md` §4). Every page was rebuilt from it that evening and put beside
its iPhone picture on the emulator, light and dark, and on the foldable open and half open. What
is left of it:
- [ ] 👤 Look at it and say what is still off. Start it with `tools/run-offline.sh`.
- [ ] 👤 Every icon is now one of Google's Material icons, at the large sizes (11 December 2026:
      the first restyle had drawn them by hand to look like Apple's, which Apple's licence does
      not allow off its own devices). Material has no crown, so the Play tab is a game
      controller, and the winner on the game-over card and first place on the leaderboard have a
      cup. Say if you would rather have a crown of the app's own drawing, or the app's king, in
      any of those three places.
- [ ] 🤖 The serif is the phone's own (Noto Serif), which has no semibold: words are bold and
      about 6% wider than the iPhone's New York. A nearer face would have to ship in the app.
- [ ] 🤖 An earned achievement shows a gold trophy until Play Games is set up (section 3): the
      iPhone gets each badge from Game Center, and Android will from Play Games.
- [ ] 🤖 The leaderboard, opened from a game's corner or on a tablet; the Random Match sheet; a
      nearby game's pages: rebuilt, not yet looked at on the emulator.

## 1. Decide, and try it
- [ ] 👤 Say whether the package name `com.owlorchard.hexchess` is right. It is for good once the
      app is on Play.
- [ ] 👤 Try it on this Mac: open the `android` folder in Android Studio, pick the
      `HexChess_Phone` emulator at the top and press Run. That build plays on staging, as a
      TestFlight build does. `HexChess_Fold` is the foldable. (Claude starts it only with
      `tools/run-offline.sh`, which reaches no server.)
- [ ] 👤 Tell Claude what looks wrong or unlike the iPhone.

## 2. A real phone
Everything so far ran on emulators. A phone needs no Play Console: plug it in with USB debugging
on and press Run.
- [ ] 👤 A game against the CPU, the daily puzzle, and the board's drag, on an Android phone.
- [ ] 👤 An online game between the Android phone and an iPhone (both on staging): a private game
      by code, and Random Match.
- [ ] 👤 A game over Bluetooth between the Android phone and an iPhone: Online ▸ Join ▸ Bluetooth
      on both. This has never met a radio. On Android 10 and 11, Location must be switched on.
- [ ] 👤 Bluetooth between two Android phones, if you can borrow a second.
- [ ] 🤖 Fix what those turn up.

## 3. Play Games: sign-in and achievements
Play Games stands where Game Center does. Until this is done everyone on Android is a guest, who
can play online, unrated. `tools/play_games_achievements.md` has every step and all 26
achievements.
- [ ] 👤 Play Console: create the app (Hex Chess, `com.owlorchard.hexchess`).
- [ ] 👤 Play Games Services ▸ Setup and management ▸ Configuration: create the project, then two
      credentials, an *Android* one and a *Game server* one.
- [ ] 👤 Give Claude the project's id and the game server credential's client id.
- [ ] 🤖 Put them in the app (`play_games_app_id`, `play_games_server_client_id`).
- [ ] 👤 Give the Worker the game server credential's id and secret
      (`PLAY_GAMES_CLIENT_ID`, `PLAY_GAMES_CLIENT_SECRET`), on staging first.
- [ ] 👤 Create the 26 achievements in Play Games Services, and give Claude the page's
      "Get resources" XML.
- [ ] 🤖 Put the achievements' ids in the app (`games-ids.xml`).
- [ ] 👤 On a phone signed in to Play Games: the app signs in by itself, the profile shows your
      name, and an achievement you earn shows in Play Games.

## 4. "Your move" notifications
The Worker sends these itself, as it sends the iPhone's. An iPhone is reached through Apple's
push service; an Android phone can only be reached through Google's, which Google calls Firebase
Cloud Messaging. It is a pipe and nothing else: no account, game or setting goes into Firebase
(`docs/CLOUDFLARE_PLAN.md` §2.5 chose this, and keeps the old Firebase project for it alone).
Without it Android has no notifications while the app is closed, and everything else works.
- [ ] 👤 Register the Android app with Google's push service: in the Firebase console, in the
      project 1.x used, Add app ▸ Android ▸ `com.owlorchard.hexchess`, and download
      `google-services.json` into `android/app/`.
- [ ] 👤 Google Cloud: give the Worker's service account the role *Firebase Cloud Messaging API
      Admin* (plan §9.4).
- [ ] 🤖 The app: ask Google for the phone's push token and send it to the Worker; a tap on a
      notification opens its game.
- [ ] 🤖 The Worker: write the sender (`Backend/cloudflare/src/push/fcm.ts` is a stub).
- [ ] 👤 Deploy the Worker to staging, then try it with two phones.
- [ ] 👤 The daily puzzle's reminder is written (set on the phone itself, at nine each morning,
      needing none of the above) and has never fired: turn it on in Settings on a phone and see
      that it comes, and that a tap on it opens the Puzzles tab.

## 5. Still to write in the app
- [ ] 🤖 Google sign-in, for a player who linked Google on an iPhone and wants that account here.
      It needs an Android OAuth client from Google Cloud first (👤).
- [ ] 👤 The app says "Play Games" wherever the iPhone's words say "Game Center", in every
      language, by swapping the two words. Say if you want a native speaker's look at it.
- [ ] 👤 Three wordings are Android's own, in all 34 languages (`app/src/main/assets/android-strings.json`:
      "Turn it on in Quick Settings", "Share", where to sign in to Play Games). Claude wrote
      them; a native speaker's look would not hurt.
- [ ] 👤 On a phone: the menu's music (it starts, stops in a game if the iPhone's does, and
      follows Settings), the launcher icon's shortcuts (press and hold the icon), and how the
      menu's buttons turn into the next page's. All are written; the emulator showed the
      shortcuts registered, a player started, and the turn in a few frames.

## 6. Look over what is built and unseen
- [ ] 🤖 The Fern and Navy themes on every page (Honey was looked at, light and dark).
- [ ] 🤖 A tablet emulator, and the foldable closed and on every page (open and half open were
      looked at: the menu, a game, Learn as a book).
- [ ] 🤖 A few languages with long words and one read right to left.
- [ ] 🤖 The share sheets, the Join page's keyboard, a tapped invite link, a tapped game link.
- [ ] 🤖 TalkBack: every button named, the board's tiles read out.
- [ ] 🤖 UI tests of the main paths, as the iPhone has.

## 7. Onto Google Play
- [ ] 🤖 The release build is shrunk (9 MB, from 75) and was tried on the emulator with no
      network: a game, a saved game resumed, every tab. Still to do: point it at production once
      2.0 is live there (`HEXCHESS_SERVER_URL` in `app/build.gradle.kts`), and sign it with the
      upload key in place of the debug key it is signed with now.
- [ ] 👤 An upload key, and Play App Signing switched on. Give Claude the two SHA-256 fingerprints.
- [ ] 🤖 👤 Links that open the app: a file on owlorchard.com naming the app and those
      fingerprints (the OwlOrchardWebsite repository), and a Google Play button on the invite page.
- [ ] 🤖 👤 A web page where a player can delete their account. Google Play asks for one beside
      the app's own Delete Account. Claude writes it on the Worker; you deploy.
- [ ] 🤖 The store listing: screenshots for a phone and a tablet, the feature graphic, and the
      words in each language, from the App Store's.
- [ ] 👤 Play Console's forms: Data safety, content rating, target audience.
- [ ] 👤 Internal testing with a few friends, then production.

---

## Standing rule
A change to the iPhone app's rules, CPU, saved formats or what it says to the server is made in
`android/core` too, or an Android phone and an iPhone stop playing each other (`CLAUDE.md`,
*Android*).

On an emulator the app is started with `tools/run-offline.sh`, never a bare `am start`: on 11
December 2026 Android restarted the app's window by itself after a reinstall, without the offline
argument, and for nine minutes that build was on staging as a guest (it signed in and read the
leaderboard; nothing was played there). The script puts the emulator in airplane mode, starts the
app offline and checks the app's own log line before handing back; the app now starts itself over
if the argument arrives late.
