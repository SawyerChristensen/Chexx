# Hex Chess on Android: where it stands, and what you need to set up

As of 2026-12-11, the day the port was started. Section 1 is kept up to date as the port goes on.
Nothing here is committed yet: `android/` is a new, untracked folder.

**What is left to do, in order, is `TO DO.md` beside this file.** This file says what is built, how
it was checked, and why each thing that needs you is needed.

The 2024 attempt (`~/Documents/HexChess_old`) was an empty React Native template: nothing of it is
used. This is a native Kotlin and Jetpack Compose app, ported from 2.0 file for file
(`PORTING.md`), in two modules:

- `:core`: the rules, the CPU, the formats and the server's client. Plain Kotlin on the JVM, tested
  on this Mac against the same fixtures the Swift and the server are held to.
- `:app`: the app. The board and its pieces are drawn as the iPhone draws them; the chrome round
  them is Material 3 (a navigation bar on a phone, a rail on a foldable or a tablet), in the app's
  three themes, light and dark.

The art, the sounds and every string in every language come from the iOS project at build time
(`tools/import_apple_resources.py`): nothing is copied into this folder, so an edit on the iOS
side is in the next Android build.

## 1. Where the port stands

### Built, and checked on this Mac (11 December 2026)

| What | How it was checked |
|---|---|
| **The rules** (`core/…/Core`) | Perft exact: 51; 2,586; 137,858; 7,282,418. Every legal move of 200 games from `hexchess legal`, and the 1.x games, move for move. |
| **The CPU** (`core/…/Engine`), every level, and the puzzle solver | The same node counts as `hexchess bench` at depths 1 to 8 (23,754,928 at depth 8), so the same play. Every shipped daily puzzle proved again. |
| **The formats**: saved games, game links, invite links, the Bluetooth messages | Compared with the Swift's output: 200 links, 200 save files, both `SharedGameTests` links. |
| **The server's client**: accounts, games, the socket, the queue, the leaderboard | Every recorded request and answer in `Tests/Support/Wire`; and against `npm run dev` on this Mac. |
| **The app**, on the phone emulator: the menu and its pages, a game against the CPU, pass and play, the daily puzzle, Learn, the profile, settings and the three themes, the leaderboard, Random Match's waiting sheet | By hand, offline (`tools/run-offline.sh`). After the pages were rebuilt to the iPhone's look (11 December): the menu, Single Player, Online, Join, a game to its end, Puzzles, Learn, Profile, Settings and the leaderboard, each beside its iPhone picture, in light mode and (all but Online, Join and the leaderboard) in dark. |
| **An online game from the Android app**, on the server on this Mac: host a code, a second player joins, a move each way over the socket, the opponent resigns, the rating changes, the game-over card | By hand, the second player a script. |
| **The foldable** emulator: open (a rail, the logo beside the buttons, a game, Learn as a book of two pages), half open (the board in one half, the panel in the other) | By hand. Closed, it is a phone. |
| **The release build** (R8, 9 MB) | On the phone emulator with no network: the menu, a game against the CPU, leaving and resuming it, every tab; the leaderboard says it cannot load. |

511 unit tests in all (`./gradlew :core:test :app:testDebugUnitTest`: 213 and 298): none failing;
five of `:core`'s need a local server and are skipped without one (`HEXCHESS_TEST_SERVER`).

### Built, never run for real

- **Bluetooth** (`Features/Nearby/Bluetooth*.kt`): both roles, the iPhone's service and
  characteristic, the same framing, the permission prompts. Its framing is unit-tested; no radio
  has carried it. Two things to know when you try it with two phones:
  - Android cannot put a name of the app's choosing in its advertisement, so between an iPhone
    and an Android phone it is always the iPhone that connects. Two Android phones decide by
    their service data.
  - On Android 10 and 11, scanning needs Location switched on.
- **Play Games sign-in and achievements** (`Services/PlayGamesManager.kt`, `Account+PlayGames.kt`):
  written to Play Games Services v2, with the server's `playGames` proof. Nothing can sign in
  until section 2's ids exist; until then everyone is a guest.
