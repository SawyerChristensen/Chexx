# Hex Chess online on Cloudflare

A plan, written 2026-12-04, for putting Hex Chess 2.0's online play, accounts and leaderboard on
Cloudflare instead of Firebase (project `hexchess-2ca93`), on the pattern of Pocket Poker's server
(`~/Documents/PocketPoker/server`, `docs/online-play.md`). **Nothing here is built or deployed.**
Sawyer decided on 2026-12-04 that 2.0 is built on it from the start (section 11). Section 12 lists
what is left to decide; everything else uses the defaults unless he says otherwise.

Cloudflare's prices and limits below come from Cloudflare's own docs, read on 2026-12-04. Every
claim about the app names the file it comes from.

---

## 0. In short

- **2.0 is built on this server from the start** (Sawyer's decision, 2026-12-04). No 2.0 build
  plays on Firestore. The road to 2.0 now runs through the phases in section 11: 2.0's TestFlight
  builds play on a staging server, and on launch day the import runs, production is deployed and
  2.0 goes on the App Store.
- **What:** a Worker of its own, `hexchess-online`, at `hexchess.owlorchard.com`, in the Cloudflare
  account Pocket Poker already uses. One Durable Object per game, and one for Random Match.
  Players, sign-ins and the leaderboard live in D1. Photos live in R2. iPhone push goes straight
  to APNs; Android push goes through FCM.
- **Accounts:** everyone has one. A new player is a Game Center player (Play Games on Android) or a
  guest, whose way in is a secret kept on the device. Apple and Google only bring 1.x players back
  to their accounts. The server checks every one of these itself. When two accounts turn out to
  be one person, the server keeps the older one and adds the other's achievements, wins and flag: the
  rules the uncommitted Firebase code in `Account+GameCenter.swift` follows. That Firebase code
  does not ship; section 3.6 says what replaces it. The screens stay as they are.
- **The server is the referee.** It knows the rules (a TypeScript port of Core's Gliński), so it
  decides who won and works out both ratings with 1.x's formula. No app writes a rating again.
- **1.x players keep everything:** rating, achievements and flag. A bulk import on launch day puts
  every signed-in 1.x player on the leaderboard, and until D6 ends a nightly sync keeps the ones
  still on 1.x up to date there. A claim on first launch of 2.0, using the 1.x Firebase sign-in
  still on the phone, joins them to it. Every player keeps their id.
- **1.x against 2.0: a clean split, with no notice** (decided). 1.x players keep playing each other
  on Firestore until D6 ends; they cannot play 2.0 players. Few players are still on 1.x.
- **Firebase afterwards:** Firestore stays until D6 ends, then refuses new games. 2.0 links only
  FirebaseAuth, for the claim, and drops it 12 months after launch. The project stays, for FCM
  only (Android push).
- **Timing:** about five weeks from the start of the server work to 2.0 on the App Store, roughly
  three weeks later than 2.0 on Firebase would have been (section 11.2).
- **Cost:** today's scale cannot be read from the repository. The Cloudflare account already pays
  $5 a month for Pocket Poker. At a guessed 100 games a day, Hex Chess adds nothing. At 100 times
  that, it adds about $15 to $80 a month (section 10).

---

## 1. What Firebase does today

| Job | Where | Moves to |
| --- | --- | --- |
| Sign-in: anonymous guests, Game Center, Google, Apple, email | `HexChess/Services/FirebaseAccountBackend.swift`, `Account.swift`, `Account+GameCenter.swift` | The Worker checks each proof itself (section 3) |
| The player's document, `users/{uid}`: name, flag, rating, achievements, photo, push tokens | `Backend/firestore.rules:28-50`, `Account.loadFromServer`, `AchievementManager.swift` | D1, `players` |
| Games, `games/{code}`, written byte for byte as 1.x writes them | `HexChess/Features/Online/FirestoreServer.swift`, `OnlineGameDocument.swift` | `GameObject`, one per game |
| Random Match: `matchmakingQueue` and the `matchPlayers` function | `Backend/functions/index.js` (not deployed yet) | `MatchmakingObject` |
| "Your move" pushes: the `sendMoveNotification` function, through FCM | `Backend/functions/index.js`, `HexChess/App/AppDelegate.swift` | The `GameObject`, straight to APNs (FCM for Android) |
| Ratings: each app works out its own and writes it | `Elo.swift`, `OnlineMatch.finish`, `OnlineServer.setElo` | The `GameObject` |
| The leaderboard: the top 100 by `eloScore` | `FirestoreServer.leaderboard`, `OnlineLobby.swift` | One D1 query |
| Photos: base64 JPEGs inside the player's document (`avatar`, `gameCenterPhotoBase64`) | `Account.setAvatar`, `Account.setGameCenterPhoto` | R2 |

This is 1.x, and today's uncommitted build. 2.0 uses none of it but FirebaseAuth, for the 1.x
claim (section 6.2).

**Weak spots today that the move fixes:**

1. Any app can write any rating. The rules say so themselves (`Backend/firestore.rules:35-39`).
2. A player has one `fcmToken` and one `deviceToken`. A second device overwrites the first
   (`Account.syncTurnNotifications`).
3. The opponent's moves are played on trust (`Game.playing(trusting:)`), because 1.x allows a few
   moves 2.0 does not. Nothing on the server checks a move.
4. Opening the leaderboard downloads up to 100 photos inside the documents
   (`LeaderboardEntry.avatar`, `OnlineServer.swift:96`).
5. Tapping a turn notification does nothing: `AppDelegate.swift` has no
   `UNUserNotificationCenterDelegate`, and the `gameId` in the push goes unread.
6. Sign in with Apple's tokens are not revoked when an account is deleted
   (`Account.deleteAccount`; nothing in the app calls Firebase's `revokeToken`). Apple asks for
   that.

**Not part of this move, but worth a separate small change:** the app links Crashlytics, Analytics,
Dynamic Links and GoogleSignInSwift but never imports them (`HexChess.xcodeproj/project.pbxproj`).
Dynamic Links shut down in August 2025. A linked Analytics collects data by itself, which the App
Privacy answers must declare. (Done: GoogleSignInSwift, the last of them, came out on 10 December
2026; it also made the Mac build warn.)

---

## 2. Architecture

### 2.1 One Worker of its own

**`hexchess-online`, at `https://hexchess.owlorchard.com/v1/`**, in the same Cloudflare account as
Pocket Poker, but not in Pocket Poker's Worker. Its code goes in this repository, in
`Backend/cloudflare/` next to `Backend/functions/`, so its tests can read `Tests/Support/Fixtures`.

Why not share `pocketpoker-online`:

- **A deploy drops every socket** (Pocket Poker's `docs/online-play.md` §15). A Hex Chess fix would
  drop every poker table, and the other way round.
- **Renaming or removing a Durable Object class deletes its storage** (same section). One Worker
  means one list of classes that two apps can break.
- Separate secrets, logs, rollbacks and bills. Each app can be read and fixed alone.

The code that both need is **copied** from Pocket Poker, not shared: `src/auth/gamecenter.ts`,
`session.ts`, `guest.ts`, `der.ts`, `src/push/apns.ts`, `src/avatar/avatar.ts`. That is about six
files that rarely change. If they start changing in both places, make them a small package then.

The domain works like Pocket Poker's: a `custom_domain = true` route in `wrangler.toml` (Pocket
Poker's `server/wrangler.toml:10-13` does this for `poker.owlorchard.com`). `wrangler deploy`
creates the DNS record and the certificate. There is nothing to click in the dashboard.

### 2.2 Durable Objects

| Object | One per | Holds | Why an object |
| --- | --- | --- | --- |
| `GameObject` | game code (`idFromName(code)`) | both seats (player, side, rating at the start), the moves, the result, both players' open sockets | Moves for one game must be applied one at a time and checked against the rules. Hibernating sockets cost nothing while both players think. |
| `MatchmakingObject` | the whole app (`idFromName("queue")`) | who is waiting, with their rating and when they came | Pairing must see everyone waiting at once. One object handles about 1,000 requests a second, far more than Random Match will see. |

**No player object.** A player is a row in D1. A player object would help only to put one player's
writes in order, and D1's transactions already do that for the few writes a player makes.

**`GameObject`, in more detail:**

- SQLite storage: a `game` row and a `moves` table, one row a move.
- Sockets use the hibernation API, tagged with the player's id, so the object can tell whether the
  opponent is connected. Keep-alive pings get an automatic answer
  (`setWebSocketAutoResponse`, as Pocket Poker does), so they never wake the object.
- One alarm, set only when it needs to move (Pocket Poker learned that every alarm write is a
  billed row, §15): a game nobody joins goes after 7 days; a finished game after 7 days, so the
  slower device still sees the end and the rating change; a game nobody has moved in for 90 days
  goes unrated. 1.x's two-step delete (`readyToDelete`, then a delete, in `OnlineMatch.finalize`)
  is no longer needed.
- At the end it writes the result and both ratings to D1 in one batch, which D1 runs as a
  transaction. The batch is keyed by the game's own id, so a retry can never count a game twice.

**`MatchmakingObject`:** the app opens a socket to it. It pairs the two who have waited longest, as
`matchPlayers` does (`Backend/functions/index.js`), with the first to come playing Black. It creates
the game in a `GameObject`, sends both players `{t:"matched", code}` and closes. Closing the socket
leaves the queue. Rating-band matching can come later, inside this one object. Whoever finds nobody
there is told what to expect (since 29 December 2026): how many players opened 2.0 in the last day
(`accounts/today.ts`; null under ten), and how long a search usually takes (`games/outlook.ts`),
which it works out from the last hundred searches it keeps, those given up counted; null when it
cannot tell.

### 2.3 D1 for players and the leaderboard

One database, `hexchess`. D1, not Durable Object storage and not KV, because:

- The leaderboard ranks every player. In D1 that is one indexed query reading 100 rows. Spread
  over per-player objects it cannot be done; in one big object it is D1 by another name.
- KV is eventually consistent and cannot sort.
- D1 has Time Travel: on Workers Paid, the database can be put back to any minute in the last 30
  days. That matters after an import or a bad deploy.
- A database holds up to 10 GB on Workers Paid. A player row is well under 1 KB.

A sketch of the tables (the real ones get written in phase C1, as numbered migrations):

```sql
CREATE TABLE players (
  id TEXT PRIMARY KEY,              -- a 1.x player's Firebase uid; new players get an id of the same shape
  name TEXT,
  country TEXT NOT NULL DEFAULT '',
  elo INTEGER,                      -- NULL: no rating (guests)
  photo_url TEXT,                   -- the Google account's picture, kept as a link
  avatar TEXT,                      -- the version of the photo in R2, or NULL
  achievements TEXT NOT NULL DEFAULT '{}',   -- JSON: the same map and progress the users document holds
  created INTEGER NOT NULL,
  seen INTEGER NOT NULL,
  claimed INTEGER NOT NULL DEFAULT 0          -- 1 once the player has opened 2.0
);
CREATE INDEX players_by_elo ON players(elo DESC) WHERE elo IS NOT NULL;

CREATE TABLE identities (           -- the ways into an account
  kind TEXT NOT NULL,               -- gamecenter | playgames | google | apple | device | firebase
  subject TEXT NOT NULL,            -- teamPlayerID, Play Games id, Google or Apple `sub`, hash of the device secret, Firebase uid
  player TEXT NOT NULL REFERENCES players(id),
  PRIMARY KEY (kind, subject)
);

CREATE TABLE devices (              -- one row a device, not one token a player
  token TEXT PRIMARY KEY,
  player TEXT NOT NULL,
  kind TEXT NOT NULL,               -- apns | fcm
  sandbox INTEGER NOT NULL,         -- 1 for a build run from Xcode
  turns INTEGER NOT NULL            -- Settings ▸ Online Turn Notification
);

CREATE TABLE results (
  game TEXT PRIMARY KEY,            -- the game's own id (the code is reused once a game is gone)
  black TEXT, white TEXT, outcome TEXT,
  black_before INTEGER, white_before INTEGER, black_after INTEGER, white_after INTEGER,
  ended INTEGER NOT NULL
);
```

The leaderboard's answer is kept for 30 seconds in the Workers cache, so a crowd opening it costs
one query.

### 2.4 Photos in R2

One bucket, `hexchess-avatars`. A photo is stored at `<player>/<version>.jpg`, where the version is
the first 16 hex characters of its SHA-256 (Pocket Poker's rule, `src/avatar/avatar.ts`, copied with
its checks: a JPEG, at most 64 KB). It is served at `/v1/avatars/<player>/<version>` as
`immutable`. The leaderboard sends only the version, and the app's `ImageCache` keeps each photo on
disk by its URL.

Why R2 rather than Pocket Poker's avatar object: a photo is a file read by many and written rarely.
R2 includes 10 GB and 10 million reads a month, and nothing is billed for downloads. Either works;
R2 is the plainer fit. This is decision C12.

### 2.5 Push

- **iPhone and iPad: APNs straight from the Worker.** Copy Pocket Poker's `src/push/apns.ts` (an
  ES256 provider token, remade every 50 minutes). The topic is `SawyerChristensen.Chexx`. Both apps
  are team `4X76DT8A23` (Pocket Poker's `wrangler.toml`; this project's `DEVELOPMENT_TEAM`). Hex
  Chess gets a key of its own, limited to its topic, so that revoking or losing either app's key
  leaves the other's notifications alone (decided 2026-12-05). Section 9.4 says how.
- **Sandbox or production, per device.** `HexChess.entitlements` says
  `aps-environment development`; the App Store export makes it production. A build run from Xcode
  gets sandbox tokens, so the app sends `sandbox: true` from a Debug build, and the server picks
  the APNs host to match.
- **Android: FCM HTTP v1.** The Worker signs a short Google service-account token (RS256, with
  WebCrypto) and sends through FCM. That needs a Firebase project, so `hexchess-2ca93` stays, for
  this alone. FCM costs nothing.
- **When:** to a player with no open socket to the game, whose device row has `turns = 1`, when
  the opponent moves ("<name> made a move. It's your turn!", as `sendMoveNotification` words it, or
  "… The game is over." for the move that ends it), resigns ("<name> resigned. You won!"), offers a
  draw ("<name> offers a draw.") or accepts theirs ("<name> accepted your draw offer."); never for
  a draw declined, which leaves nothing waiting on the one who offered. Title "Hex Chess". The words
  are keys in the app's string catalog (`loc-key`, the name in `loc-args`), so each phone shows its
  own language; an opponent without a name is "Your opponent". The payload carries the game code,
  and 2.0 opens the game when the notification is tapped. A game's notifications share one
  collapse id, so the newest replaces the last (built 2026-12-06: resignations, draws and the
  last move had none before).
- **The Mac** has no push today (`HexChessMac.entitlements` has no `aps-environment`). That does
  not change.
- **The Live Activity** is updated by the app while it runs, and by the server while it sleeps
  (built 2026-12-09: a locked phone kept "Waiting on Sam…" after Sam moved). The app asks
  ActivityKit for a push token and sends it, with the name the activity shows the opponent by,
  to `PUT /v1/games/<code>/live-activity`; the game's object keeps it, and after each move,
  resignation or agreed draw sends the other player's activity the game as it now stands
  (`apns-push-type: liveactivity`, on the bundle id's `.push-type.liveactivity` topic), and at
  the end the result, then forgets it (`src/push/live.ts`). The state is the app's `LiveGame` as
  JSON, which ActivityKit decodes with a plain `JSONDecoder`: its date is seconds since 2001.

### 2.6 Rate limits and logs

The rate-limit binding, as in Pocket Poker: sign-ins per IP address, writes per player, game
creation and joins per player. It is approximate and counted per Cloudflare location, which is right
for stopping floods. The strict limits sit in the `GameObject` itself: one move per turn, and only
the player whose turn it is. Logs and Workers Analytics Engine are on, as in Pocket Poker.

A `wrangler.toml` sketch:

```toml
name = "hexchess-online"
main = "src/index.ts"
compatibility_date = "2026-12-01"
routes = [{ pattern = "hexchess.owlorchard.com", custom_domain = true }]

[observability]
enabled = true

[[d1_databases]]
binding = "DB"
database_name = "hexchess"
database_id = "<printed by wrangler d1 create>"

[[r2_buckets]]
binding = "AVATARS"
bucket_name = "hexchess-avatars"

[[durable_objects.bindings]]
name = "GAME"
class_name = "GameObject"

[[durable_objects.bindings]]
name = "QUEUE"
class_name = "MatchmakingObject"

[[migrations]]
tag = "v1"
new_sqlite_classes = ["GameObject", "MatchmakingObject"]

[vars]
BUNDLE_ID = "SawyerChristensen.Chexx"
TEAM_ID = "4X76DT8A23"
FIREBASE_PROJECT = "hexchess-2ca93"
MINIMUM_CLIENT = "2.0"

[triggers]
crons = ["17 4 * * *"]   # nightly: removes guests nobody has used for 180 days, and, until D6
                         # ends, brings 1.x players who have not updated up to date (section 6.3)

# Secrets, set with `wrangler secret put`, never in this file:
# SESSION_SECRET, APNS_KEY, GOOGLE_SERVICE_KEY
```

---

## 3. Identity

### 3.1 Everyone has an account

Pocket Poker started with "Game Center is the account" and changed on 2026-09-30 to "everyone has
an account; Game Center only adds to it", because players without Game Center were turned away
(its `docs/online-play.md` §2). Hex Chess 2.0 already works that way: a player without Game Center
is a guest who can play online, without a rating (`Account+GameCenter.swift`, *Game Center
accounts* in `HEXCHESS_2.0_PLAN.md` §11). The server keeps it.

An account is a `players` row. Its **identities** are the ways in. The server checks each one:

| Way in | What the app sends | What the Worker checks |
| --- | --- | --- |
| **Game Center** | `teamPlayerID`, and from `fetchItems(forIdentityVerificationSignature:)` the key URL, signature, salt and timestamp | Pocket Poker's `gamecenter.ts`, copied: RSA-SHA256 over teamPlayerID, bundle id, timestamp and salt; the certificate must come from an `https` `*.apple.com` address; 10 minutes of clock skew; the certificate kept 6 hours |
| **Play Games** (Android) | a server auth code, from `requestServerSideAccess` | The Worker trades the code at Google's token endpoint for an access token, using the game server's OAuth client, then asks Play Games for the player id. If the request includes the `openid` scope, the answer carries a Google ID token too. **To be checked when Android starts** against Google's *Server-side access to Google Play Games Services* page. |
| **Sign in with Apple** (1.x players coming back) | the identity token and the raw nonce | RS256 against Apple's published keys; issuer `https://appleid.apple.com`; audience `SawyerChristensen.Chexx`; the token's nonce is the SHA-256 of the raw nonce (as `Account` already makes it) |
| **Google** (1.x players coming back, and *Link Google Account*) | the ID token from Google Sign-In | RS256 against Google's keys; issuer `accounts.google.com`; audience the iOS client id in `Info.plist` (`GIDClientID`), and the Android client id later |
| **This device** | a random 32-byte secret kept in the keychain | Pocket Poker's `guest.ts`: the server stores only a hash |
| **The old Firebase sign-in** (handover only) | a Firebase ID token | RS256 against Google's `securetoken` keys; issuer `https://securetoken.google.com/hexchess-2ca93`; audience `hexchess-2ca93` (Firebase's *Verify ID Tokens* page) |

What Firebase holds decides what the import can match:

- 1.x signed players in as guests, or with Google, Apple or email, never with Game Center
  (`AuthViewModel.swift` at tag `v1-final`).
- An Apple `sub` is the same for every app of a team, and it is what Firebase stores as the
  `apple.com` id. A Google `sub` is the same for every client, and it is Firebase's `google.com`
  id. So a 1.x player who signs in to 2.0 with Apple or Google, or links Google, lands on their old
  account. (To be checked on Sawyer's own account in phase C4's rehearsal.)
- Firebase holds no players' Game Center ids, only those of the few accounts that ran a test build
  of the uncommitted Firebase code after Game Center sign-in was turned on (2026-12-04). So a Game
  Center player is joined to their 1.x account by the claim on first launch (section 6.2), on any
  device where 1.x is still signed in, or by linking Google.

### 3.2 Sessions

Pocket Poker's `session.ts`, copied: a token is `base64url(claims).base64url(HMAC)`, it lasts 12
hours, and the server keeps no list. Every request carries it as `Authorization: Bearer …`.

When a token runs out, the app gets a new one with no screen. Every account on a device holds that
device's secret as one of its identities, so the device secret is always enough. Game Center also
proves itself again at every launch, as `adoptGameCenter` already runs whenever GameKit
authenticates (`AppComposition.swift`). That is how the server notices a different Game Center
player on the same phone.

### 3.3 Guests

A guest is an account whose only way in is the device secret. A guest plays online and has no
rating, as today (`OnlineMatch.changeRating` skips a guest's own rating). When a guest
signs in with Apple or Google, the device moves to that account and the guest's row goes:
"guests keep nothing" (`FirebaseAccountBackend.signIn(with:)`). Guest rows nobody has used for 180
days are removed by the nightly cron.

**Games against a guest are unrated for both players.** Today a signed-in player's rating does move
against a guest: `OnlineMatch.changeRating` skips only the guest's own rating, and `OnlineLobby`
seats a guest at 1000, "as a new player". That lets anyone feed their rating with a throwaway
guest. This is decision C10.

### 3.4 Two accounts for one person

The server does in one D1 transaction what the uncommitted `Account+GameCenter.moveToGameCenter()`
does in several Firebase calls and a second Firebase app. That Firebase code does not ship
(section 3.6); its rules do:

| When the device proves Game Center player P, and… | Then |
| --- | --- |
| no account holds P | P is added to this device's account. Apple and email sign-in come off it; Google stays, for Android. |
| this device's account holds P | nothing changes |
| this device's account holds another Game Center player | the device switches to P's account (or a new one), and this account's achievements leave the device |
| another account holds P, and this one is a guest | the device switches to P's account; the guest goes |
| another account holds P, and it is older than this one and has a profile | the device switches to it; this account's earnings go into it; this account is deleted |
| another account holds P otherwise | P moves to this account; the other's earnings come into this one; the other is deleted |

In short, one player's two accounts become the older one. "Earnings" are as
`earnings` (`src/accounts/model.ts`) defines them: every achievement either account has, the wins
of both (every device's tally added up, and of the wins from before there were tallies the larger
count; §4.1), the union of `winningOpenings`, and the other's flag if the kept account has none.
**A rating is never merged:** the kept account keeps its own.

The same rules apply when the player links Google and that Google account already has a Hex Chess
account: the two are one person, and the older account is kept (decision C15).

The answer tells the app what happened (`linked`, `switched`, `merged`, `new`), so `Account` can
show it.

**A Game Center player and a Play Games player as one person.** The bridge is Google, as 2.0
intends (the Profile tab's *Link Google Account* button, "Google stays for Android"):

1. On the iPhone, the player links Google. The account now has a `google` identity.
2. On Android, Play Games sign-in asks for the `openid` scope, so the server learns the Google
   `sub` behind the Play Games player.
3. That `sub` is already on the iPhone account, so the Play Games player is added to it.

If both already have accounts by then, the table's rules apply, with "older and has a profile"
deciding which one is kept. A player who never links Google keeps two accounts, one on each kind
of phone. That is how it is today too.

### 3.5 Deleting an account

`DELETE /v1/me` removes the player, their identities, devices and photo. Their past results keep
the opponent's side and lose their name. For an account with Apple sign-in, the server also
revokes the Apple token, as Apple requires. That needs the authorization code at sign-in and a
Sign in with Apple key. Today this is missing (weak spot 6).

In the app, Delete Account is offered to a 1.x account that has not moved to Game Center
(`ProfileDetails.swift`, `LegacyAccountButtons`); a Game Center account has none. Apple asks apps
that make accounts to let players delete them in the app (App Review guideline 5.1.1(v)), and 2.0
makes a server account for every Game Center player. **Decided (2026-12-04): a Game Center account
gets no button.** In Sawyer's words: "i dont do it in pocket poker and apple hasnt said anything".
`DELETE /v1/me` stays, for the 1.x account's button.

### 3.6 What replaces the Firebase Game Center code

The Game Center accounts built on 2026-12-04 run on Firebase, and none of that code is committed.
It does not ship. The rules it follows do, on the Worker:

| Firebase code (uncommitted) | On the Worker |
| --- | --- |
| `Account+GameCenter.swift`: `moveToGameCenter`, `keepsTheirs`, `earnings` | `POST /v1/session` with the Game Center proof. The server applies 3.4's table in one transaction and answers what happened. What stays in `Account+GameCenter` is the app's half: send the proof, adopt the answer, take the name from the Game Center alias, remember `gameCenterPlayerID`, put the Game Center photo up. |
| `FirebaseAccountBackend`'s `linkGameCenter`, `signInWithGameCenter` and `deleteGameCenterAccount`, and the second Firebase app (`sideApp`) they use | the same one request. The phone never signs in to a second account. |
| `FirebaseAccountBackend.linkGoogle`, and `AccountError.googleAccountInUse` | `POST /v1/me/identities` with a Google proof. A Google account that already has a Hex Chess account is the same person, so 3.4's rules merge the two instead of showing an error (decision C15). |
| `GameCenterAccountTests` (11 cases, with `Tests/App/FakeAccountBackend.swift`) | the same 11 cases as server tests of the merge, and a short app test against a fake of the narrower `AccountBackend` (section 7.2) |

The rules that carry over:

- One player's two accounts become the older one. An account with no profile never counts as the
  older: it has nothing to keep.
- Achievements are the union of both accounts', and so is `winningOpenings`. `totalWins` is every
  device's tally added up, with the larger of the two counts of wins that are in no tally.
- The flag comes from the other account if the kept one has none.
- The rating is the kept account's own. Ratings are never merged.
- Apple and email sign-in come off an account that gets Game Center. Google stays, for Android.
- A guest has no rating. A guest that becomes a Game Center player keeps its account; a guest that
  meets an account the player already has gives way to it.

**The screens stay as they are:** the guest's profile, which asks them to sign in to Game Center
and keeps Apple and Google folded under *Signed in before 2.0?* for 1.x players
(`HexChess/Features/Profile/GuestProfile.swift`, `SignInForm.swift`); the Game Center profile with
*Link Google Account*, and Sign Out and Delete Account for a 1.x account not yet on Game Center
(`ProfileDetails.swift`); and the leaderboard's photos and flags
(`HexChess/Features/Online/LeaderboardPodium.swift`, `LeaderboardRow.swift`). Only what sits behind
them changes. Since 2.0 makes no new accounts with Apple or Google, the server refuses an Apple or
Google sign-in that no account holds (`noAccount`); linking Google to the account signed in is
always allowed.

---

## 4. The wire

JSON over HTTPS and one socket per open game. Base `https://hexchess.owlorchard.com/v1`. Every
request after sign-in carries `Authorization: Bearer <token>`, and every request carries
`X-HexChess-Client: <platform>/<version> (<build>)`.

### 4.1 Requests

| Request | Does | Answers |
| --- | --- | --- |
| `GET /v1/health` | no sign-in needed; checks D1 and one object | `ok` |
| `GET /v1/status` | no sign-in needed | `{minimum: "2.0", message?}` |
| `POST /v1/session` `{proof, device: {secret}, legacy?: {firebaseIdToken}}` | signs in with one identity from section 3.1; `legacy` claims a 1.x account (section 6.2) | `{token, expires, player, happened, legacy?}`; `legacy` is `"claimed"`, `"none"` or `"later"` |
| `GET /v1/me` | | name, flag, rating, achievements, progress, photo version, identities |
| `PATCH /v1/me` `{name?, country?}` | | the same |
| `POST /v1/me/identities` `{proof}` | links Google, Apple or Game Center to this account | `{player, happened}` |
| `PUT /v1/me/avatar` (a JPEG) | | `{version}` |
| `POST /v1/me/achievements` `{unlocked: [...], progress: {totalWins, winningOpenings}, tally?: {id, wins}}` | the server keeps the union and the larger counts, and adds up the devices' tallies (all a device has won since 2.1, never only what is new), so sending twice is harmless. 2.0 sends no tally | `{achievements, progress}`, the progress with `tallies` once there are any |
| `PUT /v1/me/devices/<token>` `{kind, sandbox, turns}` | Settings ▸ Online Turn Notification | |
| `DELETE /v1/me/devices/<token>` | | |
| `DELETE /v1/me` | deletes the account | |
| `GET /v1/players/<id>` | the opponent, as `PlayerProfile` shows them | name, flag, photo, rating |
| `GET /v1/leaderboard?limit=100` | | the rows, and the player's own rank and rating |
| `GET /v1/avatars/<id>/<version>` | | the JPEG, `immutable` |
| `POST /v1/games` | creates a game; **the server picks the code** (6 capital letters, as `OnlineLobby.newCode()`) and seats the maker as Black | the game |
| `GET /v1/games/<code>` | | the game, or 404 |
| `POST /v1/games/<code>/join` | takes the White seat; for the player's own game it is a resume | the game; 404 no such game; 409 full |
| `POST /v1/games/<code>/moves` `{ply, move}` | the app sends every move this way, in order, and tries again while the server cannot be reached | the game; 409 `{refused: {ply, reason}}` |
| `POST /v1/games/<code>/end` `{ply, outcome}` | the end the app saw (`"checkmate white"`, `"stalemate black"`, `"repetition"`, `"quietMoveLimit"`); shadow mode compares it (section 5) | `{ok}` |
| `POST /v1/games/<code>/resign` `{}` | gives the game up, whoever is to move: the other player wins by `resignation`, rated as any win. The app never reports this end itself (`…/end`); it waits for the server's `over`. Again is harmless. | the game; 409 `{error: "refused", ply: null, reason}` (`notPlaying`: nobody has joined, or it is over) |
| `POST /v1/games/<code>/draw` `{action}` | `"offer"` asks the other player for a draw; `"accept"` agrees to theirs, and the game is over by `agreement`, a half each; `"decline"` turns it down. An offer stands until the other player answers it or moves, and offering while theirs stands accepts it. After offering, a player waits until two more moves have been made before offering again (`tooSoon`). | the game; 409 as above (`noOffer`, `tooSoon`, `notPlaying`) |
| `DELETE /v1/games/<code>` | leaves a game nobody joined (`OnlineMatch.leave`) | |
| `GET /v1/games/<code>/socket` | the game's socket (frames below) | |
| `GET /v1/queue/socket` | Random Match; closing it leaves the queue | `{t:"waiting", players, wait}` unless someone is there at once, then `{t:"matched", code}` |

### 4.2 Game frames

| From the app | |
| --- | --- |
| `{t:"move", ply, move}` | `ply` counts from 0. A repeated move with the same `ply` is ignored, so a retry is harmless. The iPhone app sends its moves by `POST …/moves` instead, which answers each. |
| `{t:"resign"}`, `{t:"draw", action}` | as `POST …/resign` and `POST …/draw`, which the iPhone app uses |
| `{t:"ping"}` | every 25 seconds; the server answers `{t:"pong"}` without waking the game. The app reconnects when nothing comes back within 10. |

| From the server | |
| --- | --- |
| `{t:"game", game}` | the whole game, first thing after connecting |
| `{t:"joined", seat, black}` | the second player sat down: White's seat, and Black's with its rating as the game began |
| `{t:"move", ply, move}` | a move by either player |
| `{t:"over", outcome, rated, ratings}` | the end; `rated` false for a game that does not count (a guest, the day's limit for the pair, a dispute), and `ratings`, each side's `{before, after}`, when it does. In shadow mode a second `over` with `rated: false` can follow, when an app's end report disagrees: the change is taken back. |
| `{t:"draw", by}` | a draw is on offer from `by` (`"white"` or `"black"`), or with `by: null` no longer is: it was declined, or the other player moved. An offer accepted is an `over`. |
| `{t:"refused", ply, reason}` | the move was not played (not your turn, illegal); with `ply: null`, a resignation or a draw offer was not taken |

**A game**, as `GET /v1/games/<code>` and the `game` frame give it: `code`, `status` (`waiting`,
`playing`, `over`), `black` and `white` seats (`{id, name, country, avatar, rating}`, `rating`
null for a guest), `moves`, `toMove`, `random` (made by Random Match, whose players' photos are not
shown), `drawOffer` (the side whose offer of a draw stands, or null), `end` (`{kind, winner, ply}`;
`kind` is how the board ended it, or `resignation`, `agreement`, `abandoned` or `disputed`),
`rated`, `ratings`. `Tests/Support/Wire` has an example of
every request, answer and frame, recorded from the server; the app's `WireTests` and the server's
`wire.test.ts` both check them.

**A game's notification** (APNs): `{aps: {alert: {title, body, "loc-key", "loc-args"}, sound,
"thread-id": "game-<code>"}, gameId: "<code>"}`, for a move, the move that ends the game, a
resignation, a draw offered and a draw accepted (§2.5; `Tests/Support/Wire/pushes.json` has each).
A tap opens that game.

A **move** is two whole numbers, as `hexPgn` writes it (`HexChessKit/Formats/HexPgnV1.swift`: the
from and to cells, with a promotion folded into the second). The app keeps using `OnlineMoves`,
and the server's tests replay `Tests/Support/Fixtures/v1-games.json` (200 games) without
translating.

### 4.3 Versions, and old apps that fail politely

- Anything new is added: new fields, new frame types, new requests. Both sides ignore what they
  don't know. That needs no new version.
- A change that would break an old app goes under `/v2/`, beside `/v1/`, for six months.
- When the server will no longer serve an app version, it answers any request with HTTP 426 and
  `{error: "updateRequired"}`. The app shows "Update Hex Chess to play online" with a button to
  the App Store, and everything offline keeps working. `GET /v1/status` says the same before the
  app tries anything.
- When the server cannot be reached, the app says "Online play isn't available right now. Try
  again later." It never shows an error code.

---

## 5. How far the server trusts the apps

| | Trust the apps (as now) | Port the rules to TypeScript | Compile Swift's Core to WebAssembly |
| --- | --- | --- | --- |
| Who decides the result | the apps say it | the server | the server |
| Illegal moves | played | refused | refused |
| Work | none | about 1,700 lines of Core (`wc -l HexChessKit/Core`), Gliński only at first, as online plays only Gliński (`OnlineMatch.variant`) | a toolchain step: this Mac has no WebAssembly SDK (`swift sdk list` shows only Android) |
| Risk | ratings can be faked (weak spot 1) | the port disagrees with Swift somewhere | the build breaks with a Swift update; harder to debug in a Worker |
| Tests | | perft, the 200 games, fuzzing against Swift | the same tests, run in the Worker |

**At the least, the server works out every rating.** Even that needs to know who won. If the apps
say who won, the server can only accept matching reports and leave the rest unrated, which is
fragile.

**Recommendation: port the rules to TypeScript** (decision C5). Core imports nothing, not even
Foundation, so it ports line by line. The port is checked by:

1. **Perft:** 51, 2,586, 137,858 and 7,282,418 positions at depths 1 to 4, the numbers
   `PerftTests` pins.
2. **The 200 recorded games** (`v1-games.json`): each move replayed, and the final board, status
   and side to move compared.
3. **Fuzzing against Swift:** a new `hexchess` command (`HexChessKit/CommandLine`) prints random
   positions with every legal move. The TypeScript port must list the same moves.
4. **Shadow mode for the first two weeks:** the server checks every move and records every time it
   disagrees, but still plays the move. Each app also reports the end it saw. A game where the
   server and an app disagree is left unrated. After two clean weeks, the server starts refusing.

Since 1.x never plays on the new server (section 6.5), the server has no need to allow 1.x's extra
moves. The app can go on playing whatever a mode hands it on trust (`GameController.askOpponent`):
the server never sends a move it has not checked.

WebAssembly is worth half a day's try first, because one copy of the rules would be better than two.
If Core builds with Embedded Swift, comes out small, and passes the same perft inside a Worker, use
it. If any of that fails, port.

### 5.1 Ratings that match 1.x

The formula is `Elo.swift`: start at 1000, K = 32, expected score
`1 / (1 + 10^((opponent - rating) / 400))`, new rating `rating + 32 × (score - expected)`, rounded.
The scores are the variant's (`variant.score`): 1 for a win, 0.75 for stalemating the opponent,
0.5 for a draw, 0.25 for being stalemated, 0 for a loss. Both changes use the ratings in the seats
when the game started, as today.

```ts
export const START = 1000;
const K = 32;

// Swift's .rounded() rounds halves away from zero; Math.round rounds them up.
const rounded = (x: number) => Math.sign(x) * Math.round(Math.abs(x));

export function rating(own: number, opponent: number, score: number): number {
  const expected = 1 / (1 + Math.pow(10, (opponent - own) / 400));
  return rounded(own + K * (score - expected));
}
```

The test runs all 210 recorded 1.x results in `Tests/Support/Fixtures/v1-elo.json`, the same file
`OnlineTests.testRatingsChangeAs1xChangedThem` uses. `Math.pow` and Swift's `pow` can differ in the
last bit, which matters only within a hair of a half. So a Swift test also writes 10,000 random
cases to a fixture, and the TypeScript test must match every one.

One change from 1.x: the server **adds the change** to the player's current rating, rather than
writing the new rating over it. For a player with one game at a time, the result is exactly the
same. For a player in two games at once, 1.x lets the second result overwrite the first. Adding
both changes is correct.

Imported ratings come over as they are, so the scale continues.

---

## 6. Bringing 1.x players over

**Both a bulk import and a claim on first launch.** The import puts every signed-in 1.x player on
the leaderboard on launch day, whether or not they ever update. The claim joins a player to their
account when they first open 2.0, and brings anything they earned on 1.x after the import. Every
1.x player keeps their rating, achievements and flag.

### 6.1 The bulk import

1. A service account reads Firebase (section 9.4, *Google Cloud*).
2. An export script (`npm run export`) reads every Firebase sign-in (Identity Toolkit's
   `accounts:batchGet`) and every `users` document. It writes one file, never committed (it holds
   names, emails and photos; `import/` is git-ignored), with each player's uid, name, flag, rating,
   achievements and progress, photo, when they joined, and their Apple and Google ids.
3. An import script (`npm run import`) turns that file into D1 rows and R2 photos, through
   `wrangler`: the photos first, then one `.sql` file. Every statement carries its own guard, so it
   is safe to run twice, and `--dry-run` says what it would do. It is rehearsed against a local
   database first (phase C4), where the counts are checked: players, rated players, and the top 100
   the same as Firestore's. On launch day it runs against production, just before 2.0 is released.
   The commands are in `Backend/cloudflare/README.md`, *Bringing 1.x players over*.
4. **Every player keeps their Firebase uid as their player id** (C13). Nothing that remembers an
   id has to change.
5. Guests (anonymous Firebase users) are not imported. They have no document and keep nothing.
   Nor is a `users` document with no sign-in (an account deleted in 1.x left it behind), or a
   sign-in with no document (it never played online).
6. Email-and-password players come over with their email but no password: Firebase's password
   hashes cannot be checked on a Worker. They are joined by the claim.
   1.x named them after their email address, which 2.0's leaderboard would show to strangers, so a
   name that is an address keeps only the part before the @ (decided 2026-12-05; 5 of the 61
   players in the rehearsal export).
7. A `gc.apple.com` id is imported only if it starts `T:` (a `teamPlayerID`, which is what 2.0
   uses). Only test accounts have one (section 3.1).

### 6.2 The claim on first launch

2.0 links FirebaseAuth, and only that, for this. A 1.x player who updates is still signed in to
Firebase on that device, because an update keeps the keychain. On first launch:

1. If Firebase has a signed-in, non-guest user on this device, the app asks it for an ID token.
2. The app signs in to the server with its device secret, Game Center if there is one, and the
   Firebase token as `legacy`.
3. The Worker checks the token. If the uid was imported, this device joins that account. If not
   (the player signed up after the import, or the server is staging, which imports nobody), the
   Worker reads `users/{uid}` from Firestore right then and imports it. Nothing 2.0 has seen vouches
   for that rating, so one above 1200 comes in at 1000 and is held, as the sync holds (6.3).
4. Either way, it takes `users/{uid}` as it is now (one read), so a rating or an achievement earned
   on 1.x after the import comes along; a rise of more than 200 is held, as in 6.3.
5. The account is marked `claimed`. From then on Firestore is ignored for that player.
6. The session's answer says `legacy: "claimed"`, or `"none"` (no `users` document: nothing in 1.x
   to bring), and the app signs out of Firebase. If Firestore could not be read just then, it says
   `"later"`: the device signs in all the same, and the app keeps the Firebase sign-in and sends it
   again at the next launch.

**Any first sign-in claims.** Steps 4 and 5 also run when a player reaches an imported account
that is not yet `claimed` any other way: Apple or Google on a new device, or linking Google from
the Profile tab. Otherwise the nightly sync would keep writing 1.x's rating over the one 2.0 now
keeps.

Then the Game Center rules of section 3.4 run as usual: a 1.x account that gets Game Center keeps
its id and everything with it.

**On a device that never had 1.x** there is no Firebase sign-in. A 1.x player who signed in with
Apple or Google and does the same in 2.0 (or links Google from the Profile tab) lands on their
account. One with only Game Center there gets a new account; their 1.x account joins it, by 3.4's
rules, the day they open 2.0 on a device where 1.x was signed in.

### 6.3 The leaderboard, from launch day until Firestore closes

Every rated 1.x player is on it from the start, with their rating as of the import.

**A nightly sync keeps the 1.x players who have not updated current** (Sawyer asked for it on
2026-12-05, so the old leaderboard is not lost). It is one more step in the Worker's nightly cron
(the `crons` in section 2.6's `wrangler.toml`), and it reuses the claim's own Firestore read
(section 6.2, steps 3 and 4):

1. The Worker reads the whole `users` collection through Firestore's REST API, with the service
   account (section 9.4).
2. For each player not yet `claimed`, it takes the rating, achievements, flag, name and photo from
   Firestore, as the claim would. A `users` document with no row (someone who joined 1.x after the
   import) is imported the same way.
3. A `claimed` player is skipped: 2.0 owns their rating from the claim on (section 6.2, step 5).
4. 1.x apps write their own ratings (weak spot 1), so a rating that rose more than 200 in one night
   is held back and logged, for Sawyer to let through or not. A win is worth at most 32, so 200 is
   seven straight wins against stronger players in a day: rare for a real player, easy for a
   faked one.

As built (C4, `src/legacy/sync.ts`): it reads 300 documents a page, and the sign-ins of the uids
it hasn't seen, so a document whose sign-in is gone or a guest is skipped as the import skips it. A
rating new to 2.0 is held against 1000. A held rating waits in `players.held_elo`, kept current,
until Sawyer lets it through with one D1 query, or the player's rating falls back within reach
(`Backend/cloudflare/README.md`, *The nightly sync*). Each run adds a line to a `legacy_runs`
table, and the sync does nothing until the launch-day import has added its line there, so a
production Worker deployed before launch day brings nobody over early. `LEGACY_SYNC` in
`wrangler.toml` turns it on: `"true"` in production, `"false"` in staging. If Google fails mid-way,
it stops, keeps what it did, and tries again the next night.

So a 1.x player's rating reaches 2.0's leaderboard a day late at most, and on updating the claim
brings the very latest. The sync costs one Firestore read per 1.x player a night (Firestore's free
reads are 50,000 a day) and stops when D6 ends (section 6.6). It never writes to Firestore, so
1.x's leaderboard keeps each 2.0 player's rating from the day they updated. Copying 2.0's ratings
back was not asked for, and would mean a Worker writing ratings into Firestore.

### 6.4 1.x games in progress at launch

1.x keeps one online game per player (`LastOnlineGame`; `OnlineLobby.create` deletes the last code
before making a new one). At launch some of those are half played.

- **Let them go (the default, decision C6).** They stay on Firestore, where two 1.x players can
  still finish them. 2.0 does not know the code, and says once: "Your last online game was played
  on the old version and can't be continued here. Your rating and achievements came with you."
- **Or finish them on Firestore inside 2.0.** That puts `FirestoreServer` and the Firestore SDK
  back into 2.0, behind a second `OnlineServer`, for a handful of games. Not recommended.

### 6.5 1.x against 2.0: a clean split (decided)

What a 1.x player sees:

- Games with other 1.x players work as before, until D6 ends.
- Typing a 2.0 player's code: the game is not on Firestore, so 1.x shows the alert
  **"Error / Failed to join the game."** (1.x's `MainMenuView.swift:674`, tag `v1-final`).
- Random Match searches for ever, as it always has: the `matchPlayers` function was never deployed,
  and nothing needs it now.
- 1.x's leaderboard shows the players on Firestore, with each updated player's rating from the day
  they updated.
- On updating, everything comes with them (section 6.2).
- When D6 ends, Firestore's rules refuse new games. 1.x then shows **"Error / Failed to create a
  game."** (`MainMenuView.swift:660`) and "Failed to join the game." (line 674).

There is no notice that online play is moving (decided): 1.x cannot be sent one, and no 2.0 build
ever plays on Firestore. There is no bridge either: a Cloud Function copying moves both ways was
weighed and turned down, as two servers deciding one game's ratings, for a few months.

What was done in Firebase on 2026-12-04 (Game Center sign-in turned on in the console, and the
rules deployed) is harmless for 1.x: the rules only let a player write more fields of their own
document, and 1.x never signs in with Game Center.

### 6.6 What happens to the Firebase project

| When | What | How |
| --- | --- | --- |
| 2.0 ships | Firestore keeps serving 1.x players among themselves. The functions stay undeployed; nothing needs them. | nothing to do |
| D6 ends (six months after 2.0) | Firestore refuses new games, moves and rating writes; the nightly sync (6.3) runs once more, then is turned off | Claude writes the rules; Sawyer runs `firebase deploy --only firestore:rules`; the next day `LEGACY_SYNC = "false"` in `wrangler.toml` and `npm run deploy` |
| 12 months after 2.0 | the Firebase sign-ins and `users` go; the next version drops FirebaseAuth from the app | Firebase console ▸ Firestore ▸ delete the collections; Authentication ▸ delete the users |
| for good | the project stays, for FCM (Android's push) and the Android app's `google-services.json` | nothing |

Before anything is deleted, one last export goes into the import's archive, and D1's Time Travel
covers the 30 days after.

---

## 7. App changes

### 7.1 Two new implementations, the same seams

`AppComposition` stays the one place that chooses (`HexChess/App/AppComposition.swift`). As built
in phase C3:

```swift
if let local = AppEnvironment.localServerURL {    // Debug, -serverURL: `npm run dev` on the Mac
    api = HexChessAPI(base: local, secret: AppEnvironment.isOffline ? .inMemory() : .keychain)
    backend = WorkerAccountBackend(api: api, legacy: NoLegacySession())
} else if AppEnvironment.isOffline {             // UI tests, and the unit tests' host
    backend = AppEnvironment.offlineAccountBackend()
    server = InMemoryServer().session { /* who this device is */ }
} else {
    FirebaseApp.configure()                       // only for the 1.x claim (section 6.2)
    api = HexChessAPI(base: AppEnvironment.serverURL)
    backend = WorkerAccountBackend(api: api, legacy: FirebaseLegacySession())
}
server = WorkerServer(api: api)                   // wherever there is an api
```

- **`HexChessAPI`** (`HexChess/Services/`): the HTTP and socket client, on `URLSession`'s `async`
  methods and `URLSessionWebSocketTask.receive()`. Nothing calls back on another thread, so the
  Swift 6 rule about SDK callbacks is met without hops. It is built once, here. No singleton.
- **`AppEnvironment.serverURL`** comes from the build setting `HEXCHESS_SERVER_URL`, through
  `Info.plist`: staging, `https://hexchess-staging.owlorchard.com/v1`, for Debug and Release alike
  until launch day, so TestFlight plays on staging (section 9.2). Phase C6 sets Release's to
  `https://hexchess.owlorchard.com/v1` (section 9.4). A Debug build launched with
  `-serverURL http://127.0.0.1:8787/v1` talks to `npm run dev` instead, under `-uiTesting` too,
  where only an address on the Mac is taken; `-devPlayer <name>` then signs it in as a made-up
  player in place of Game Center (`DEV_AUTH`). That is how two simulators play each other. UI
  tests never pass it, and under `-uiTesting` without it nothing reaches a network.
- **The session.** `HexChessAPI` signs in with the device's secret (a keychain item, made at first
  launch) and keeps the token in memory; a 401 signs in again once and retries. A 426 is
  `ServerError.updateRequired` and anything unreachable or 5xx `ServerError.unreachable`, each
  with the words of section 4.3.
- **`FirebaseLegacySession`** is the only code that touches Firebase in 2.0: it hands over the ID
  token and signs out. CLAUDE.md's rule becomes "Only `FirebaseLegacySession` touches Firebase;
  only `HexChessAPI` reaches the server."

### 7.2 `AccountBackend` gets narrower

Today's protocol is shaped like Firebase: `document(of:)`, `updateDocument` with dotted keys,
`removeFields`, `linkGameCenter() -> GameCenterLink`, `deleteGameCenterAccount()`
(`AccountBackend.swift`). On the new server those become:

```swift
@MainActor
protocol AccountBackend: AnyObject {
    var player: ServerPlayer? { get }
    func signIn(_ proof: SignInProof) async throws -> SignInResult   // device, Game Center, Apple, Google, dev
    func link(_ proof: SignInProof) async throws -> SignInResult
    func refresh() async throws -> ServerPlayer                     // GET /v1/me
    func update(name: String?, country: String?) async throws
    func setAvatar(_ jpeg: Data) async throws
    func report(_ achievements: AchievementReport) async throws
    func setDevice(_ token: String, turnNotifications: Bool) async throws
    func signOut() async throws                                     // the device becomes a new guest
    func deleteAccount() async throws
}
```

Built so in phase C3. `WorkerAccountBackend` sends the 1.x Firebase ID token with each sign-in
while one is on the device, and signs out of Firebase when the server answers `"claimed"` or
`"none"`, keeping it after `"later"` to send again at the next launch. Signing out forgets the
device's secret, so the next sign-in is a new guest's.

`Account+GameCenter` shrinks to "send the Game Center proof, adopt the answer". The merge rules
move to the server, and `GameCenterAccountTests`' eleven cases move with them, as server tests.
A short app test checks that the app sends the proof and shows what the server answered.
`FakeAccountBackend` (`Tests/App/`) becomes a fake of the narrower protocol.

### 7.3 `OnlineServer` changes a little

| Today (`OnlineServer.swift`) | With the Worker |
| --- | --- |
| `create(_:code:) -> Bool`, the app picks the code | `create() -> OnlineGame`, the server picks |
| `join(_:as:)` with a seat | `join(_:)`; the server knows who is asking |
| `send(_ moves:to:)`, every move so far | `send(_ move:ply:to:)` |
| `markReadyToDelete`, `delete` | `leave(_:)` only; the server tidies up |
| `watch(_:onChange:)` | the same shape, fed by the socket, with the end and the ratings in it |
| `enterQueue`, `watchQueue`, `leaveQueue` | `findMatch() async throws -> String`; cancelling the task leaves the queue |
| `setElo(_:of:)` | gone: the server works out ratings |
| `profile`, `elo`, `leaderboard` | the same |

`InMemoryServer` follows the same protocol, and now works out ratings itself, with `Elo.swift`,
as the real server does. It is one server for many devices: each asks through its own
`InMemorySession` (`server.session { who is asking }`), as the real server knows the asker from
the session. It referees as the real server does (the side to move, in order, legal), counts
nothing against a guest, three rated games a day per pair, and takes end reports as shadow mode
does. `OnlineTests` keeps playing whole games between two devices through it.
`OnlineGameDocument` and `FirestoreServer` left the app in phase C3, and with them `OnlineTests`'
games against a simulated 1.x. `WorkerServer` hears a game over its socket (`GameSocket`: it
reconnects with a growing pause, pings every 25 seconds, and fetches the game when a frame does
not fit), and sends its moves and the end it saw by HTTP, one after another (`OnlineMatch`'s
outbox, which tries again while the server cannot be reached).

### 7.4 Settings ▸ Online Turn Notification

The same switch (`HexChess/Features/Home/SettingsView.swift`), and the same fallback when
notifications are refused. `syncTurnNotifications` sends `PUT /v1/me/devices/<APNs token>` with
`turns` on or off, instead of writing `fcmToken`. Each device has its own row, so two phones both
get the push. The FCM part of `AppDelegate` (`MessagingDelegate`) goes; the APNs token already
reaches `Account.setDeviceToken`. New: a `UNUserNotificationCenterDelegate` that opens the game
when a game's notification is tapped. Built in C3: `AppDelegate` reads `gameId`
(`GameNotification`), sets `QuickActionManager.pendingGame`, and the Play tab opens Online, whose
page opens the game (`OnlineLobby.open`). A Debug build registers its token as `sandbox`, since
only APNs' sandbox knows a token from Xcode.

### 7.5 When the Firebase SDK goes

| Version | Links |
| --- | --- |
| today's build | as now |
| 2.0 | FirebaseCore and FirebaseAuth only, for the 1.x claim. FirebaseFirestore, FirebaseMessaging, Crashlytics, Analytics and Dynamic Links come out. GoogleSignIn stays; `googleCredential()` reads the client id from `Info.plist` (`GIDClientID`) instead of `FirebaseApp`'s options. |
| about 12 months after 2.0 | no Firebase at all; `GoogleService-Info.plist` goes |

A 1.x player who first updates after FirebaseAuth has gone is still found by Apple or Google, but
not by the claim.

### 7.6 Tests stay offline

- Unit and UI tests use `InMemoryServer` and an offline account backend, chosen by
  `AppEnvironment.isOffline`, as now. Nothing in a test builds `HexChessAPI` with a real address.
- **The wire has fixtures both sides read:** example requests and frames in
  `Tests/Support/Wire/`. The app's tests decode them; the server's tests check they are what it
  sends. If either side drifts, a test fails.
- The iMessage app and the widget use no server and do not change.

---

## 8. Android

Hex Chess for Android was started on 2026-12-11, in `android/`: a native Kotlin and Compose port
of 2.0, file for file (`android/PORTING.md` says how, `android/WHATS-MISSING.md` what is left and
what Sawyer must set up). The 2024 attempt (`~/Documents/HexChess_old`) was an empty React Native
template and nothing of it is used. Pocket Poker's Android app is the model: guest sign-in with
the secret in a backed-up preferences file, the iOS project's art, sounds and strings read at
build time, the rules and the server's client in a plain-JVM module tested on the Mac against the
same fixtures as the Swift.

What it needs from this server, all of which the plan above already has:

1. **Guest sign-in** with a device secret, as Pocket Poker's.
2. **Play Games sign-in** (section 3.1), so a player is somebody with no sign-in page, as Game
   Center does on the iPhone.
3. **Google sign-in** (Credential Manager gives the same kind of ID token), to join an iPhone
   account that linked Google.
4. Games, sockets, Random Match, the leaderboard, profiles, photos: the same requests as the
   iPhone.
5. **FCM** registration: `PUT /v1/me/devices/<token>` with `kind: "fcm"`.
6. **Deleting the account** in the app and on a web page: Google Play asks for both. The Worker
   serves a small page for it.

Nothing on the server is Android-only beyond the Play Games proof and FCM sending. The package name
is permanent once published: the port uses `com.owlorchard.hexchess` (Pocket Poker's is
`app.pocketpoker`), which Sawyer confirms or changes before the first upload to Play
(`android/WHATS-MISSING.md`).

---

## 9. Testing without production

### 9.1 The Worker on the Mac

- **Pure logic with plain vitest:** the rules port, perft, the 200 games, Elo against both
  fixtures, the merge rules, every token check (signed with test keys made in the test). As in
  Pocket Poker, this logic takes its clock as an argument and lives apart from the thin Durable
  Object shells.
- **The Worker itself with `@cloudflare/vitest-pool-workers`:** real Durable Objects and a local D1
  with the migrations applied. `runDurableObjectAlarm` runs an alarm on demand;
  `evictDurableObject` checks a game survives hibernation; sockets are opened through `SELF.fetch`.
- **`wrangler dev`** runs the whole server on the Mac, with D1 and R2 kept locally. `DEV_AUTH`,
  set only in `.dev.vars`, allows a made-up sign-in (`{kind: "dev", name: "alice"}`), as Pocket
  Poker's `src/index.ts` does. A test checks `wrangler.toml` never sets it.
- **Two simulators** play a whole game against `wrangler dev`, launched with `-serverURL`.
- **Push:** `GET /v1/dev/pushes` lists what would have been sent; `xcrun simctl push` checks how
  the app handles one. Simulators on iOS 27.2 never get an APNs token (Pocket Poker §11), so a
  real push needs a phone.
- **The import** runs against a made-up export (fixtures), then against Sawyer's real export into
  the local D1 only, where the counts are compared.

No test, script or simulator run reaches the real Firebase project or the real Worker. Claude never
runs `wrangler deploy`, `wrangler secret`, `wrangler d1 … --remote` or `firebase` commands.

### 9.2 A staging server first

`[env.staging]` in `wrangler.toml` makes a second Worker, `hexchess-online-staging`, at
`hexchess-staging.owlorchard.com`, with its own database and bucket. 2.0's TestFlight builds and
builds run from Xcode talk to staging (a build setting picks the address). The App Store build
talks to production. Staging imports nobody: a 1.x player who tries a TestFlight build is brought
over by the claim alone, which reads their Firestore document (section 6.2). Decision C11.

A claim on staging does not sign the phone out of Firebase (`ServerLegacySession`): the phone
moves to production later and has to claim its account there too. Staging is sent the sign-in once,
and only production's `"claimed"` or `"none"` ends it.

To develop against a full leaderboard, the 1.x players can be put on staging by hand, with the
launch-day commands and `--env staging --remote`. Production is untouched and gets its own export on
launch day. Staging's sync stays off, so their ratings stay as of the export. Done 2026-12-08, with
61 players.

Since launch staging's leaderboard is production's own (Sawyer, December 2026): it reads
production's players and photos through `LIVE_DB` and `LIVE_AVATARS`, and never writes to them. All
else on staging stays its own, so C11's clean leaderboard holds.

### 9.3 Checks only Sawyer can do (phase C5)

With two phones on the 2.0 TestFlight build, one of them signed in to Game Center. They play on
staging. Parts 3, 5 and 6 of the 2.0 device pass (`HEXCHESS_2.0_PLAN.md` §11) cover the same
ground step by step; this is the short list.

1. First launch on the phone that had 1.x: the Profile tab shows the same name, flag, rating,
   achievements and photo as before. No sign-in page appeared.
2. Create a game on one phone, join it on the other by its code, play to checkmate. Both see the
   end and both ratings change. The leaderboard shows the new ratings.
3. During a game, leave Hex Chess on one phone while the other moves: a notification arrives.
   Tap it: the game opens. The same when the other offers a draw or resigns.
4. Random Match on both phones at once: they find each other.
5. Turn on aeroplane mode mid-game, move, turn it off: the move goes through once.
6. Settings ▸ Online Turn Notification off: no more notifications. On again: they come back.
7. On the Mac: sign in, open the leaderboard, play a move in the game from step 2.
8. On a phone signed in to a 1.x account that has not moved to Game Center: Profile tab ▸ Delete
   Account. It is gone from the leaderboard.

### 9.4 Putting it live (Sawyer, phase C5 and C6)

**Apple Developer: the push key.**

Hex Chess gets a key of its own (decided 2026-12-05), so that revoking or losing one app's key
never stops the other's notifications.

1. developer.apple.com ▸ Account ▸ Certificates, Identifiers & Profiles ▸ **Keys** ▸ **+**.
2. Name it "Hex Chess push" ▸ tick **Apple Push Notifications service (APNs)** ▸ Configure ▸
   Environment **Sandbox & Production** (TestFlight and the App Store use production, builds from
   Xcode sandbox) ▸ Key Restriction **Topic Specific**, and pick `SawyerChristensen.Chexx` ▸ Save
   ▸ Continue ▸ Register ▸ **Download**. It downloads only once. Keep the `.p8` file somewhere
   safe; staging and production both need it. Note the Key ID.
3. If Apple won't let you tick APNs, the account is at its limit of push keys. Then use Pocket
   Poker's key (`922G6ZL352`) instead, if its setting isn't limited to Pocket Poker and you still
   have its `.p8` file.
4. Tell Claude the Key ID. It goes in `wrangler.toml` as `APNS_KEY_ID`, for staging and production;
   without it the server sends no notifications at all, and says nothing about it. (Done
   2026-12-05: Key ID `527UTVYU3Z`, its `.p8` kept in `~/HexChessCollection`.)

**Google Cloud: a service account for the handover, the import and Android's push.**

1. console.cloud.google.com, with the project **hexchess-2ca93** picked at the top.
2. IAM & Admin ▸ Service Accounts ▸ **Create service account**. Name: `hexchess-worker`.
3. Roles: **Cloud Datastore Viewer** (reads Firestore) and **Firebase Authentication Viewer**
   (reads the sign-ins, for the import). When Android starts, add **Firebase Cloud Messaging API
   Admin**. (The role names are as Google listed them in 2026; pick the nearest if they differ.)
4. Open the new account ▸ Keys ▸ Add key ▸ Create new key ▸ JSON. A file downloads.

Each use gets a key of its own, deleted when it is done with: one for the rehearsal export in phase
C4 (`Backend/cloudflare/README.md`, *What Sawyer does*), one for the Worker below, and one on
launch day.

**Cloudflare.** In Terminal, in `Backend/cloudflare`:

1. `npm install`, once, then `npx wrangler login`. A browser opens; sign in to the Cloudflare
   account Pocket Poker uses.
2. `npx wrangler d1 create hexchess --location wnam`. Paste the `database_id` it prints into
   `wrangler.toml` where it says so. Without `--location`, Cloudflare puts the database where the
   request seems to come from: staging's first went to Eastern Europe. A database cannot move
   afterwards. Staging's is in `wnam` (western North America); production's could be `enam`, nearer
   Europe, if most players are not American.
3. R2 is switched on once, in the dashboard (R2 Object Storage); then
   `npx wrangler r2 bucket create hexchess-avatars --location wnam`
4. The secrets, one at a time; each asks for the value:
   - `npx wrangler secret put SESSION_SECRET`: paste what `openssl rand -base64 48` prints.
   - `npx wrangler secret put APNS_KEY < ~/Downloads/AuthKey_<the Key ID>.p8`
   - `npx wrangler secret put GOOGLE_SERVICE_KEY < ~/Downloads/<the JSON file>`
   Then delete the JSON key file from Downloads and the Bin.
5. `npx wrangler d1 migrations apply hexchess --remote`
6. `npm run deploy`. The address `hexchess.owlorchard.com` is made by this step.
7. Open `https://hexchess.owlorchard.com/v1/health` in a browser. It says `ok`.

**Staging comes first** (phase C5, before the first TestFlight upload): the same steps with
`--env staging` added to each `wrangler` command and to the deploy (`npm run deploy -- --env
staging`), a database called `hexchess-staging` and a bucket called `hexchess-avatars-staging`
(both names are in `wrangler.toml` already). Step 7's
address is then `https://hexchess-staging.owlorchard.com/v1/health`. **Production follows** (phase
C6, before 2.0 goes to review): steps 2 to 7 as written.

**The app's address.** Until launch day every build talks to staging: the build setting
`HEXCHESS_SERVER_URL` is the staging address in both the Debug and the Release configuration of
the HexChess target (phase C3 set it so, so that TestFlight plays on staging). In phase C6, before
the build for review is made, Claude sets Release's to `https://hexchess.owlorchard.com/v1` and
leaves Debug's on staging. A Release build from then on, TestFlight's included, plays on
production.

**App Store Connect.**

1. Apps ▸ Hex Chess ▸ **App Privacy** ▸ Edit. The data stays the same kinds (name, user id, game
   play), and since Analytics and Crashlytics come out in 2.0, remove what they declared.
2. The privacy policy names Cloudflare as where online data is kept, instead of Google Firebase.
   Claude drafts the new wording.
3. When you submit 2.0 for review: on the version's page, under **App Store Version Release**,
   choose **Manually release this version** (Sawyer chose otherwise on 2026-12-11: released
   automatically, no earlier than 31 December 2026, 3 p.m. Pacific, so the import runs that morning,
   before it). The reviewers play on production, which is live but
   empty of 1.x players until the import.

**Launch day** (phase C6), once Apple has approved 2.0. The exact commands are in
`Backend/cloudflare/README.md`, *Launch day (phase C6)*:

1. A fresh key, and `npm run export` with it.
2. `npm run import -- <the export> --remote --dry-run`: it writes nothing, and says what it would do.
3. The same without `--dry-run`; it asks for `yes`. It prints the counts: players, rated players,
   the top 100 the same as the export's, and the top ten. Check the top ten against the leaderboard
   in 1.x (or the Firebase console). If anything says `✗`, stop and tell Claude.
4. App Store Connect ▸ Hex Chess ▸ the 2.0 version ▸ **Release This Version**.
5. Delete the key. The next morning, check the first night's sync ran (one D1 query).

---

## 10. Cost and abuse

### 10.1 Today's scale can't be told from the code

Nothing in the repository counts players or games. One hint: nothing pairs Random Match players
yet (the `matchPlayers` function is not deployed, `HEXCHESS_2.0_PLAN.md` §11), so online games
today are between friends who swap codes. To see the real numbers:

1. **Firebase console** ▸ Hex Chess ▸ **Authentication** ▸ Users: the count at the bottom of the
   list. Anonymous users are guests.
2. **Firestore Database** ▸ **Usage**: reads and writes a day. Each move is about one write.
3. **App Store Connect** ▸ Apps ▸ Hex Chess ▸ **Analytics**: active devices a day.

### 10.2 What a game costs

The Cloudflare account is on **Workers Paid since 2026-10-08** (Pocket Poker's
`docs/online-play.md` §15). The $5 a month is already paid, and its monthly allowances are shared
between both apps.

One online game of 80 moves, both sides, costs about:

| | Per game | Included a month | Then |
| --- | --- | --- | --- |
| Rows written (the moves, the game, the ratings) | 200 | 50 million | $1.00 a million |
| Durable Object requests (a socket message counts 1/20) | 35 | 1 million | $0.15 a million |
| Worker requests | 30 | 10 million | $0.30 a million |
| Log events | 65 | 20 million | $0.60 a million |
| Durable Object time | almost none: an object asleep between moves is not billed | 400,000 GB-s | $12.50 a million GB-s |

| | 100 games a day (a guess at today) | 10,000 games a day (100 times that) |
| --- | --- | --- |
| A month | 3,000 games: 0.6 M rows, 0.1 M object requests, 0.1 M Worker requests | 300,000 games: 63 M rows, 10.5 M object requests, 9 M Worker requests, 20 M log events |
| Added cost, with Pocket Poker leaving the allowances unused | $0 | about $15 |
| Added cost, with Pocket Poker using all of them | under $2 | about $80 |

D1 storage (a player is under 1 KB; 100,000 players is 100 MB), R2 photos (100,000 of them is 1 GB
of the 10 GB free) and push (APNs and FCM are free) add nothing worth counting. Push and the
Firestore reads of the handover and the nightly sync (one per 1.x player a night) cost nothing
either.

### 10.3 Abuse

| Problem | Answer |
| --- | --- |
| A faked rating or result | The server decides results and ratings (section 5). |
| Feeding a rating with a second account | Guests are unrated, and games against a guest are unrated for both (C10). The same two players get at most three rated games a day (C10). A rated account needs Game Center, Play Games, Apple or Google, each tied to a real person's account. |
| Making accounts in bulk | Sign-in is rate-limited per address. Guests cost the server one row and get nothing. |
| Guessing game codes | 26⁶ ≈ 309 million codes; joins are rate-limited per player; only a waiting game can be joined. |
| Floods | Rate limits per address and per player; one move per turn in the `GameObject`. |
| A rude name on the leaderboard | Game Center aliases and Apple or Google names. Sawyer can hide a player with one D1 query in the Cloudflare dashboard; an admin request (`ADMIN_TOKEN`) can come later. |
| A player using an engine | Not something a server can tell reliably. Out of scope. |

---

## 11. The road to 2.0

**Decided on 2026-12-04:** the move happens in 2.0 itself, with a clean split from 1.x and no
notice. In Sawyer's words: "we dont have that many 1.x players. nearly all people online will be
2.0 when the update rolls out", and "everything should just be set up plainly in 2.0". So 2.0 is
an app built on the Worker. There is no 2.0 build on Firestore, no notice, and no copying of
ratings between the two.

### 11.1 The phases

| Phase | Ships | Tested by | Sawyer |
| --- | --- | --- | --- |
| **C0 — Decide** | section 12's open defaults settled | | yes, or what to change, in section 12 |
| **C1 — Accounts, on the Mac only** | `Backend/cloudflare`: the Worker, D1 tables, sessions, every sign-in check, the merge rules of 3.4 and 3.6, profiles, photos, the leaderboard, rate limits | vitest, vitest-pool-workers, the 11 Game Center cases | nothing |
| **C2 — Games** | the rules port, `GameObject`, `MatchmakingObject`, ratings, sockets, push (APNs; FCM stubbed), shadow mode | perft, the 200 games, Elo fixtures, fuzzing, games played in tests | nothing |
| **C3 — The app on the Worker** | `HexChessAPI`, `WorkerAccountBackend`, `WorkerServer`, the narrower protocols, the app's half of `Account+GameCenter` (3.6), Settings, notification taps, `-serverURL`. `FirestoreServer`, `OnlineGameDocument` and the Firebase Game Center code leave; FirebaseAuth stays, for the claim. `CLAUDE.md` and the 2.0 plan's section 3 are brought up to date. | unit and UI tests, offline; the Mac, iMessage and widget builds; two simulators against `wrangler dev` | nothing |
| **C4 — Bringing 1.x players over** | the export and import scripts, the claim | made-up exports, then Sawyer's real export into a local D1 | the Google Cloud steps in 9.4, and one export for the rehearsal |
| **C5 — Staging and TestFlight** | staging live; 2.0's TestFlight builds point at it | the 2.0 device pass, with parts 3, 5 and 6 against staging (9.3) | 9.4 for staging; *Before 2.0 ships*, steps 5 to 8 |
| **C6 — Launch day** | production deployed and checked before 2.0 goes to review; once approved, the import, then 2.0 released; shadow mode off two weeks later | `/v1/health`, the import's counts, the logs, the first games | 9.4 for production; submit with manual release; run the import; release |
| **C7 — Wind-down** | at D6's end Firestore closes; 12 months on, FirebaseAuth leaves the app | | the steps in 6.6 |

### 11.2 Timing

Rough, from the pace of 2.0's own phases:

- **C1 to C4:** about three weeks of Claude's work, with Sawyer's reviews in between. C2 is the
  largest, because of the rules port.
- **C5:** the one to two weeks of TestFlight that decision D1 already asks for, on staging.
- **C6:** App Review, a few days.

So 2.0 reaches the App Store **about five weeks after the server work starts** (four to six),
roughly three weeks later than it would have on Firebase. Parts of the device pass that never touch
the server (part 1 but step 6, part 2, part 4) can be done now, on today's build.

### 11.3 The three biggest risks

1. **Everything changes on one day.** The board, the menus, the accounts and the server all reach
   players at once, and a server fault makes all of 2.0 look broken. Against that: the whole
   TestFlight runs on staging; production is deployed and checked before 2.0 goes to review;
   everything offline keeps working when the server does not answer; `wrangler rollback` undoes a
   bad deploy; and shadow mode keeps the rules port from refusing moves in the first two weeks.
2. **Joining 1.x players to their accounts.** Firebase holds no Game Center ids from 1.x, so a Game
   Center player is joined to their 1.x account only by the claim (on a device where 1.x was signed
   in), by Apple or Google, or by linking Google (C15). The claim stays in the app for 12 months.
3. **The rules port disagreeing with Swift.** It would refuse a legal move mid-game. Perft to
   depth 4, the 200 recorded games, fuzzing against Swift, and two weeks of shadow mode come first.

Two operating rules, from Pocket Poker's experience (§15): never rename or remove a Durable Object
class or a `[[migrations]]` tag (it deletes the storage), and deploy when few games are being
played (a deploy drops every socket; the app reconnects).

---

## 12. Decisions for Sawyer

C1, C2, C5, C10 and C15 are decided; the rest stand at their defaults unless Sawyer says otherwise.
So is the Delete Account question of 3.5: no button for a Game Center account.

| | Decision | Default |
| --- | --- | --- |
| **C1** | Move in 2.0 or later? | **Decided (2026-12-04): in 2.0,** built on the Worker from the start, with no notice. |
| **C2** | Can 1.x play 2.0 (a bridge), or a clean split (section 6.5)? | **Decided (2026-12-04): a clean split.** Few players are still on 1.x. |
| **C3** | The address: `hexchess.owlorchard.com`, `chess.owlorchard.com`, or a domain of its own? | **`hexchess.owlorchard.com`.** The app shows no address, and owlorchard.com is already set up. |
| **C4** | A Worker of its own, or inside Pocket Poker's? | **Its own,** in the same account. Deploys and mistakes stay apart. |
| **C5** | How does the server know the rules: trust the apps, a TypeScript port, or Swift compiled to WebAssembly? | **Decided (2026-12-04): a TypeScript port,** after half a day trying WebAssembly. Ratings can only be trusted if the server knows who won. |
| **C6** | 1.x games in progress at launch: let them go, or finish them on Firestore inside 2.0? | **Let them go,** with a one-time message. Each player has at most one, and their rating comes with them. |
| **C7** | Bring 1.x players over by import, by claim, or both? | **Both.** The import makes the leaderboard whole; the claim joins each player to their account. |
| **C8** | How long Firebase stays (section 6.6) | **Firestore until D6 ends; FirebaseAuth in the app 12 months after 2.0; the project for good, for Android's push.** |
| **C10** | Rating rules: games against a guest unrated for both; at most three rated games a day between the same two players | **Decided (2026-12-04): yes to both.** Today a throwaway guest can feed anyone's rating. |
| **C11** | A staging server for 2.0's TestFlight builds and builds run from Xcode? | **Yes.** It costs nothing, and the real leaderboard stays clean. |
| **C12** | Photos in R2 or in a Durable Object (Pocket Poker's way)? | **R2,** with Pocket Poker's checks copied. |
| **C13** | Players keep their Firebase uid as their id? | **Yes.** Nothing that remembers an id has to change. |
| **C14** | The Android package name, and Play Games | **`com.owlorchard.hexchess`, used by the port begun 2026-12-11; Sawyer confirms it before the first upload to Play.** Play Games stands where Game Center does. The server is ready for both. |
| **C15** | Linking a Google account that already has a Hex Chess account: merge the two by 3.4's rules, or refuse, as the Firebase code does (`AccountError.googleAccountInUse`)? | **Decided (2026-12-04): merge.** It is how a Game Center player on a new device gets their 1.x Google account back, and it is the same rule Game Center follows. |

C9, a notice in 2.0 that online play was moving, is gone with the notice.
