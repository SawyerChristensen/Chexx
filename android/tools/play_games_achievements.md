# Play Games Services: what to create, and the 26 achievements

Play Games Services stands on Android where Game Center stands on iPhone: it signs the player in
at launch and shows their achievements. Until the steps below are done the app runs as it does
for a guest: nothing here is needed to build or to play.

## 1. Play Console and Google Cloud

1. **Play Console ▸ Hex Chess ▸ Grow users ▸ Play Games Services ▸ Setup and management ▸
   Configuration.** Choose "No, my game doesn't use Google APIs", name the project Hex Chess, and
   create it. The page then shows the **Project ID**, a number of about twelve digits.
2. **Google Cloud Console**, in the cloud project Play Console linked: set up the OAuth consent
   screen (External; app name Hex Chess; support email; no extra scopes).
3. In Play Console's Configuration page, **Add credential ▸ Android**: package
   `com.owlorchard.hexchess`, and make an OAuth client of type *Android* with the SHA-1 of the key
   that signs the build. Do it twice: once with the **Play App Signing** key's SHA-1 (Play Console
   ▸ Setup ▸ App signing), for builds from the Play Store, and once with the **debug** key's
   (`keytool -list -v -keystore ~/.android/debug.keystore -storepass android`), for builds from
   Android Studio.
4. **Add credential ▸ Game server**: make an OAuth client of type *Web application*. Its
   **client ID** (it ends in `.apps.googleusercontent.com`) and **client secret** are what the
   server trades the app's sign-in code with.
5. Under **Testers**, add the Google accounts that may sign in before the Play Games project is
   published. Publish it (Play Games Services ▸ Publishing) before the app goes live.

## 2. The two strings, in the app

`android/app/src/main/res/values/strings.xml` already has the first, as a placeholder. Put step
1's Project ID in it, and add the second under it:

```xml
<!-- Step 1's Project ID. The manifest's com.google.android.gms.games.APP_ID reads it. -->
<string name="play_games_app_id" translatable="false">123456789012</string>
<!-- Step 4's web client ID. -->
<string name="play_games_server_client_id" translatable="false">123456789012-abc.apps.googleusercontent.com</string>
```

While `play_games_app_id` is the placeholder `0`, or `play_games_server_client_id` is absent, the
app never starts Play Games and everyone is a guest.

## 3. The server

The Worker trades the app's code at Google with the same web client (`src/auth/playgames.ts`):
`PLAY_GAMES_CLIENT_ID` is step 4's client ID (a variable in `wrangler.toml`, staging and
production) and `PLAY_GAMES_CLIENT_SECRET` its secret (`wrangler secret put
PLAY_GAMES_CLIENT_SECRET`, for each). Sawyer runs these; see `Backend/cloudflare/README.md`.

## 4. The achievements