- **A tapped link** (`App/AppLinks.kt`): the manifest claims `/hexchess/join/…` and
  `/hexchess/game…`; `--es invite <link>` at launch stands in for the tap.
- **In-app review** (Play's), after a win and a two-day streak, as on the iPhone.
- **The daily puzzle's reminder** (`Features/Puzzles/PuzzleReminders.kt`,
  `Platform/PuzzleReminderAlarms.kt`): alarms for the week at nine, set again after a restart, an
  update or a change of time zone, asking for the notification permission when the switch is
  turned on. Its arithmetic is unit-tested; no alarm has been seen to fire.
- **The menu's music** (`Services/AudioManager.kt`, `Platform/MenuMusicPlayer.kt`): the iPhone's
  file, looped, following Settings. The emulator showed a player started; nobody has heard it.
- **App shortcuts and a notification's tap** (`Platform/AppShortcuts.kt`, `AppDelegate.kt`): the
  launcher icon's shortcuts are set when the app starts (the emulator lists them); a tap on a
  reminder opens Puzzles, and on a game's notification its game, once push sends one.
- **The menu's motion** (`Features/Menu/MenuMorph.kt`, `MenuTitle.kt`, `Features/Home/TopCornerOverlay.kt`):
  a page's buttons turn into the next page's, the title's letters blur one after another, the
  corner's icon turns into the next tab's. Seen on the emulator in a few frames of a recording;
  the timing and the feel want a phone.
- **Learn as a book** on a wide window (`Features/Learn/BookReader.kt`): two facing pages that
  slide. No page curl.
- The tablet's layout, the board's drag (taps were tried), the share sheets, the Join page's
  keyboard, most pages in dark mode, every language but English: all built from the Swift, none
  looked at.

### Not built yet

- **Push** ("your move"). `NotificationManager.deviceToken()` answers nothing yet. The Worker
  sends Android's push as it sends the iPhone's, but an Android phone is reached only through
  Google's push service (FCM), which the app must be registered with first (section 2). The
  channels, the two sounds and the Settings switch are there.
- **Google sign-in and linking** (Credential Manager), for a player who linked Google on an
  iPhone. It needs an Android OAuth client first.
- **Signing and the store**: the release build is signed with the debug key and plays on
  staging; no upload key, no Play listing.

### Small things found on the way

- Three wordings are Android's own, in every language (`app/src/main/assets/android-strings.json`,
  read before the iPhone's catalogs): Quick Settings where the iPhone says Control Center,
  "Share", and where to sign in to Play Games.
- About twenty strings of the Online, Host, Join and Bluetooth pages are in only 7 of the
  iPhone's 33 languages, so both apps show them in English elsewhere. They are the iPhone
  catalog's to fill in; Android reads them from it.
- An earned achievement's badge is a gold trophy: the iPhone's badges come from Game Center, and
  Android's will come from Play Games once the achievements exist there.
- Where the iPhone's strings say "Game Center", the app says "Play Games" by swapping the words
  in whatever language (`LPlayGames`): worth a native speaker's look later.

## 2. Needs you (your accounts)