**Play Games Services ▸ Setup and management ▸ Achievements ▸ Create achievement**, once for each
row. Play Games allows 1,000 points in all and wants each a multiple of 5: these come to 930, as
on Game Center (`TO DO.md`). *Hidden* ones are Game Center's secret ones. None is incremental.
Order them as below (the app's own order). Names and descriptions in the other languages are in
`HexChess/Resources/Localizable.xcstrings`, under `ach_<id>_title` and `ach_<id>_description`.

The badge art is in `~/HexChessCollection/Achievement Icons` (the PSDs, the PNGs and the script
that draws them). Play Console wants a 512 × 512 PNG for each, and draws the locked one in grey
itself.

When all are made, **Get resources** (top of the Achievements page) gives an XML of their ids.
Paste the 26 `<string name="achievement_…">` lines into a file of their own,
`android/app/src/main/res/values/play_games.xml`, renamed to the names in the last column: Play Console names each after its English title, which for most is the
same thing. The app looks an achievement's Play id up by that name
(`PlayAchievementIds`, in `Features/Achievements/AchievementID.kt`), and skips one it does not
find, so a missing or misnamed string loses only that achievement's Play Games banner: it is
still earned in the app and kept on the server.

| # | Id in the app | Name | Description | Points | State | String resource |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `hexceptional_win` | Hexceptional Win! | Win your first game | 10 | revealed | `achievement_hexceptional_win` |
| 2 | `hex_machina` | Hex Machina | Checkmate the CPU | 40 | revealed | `achievement_hex_machina` |
| 3 | `hextra_power` | Hextra Power | Promote a pawn for the first time | 15 | revealed | `achievement_hextra_power` |
| 4 | `hexceeded_hexpectations` | Hexceeded Hexpectations | Win a joined game | 40 | revealed | `achievement_hexceeded_hexpectations` |
| 5 | `friendly_hexchange` | Friendly Hexchange | Have a player join a game you created | 30 | revealed | `achievement_friendly_hexchange` |
| 6 | `hexcalibur` | Hexcalibur | Underpromote a pawn to a knight | 20 | revealed | `achievement_hexcalibur` |
| 7 | `hexecutioner` | Hexterminator | Checkmate after capturing all enemy pieces | 80 | revealed | `achievement_hexecutioner` |
| 8 | `hexpedition` | Hexpedition | Move your king to the opposing king's starting position | 40 | revealed | `achievement_hexpedition` |
| 9 | `hextreme_measures` | Hextreme Measures | Checkmate using your own king | 70 | revealed | `achievement_hextreme_measures` |
| 10 | `tactical_hexcellence` | Tactical Hexcellence | Checkmate without losing any pieces | 40 | revealed | `achievement_tactical_hexcellence` |
| 11 | `un_hexciting_finish` | Un-Hexciting Finish | Deliver a stalemate | 30 | hidden | `achievement_un_hexciting_finish` |
| 12 | `hexceptional_morale` | Hexceptional Morale | Promote 3 pawns in a single game | 40 | revealed | `achievement_hexceptional_morale` |
| 13 | `great_hexcape` | The Great Hexcape | Checkmate after being put in check 3 times | 40 | revealed | `achievement_great_hexcape` |
| 14 | `hexplorer` | Hexplorer | Visit every tile in a single game | 50 | revealed | `achievement_hexplorer` |
| 15 | `hexpect_the_unexpected` | Hexpect the Unexpected | Open by moving your king | 10 | hidden | `achievement_hexpect_the_unexpected` |
| 16 | `hexhausted` | Hexhausted | Have a game last over 100 turns | 30 | hidden | `achievement_hexhausted` |
| 17 | `hexathon` | Hexathon | Win 26 games | 50 | revealed | `achievement_hexathon` |
| 18 | `hexperimenter` | Hexperimenter | Win with 10 different openings | 50 | revealed | `achievement_hexperimenter` |
| 19 | `hexcuse_me` | Hexcuse Me | Capture a pawn en passant | 10 | revealed | `achievement_hexcuse_me` |
| 20 | `hexcommunicated` | Hexcommunicated | Capture all three of your opponent's bishops | 25 | revealed | `achievement_hexcommunicated` |
| 21 | `hexodus` | Hexodus | Move every one of your pieces off its starting tile in a single game | 30 | revealed | `achievement_hexodus` |
| 22 | `hexistential_crisis` | Hexistential Crisis | Play a game down to the two kings alone | 10 | hidden | `achievement_hexistential_crisis` |
| 23 | `close_hexcounters` | Close Hexcounters | Win a game over Bluetooth | 15 | revealed | `achievement_close_hexcounters` |
| 24 | `sixth_sense` | Sixth Sense | Solve the daily puzzle six days in a row | 25 | revealed | `achievement_sixth_sense` |
| 25 | `hextraordinary` | Hextraordinary | Win 100 games | 60 | revealed | `achievement_hextraordinary` |
| 26 | `seasoned_hexpert` | Seasoned Hexpert | Complete all other achievements | 70 | hidden | `achievement_seasoned_hexpert` |

Three have a name in Play Console unlike their id, and the app also takes Play Console's own
name for them: `achievement_hexterminator` (Hexterminator), `achievement_the_great_hexcape` (The
Great Hexcape) and `achievement_unhexciting_finish` or `achievement_un_hexciting_finish`
(Un-Hexciting Finish).