| What | Why |
|---|---|
| **Confirm the package name** `com.owlorchard.hexchess` | It is permanent once it is on Play. It is in `app/build.gradle.kts` (`namespace` and `applicationId`) and every file's first line. |
| **Play Console: create the app**, then **Play Games Services ▸ Setup and management ▸ Configuration**: create a Play Games project for it. | Sign-in with no sign-in page (as Game Center) and the achievements. |
| In that configuration, **add two credentials**: an *Android* one (the package name and the SHA-1 of the signing key: both the upload key's and, once Play signs the app, Play's own) and a *Game server* one (a Web OAuth client). | The Android one lets the phone sign in. The game server one is what the Worker trades the phone's auth code with (`Backend/cloudflare/src/auth/playgames.ts`): its client id and secret go to the Worker as secrets, which is yours to run. |
| Put the project's id in `app/src/main/res/values/strings.xml` (`play_games_app_id`, now `0`) and the game server client's id beside it as `play_games_server_client_id`. | Until then Play Games sign-in fails quietly and everyone on Android is a guest, which works: guests play online, unrated. |
| **Create the 26 achievements** in Play Games Services (`tools/play_games_achievements.md` lists them with their points; the badges are in `~/HexChessCollection/Achievement Icons`), then paste Play's "Get resources" XML into `app/src/main/res/values/games-ids.xml`. | Play gives each achievement an id of its own; the app looks them up by resource name and skips any that is missing. |
| **Register the app with Google's push service** (FCM): in the Firebase console, in the project 1.x used, Add app ▸ Android, and download `google-services.json` into `android/app/`; in Google Cloud give the Worker's service account *Firebase Cloud Messaging API Admin* (`docs/CLOUDFLARE_PLAN.md` §2.5 and §9.4). | "Your move" notifications. The server stays the Cloudflare Worker and nothing is kept in Firebase: FCM is only the pipe to an Android phone, as Apple's push service is to an iPhone, and there is no other. The Worker's sender is a stub until then (`Backend/cloudflare/src/push/fcm.ts`), and the app registers no token. |
| **App Links**: `https://owlorchard.com/.well-known/assetlinks.json` naming `com.owlorchard.hexchess` and the signing key's SHA-256 (the OwlOrchardWebsite repository), and a Play Store link on the invite page. | A tapped invite (`/hexchess/join/CODE`) or finished game (`/hexchess/game?…`) opening the app directly, as the iPhone's associated domains do. Until then Android asks which app to open, or opens the browser. |
| **An account-deletion page** on the web | Google Play asks for one beside the in-app way (plan §8, item 6). |
| **A real Android phone, and an iPhone beside it** | Everything so far ran on this Mac's JVM and the emulator. Bluetooth between an Android phone and an iPhone has never met a radio. |

## 3. Not on Android

- **The iMessage app**, and Host ▸ iMessage. Host shares its code and link through Android's share sheet.
- **SharePlay** (FaceTime).
- **The Live Activity** on the Lock Screen. A notification could carry the board later.
- **Sign in with Apple** and the 1.x Firebase claim: there was no 1.x on Android. A player coming
  from an iPhone who linked Google can be joined to their account with Google sign-in (Credential
  Manager): not built yet.
- **The launch animation** (the king gliding into the menu): Android shows its own splash, the icon.
- **The Mac's layouts.** An iPad's are a tablet's; an iPhone Duo's are a foldable's.

## 4. Running it

```bash
cd android
source tools/env.sh                  # the JDK Android Studio ships, and the SDK
tools/check.sh --test                # compile everything, run :core's tests
./gradlew :app:installDebug          # onto a running emulator or a plugged-in phone
```

Or open the `android` folder in Android Studio and press Run. Two emulators are made for it:
`HexChess_Phone` (a Pixel 10) and `HexChess_Fold` (a Pixel 10 Pro Fold); start one with
`emulator -avd HexChess_Phone`.

A Debug build plays on **staging**, as the iPhone's does. To play on a server on this Mac
(`npm run dev` in `Backend/cloudflare`), start it with its launch arguments as extras:

```bash
adb reverse tcp:8787 tcp:8787
```

```bash
tools/run-offline.sh --es serverURL http://127.0.0.1:8787/v1 --es devPlayer alice
```

(The app could not reach the Mac at `10.0.2.2`: on 11 December its sign-in timed out there,
though the emulator's own shell reached it. `adb reverse` gives it the Mac's port at its own
address.) An iPhone simulator started with `-serverURL http://127.0.0.1:8787/v1 -devPlayer bob`
then plays the emulator.

**To look at the app without any server, use `tools/run-offline.sh`**, with nothing after it or
with `--ez uiTestingSeedLeaderboard true --ez uiTestingOnlineOpponent true`. It puts the
emulator in airplane mode, starts the app offline and checks that it is before handing back. A
bare `adb shell am start` is how a run meant to be offline ended up on staging on 11 December:
Android had restarted the app's window by itself after a reinstall, without the argument. Run
from Android Studio, a Debug build plays on staging, which is what you want when you try it
yourself.
