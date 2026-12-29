# hexchess-online

The Hex Chess online server on Cloudflare: phases C1, C2 and C4 of
[`docs/CLOUDFLARE_PLAN.md`](../../docs/CLOUDFLARE_PLAN.md). One Worker signs players in, keeps
their profiles, photos and ratings in D1 and R2, and hands each game to its own Durable Object, which
referees it with a TypeScript port of Gliński's rules and works out the ratings itself. Two scripts
and the Worker bring 1.x players over from Firebase (plan §6): an export and an import for launch
day, the claim on first launch, and a nightly sync until D6 ends.

**Both servers are live:** staging (`https://hexchess-staging.owlorchard.com/v1`, since 2026-12-05),
which Debug builds play on, and production (`https://hexchess.owlorchard.com/v1`), which the App
Store's and TestFlight's do. Deploying either is Sawyer's (plan §9.4, and *Launch day* below);
everything else here runs on the Mac.

**Staging's leaderboard is production's** (Sawyer, December 2026), so that a build from Xcode shows
the players everyone sees. Staging has two more bindings, `LIVE_DB` and `LIVE_AVATARS`, production's
database and bucket, which only the leaderboard and its photos read; nothing on staging writes to
them (`test/unit/config.test.ts` checks). Accounts, games and ratings on staging stay its own, so a
game played there never moves a place on the leaderboard. Because of `LIVE_DB`, `wrangler d1 …
hexchess --env staging` now reaches production's database: staging's is `hexchess-staging`.

## Running it

Node 22 or later. Once:

```sh
cd Backend/cloudflare
npm install                       # .npmrc sets legacy-peer-deps, which this npm needs
cp .dev.vars.example .dev.vars    # SESSION_SECRET and DEV_AUTH, for local runs only
npx wrangler d1 migrations apply hexchess --local
```

Then:

| | |
| --- | --- |
| `npm test` | every test: about 600, in under a minute |
| `npm run typecheck` | the Worker, both test projects and the scripts |
| `npm run dev` | the whole server at `http://127.0.0.1:8787`, with D1, R2 and the objects kept in `.wrangler/` |
| `npm run dev:share` | the Worker for a finished game's link (below), at `http://127.0.0.1:8788/hexchess/game?g=glinski&e=d` |
| `npm run fuzz -- 2000 7` | 2,000 fresh random games (seed 7) from Swift's rules, checked against the port |
| `npm run fixtures` | writes `test/fixtures/` again from the Swift that ships; run after a rules or Elo change |
| `npm run export -- <key.json>` | reads 1.x's Firebase into `import/`: **Sawyer only**, it reaches the real project |
| `npm run import -- <export.json>` | turns an export into D1 rows and R2 photos; `--dry-run` first; local unless `--remote` |

`fuzz` and `fixtures` build the `hexchess` tool (`swift build`), so they need Xcode's toolchain.

Under `npm run dev`, `DEV_AUTH` lets anyone sign in as anyone:

```sh
curl -s -X POST http://127.0.0.1:8787/v1/session -H 'Content-Type: application/json' \
  -d '{"proof": {"kind": "dev", "name": "alice"}, "device": {"secret": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}}'
```

`GET /v1/dev/pushes` lists the notifications that would have gone to the signed-in player's
devices (no APNs key is set locally). Production never sets `DEV_AUTH`; a test checks
`wrangler.toml` doesn't.

The app plays on it too: a Debug build launched with `-uiTesting -serverURL
http://127.0.0.1:8787/v1 -devPlayer alice` signs in as alice, a made-up player who counts as Game
Center, and nothing else reaches a network. `Tests/AppUI/LocalServerUITests.swift` says how two
simulators play a whole game on it, one side each.

Never run `wrangler deploy`, `wrangler login`, `wrangler secret`, or `wrangler d1 … --remote` from
here: those reach the real account. Nor `npm run export`, or `npm run import -- … --remote`: the
first reads the real Firebase project, the second writes the real database. Those are Sawyer's.

## What's where

```
src/index.ts          the router (plan §4.1), the cron
src/rules/            Gliński's rules, ported from HexChessKit/Core; hexPgn's two-number moves
src/games/            the referee (match.ts), Elo as 1.x has it, results and ratings in D1, game routes
src/durable/          GameObject (one game) and MatchmakingObject (Random Match, and what it
                      tells whoever waits: src/games/outlook.ts)
src/accounts/         sign-in and the merge rules of plan §3.4 and §3.6, profiles, the leaderboard, the sweep
src/auth/             each proof: device secret, Game Center, Apple, Google, Firebase (the 1.x claim), Play Games
src/push/             APNs straight from the Worker: a move, a resignation, a draw offered or accepted,
                      in the phone's language (`loc-key`); the Lock Screen's Live Activity after the
                      opponent's moves (live.ts); FCM stubbed until Android
src/avatar/           photos in R2
src/google/           a service account's OAuth token; Firestore and Identity Toolkit, read-only
src/share/            a second Worker, `hexchess-share`: a finished game's link as a page and a picture (below)
src/legacy/           1.x players: the import's rules (players.ts), their D1 statements (rows.ts), the
                      claim's reads of Firestore (claim.ts), the nightly sync (sync.ts)
scripts/export.ts     Firebase's sign-ins and `users` documents into one file
scripts/import.ts     that file into D1 and R2, with the counts to check
scripts/share-pieces.sh  the pieces, from the app's, at the size a finished game's picture draws them, and its link's icon
migrations/           the D1 schema
test/unit/            Node: perft, the 200 1.x games, fuzz, Elo, every proof check, the referee, the
                      export and the import (into a real SQLite)
test/worker/          the Workers runtime: real objects, D1 and R2, sockets, alarms, eviction, the
                      claim and the sync
test/fake-google.ts   Google's token endpoint, Firestore and Identity Toolkit, answered in the test
test/made-up-firebase.ts  a 1.x Firebase nobody real is in; test/fixtures/legacy-export.json is its export
```

## What the tests pin

- **Perft** to depth 4: 51, 2,586, 137,858 and 7,282,418, the numbers `PerftTests` pins. If one
  differs, the port is wrong: never change the number.
- **The 200 games 1.x recorded** (`Tests/Support/Fixtures/v1-games.json`): replayed as Swift replays
  them, each move's notation and the final board, side to move, status and counts compared. Every one
  that replays by the rules is also played through a `GameObject`, and ends there as 1.x saw it.
- **Fuzzing against Swift:** `test/fixtures/glinski-legal.jsonl` holds 200 random games from
  `hexchess legal` with every position's legal moves; the port must list the same. `npm run fuzz`
  does the same with fresh games.
- **Elo:** all 210 rating changes in the 1.x fixtures, and 10,000 random ones from the app's own
  `Elo.swift` (`scripts/elo-cases`).
- **Accounts:** the 16 cases of `GameCenterAccountTests`, through `POST /v1/session` with a Game
  Center signature made by the test's own certificate; decision C15; Apple, Google and the 1.x claim.
- **Games:** whole games over sockets and over HTTP, decision C10 (guests unrated, three rated
  games a day for one pair), shadow mode, Random Match, the notifications (each kind, who gets it, and that the app has
  the words: `Tests/Support/Wire/pushes.json`), the alarms, and eviction.
- **1.x players:** the export of a made-up Firebase is the fixture, page by page; the import's
  rules (§6.1, items 4 to 7) on every case in it; the import run twice into SQLite, changing nothing
  the second time and never touching a claimed player; the claim bringing a player in, bringing one
  up to date, holding a rating back, and going ahead when Google is down; and a night's sync.

Nothing leaves the Mac in the tests: Apple's and Google's keys, and Google's token endpoint,
Firestore and Identity Toolkit, are answered by the test, and any other address fails it. The
service account's key is made by `vitest.config.ts` for each run.

## A finished game's link (`hexchess-share`)

The game-over card's Share sends a link, `https://owlorchard.com/hexchess/game?g=glinski&m=…`
(`SharedGame`, in the app): the whole game, kept by no server. So that a message shows that game's
board under the link, as an invite shows its card, a second, small Worker stands in front of the
studio's site for those addresses alone: `src/share`, set up by `wrangler.share.toml`. It has no
database, bucket or object. It plays the link's moves again with `src/rules` and answers:

| | |
| --- | --- |
| `GET /hexchess/game?…` | a page. To a message app, its preview: how the game ended for a title ("Sam wins by Checkmate!"), the board for a picture. To a person without the app, the same and the App Store. |
| `GET /hexchess/game.png?…` | the board as the game ended: 1080 pixels a side, drawn pixel by pixel (`picture.ts`, `png.ts`), since a Worker has no canvas. About 50 ms. |
| `GET /hexchess/game-icon.png` | the link's icon, in a share sheet and a browser's tab: the app's icon, flat and square, 192 pixels a side (`icon.ts`). The page names it as both its `icon` and its `apple-touch-icon`. |

Anything else under `/hexchess/game*` is handed on to the site, as if the Worker were not there.

- `link.ts` reads a link as `HexChessKit/Formats/SharedGame.swift` does. Change one only with the
  other: `test/unit/share.test.ts` and `Tests/Formats/SharedGameTests.swift` have the same two
  links written out.
- `scripts/share-pieces.sh` writes `src/share/pieces.ts` from the app's pieces, and
  `src/share/icon.ts` from `~/HexChessCollection/flatIcon512.png` (Sawyer, December 2026: the
  link's icon is the app's, not the studio's owl). Run it again after the art, the picture's size
  or the icon changes; it needs a Mac (`sips`).
- The picture is in the beige theme, from White's side, whoever shares it; the page is in English,
  as the invite's is.
- Nothing is kept. Requests are not logged (`invocation_logs = false`), since a link is the game
  and the names of who played; errors are.
- **Deploying is Sawyer's:** `npm run deploy:share`. No secret, no migration, and nothing of
  `hexchess-online` changes, so it can go live before launch day. It adds the route
  `owlorchard.com/hexchess/game*`; the site's own Worker, `owlorchardwebsite`, is not touched.
  Live since 10 December 2026. A new route takes a few seconds to reach every address: until it
  does, the site answers its 404.

## Bringing 1.x players over (plan §6)

Three ways bring a 1.x player over, and all three go through the same rules (`src/legacy/players.ts`)
and the same D1 statements (`src/legacy/rows.ts`):

| | When | Reads |
| --- | --- | --- |
| **The import** (`scripts/`) | once, on launch day, before 2.0 is released | an export file |
| **The claim** (`POST /v1/session` with `legacy`) | the first time 2.0 opens on a phone where 1.x was signed in | `users/{uid}` |
| **The nightly sync** (the cron) | every night from the import until D6 ends | the whole `users` collection |

The rules (§6.1): every player keeps their Firebase uid as their id. Guests (anonymous sign-ins), a
sign-in with no `users` document, and a document whose sign-in is gone (a deleted account) are left.
An email-and-password player comes with their email but no password. Apple and Google ids come
along, so Sign in with Apple or Google in 2.0 finds the account, and a Game Center id only if it
starts `T:`. A name that is an email address (1.x named email players so) keeps only the part
before the @; 1.x's placeholders ("none found on …") are dropped. A document with no `eloScore`
starts at 1000. A photo comes along if it is a JPEG of at
most 64 KB (2.0's `avatar`, else 1.x's `gameCenterPhotoBase64`); 1.x's Google photo stays a link.

**Claimed** means 2.0 owns the account: the sync never touches it again. The first time any 2.0
sign-in lands on an imported account (the Firebase token, Sign in with Apple or Google, or Game
Center or Google joining it to another account), the Worker reads its `users` document once more,
brings it up to date, and marks it claimed. If Firestore can't be read just then, the account is
claimed as it stands; the sync will have kept it at most a day behind.

The claim's answer, in `legacy`:

| | Means | The app |
| --- | --- | --- |
| `claimed` | the device is on the 1.x account now | signs out of Firebase |
| `none` | 1.x has no `users` document for this player: nothing to bring | signs out of Firebase |
| `later` | Firestore couldn't be read just now (or, on the Mac, there's no key) | keeps the Firebase sign-in and sends it again at the next launch |

On staging the app never signs out of Firebase: after `claimed` or `none` it stops sending staging
the sign-in, and keeps it for production (`ServerLegacySession`).

### The export

Reads every Firebase sign-in (Identity Toolkit's `accounts:batchGet`) and every `users` document,
with Firestore's field mask so device tokens never leave Firestore, and writes one file to
`import/`. Git ignores `import/`: the file holds names, emails and photos, and is never committed.
Read-only. It needs a key for the `hexchess-worker` service account (plan §9.4, and *What Sawyer
does* below).

### The import

```sh
npm run import -- import/<export>.json --dry-run    # what it would do, writing nothing
npm run import -- import/<export>.json              # into the local D1, as `npm run dev` uses
```

It reads the database first, then puts the photos in the bucket (`wrangler r2 object put`), then
writes the rows (a `.sql` file through `wrangler d1 execute`, kept in `import/`), then reads the
database back and prints:

```
Players brought over: 127 (the export: 127) ✓
Rated players: 127 (the export: 127) ✓
Ratings as Firestore has them: 127 of 127 ✓
The top 100, by rating: the same as the export's ✓
The top ten on 2.0's leaderboard now. Compare them with 1.x's leaderboard:
   1. 1712  Ana  PL
   …
Everything matches.
```

Safe to run twice: a player already there is brought up to date (the import takes each rating as
the export has it), one already claimed is left alone, and an Apple id that 2.0 took off an account
(when Game Center joined it) doesn't come back. The import adds a line to `legacy_runs`; the
nightly sync waits for it. `test/fixtures/legacy-export.json` is a made-up export to rehearse with.
To empty the local database afterwards: `rm -rf .wrangler/state`, then apply the migrations again.

### The nightly sync

One more step in the 04:17 UTC cron, after the guest sweep (`src/legacy/sync.ts`). It reads
`users` 300 documents a page. A player not yet claimed takes the document's rating, achievements
(which only grow), progress, flag, name and photo; a document with no row (someone who joined 1.x
after the import) is brought over by the import's rules, once its sign-in is looked up. Claimed
players are skipped. It never writes to Firestore.

It runs only when all three hold: `LEGACY_SYNC = "true"` (production's `wrangler.toml`; staging,
which imports nobody, has `"false"`), the secret `GOOGLE_SERVICE_KEY` is set, and the launch-day
import has run (a line in `legacy_runs`). Each night it adds a line to `legacy_runs` with its
counts, and logs one line to Workers Logs.

**A rating held back.** 1.x apps write their own ratings, so a rating that rose more than 200 since
2.0 last took it (or is more than 200 above 1000, for someone new to 2.0) is held back: the
player keeps the old rating on the leaderboard, the new one waits in `held_elo`, and the log says
`held back a 1.x rating: <id> (<name>) 1300 → 1550`. The claim holds back the same way. A held rating
stays held, at its latest value, until Sawyer lets it through or it falls back within 200.

To see what's held, and to let one through (Cloudflare dashboard ▸ D1 ▸ `hexchess` ▸ Console, or
Terminal in `Backend/cloudflare`):

```sh
npx wrangler d1 execute hexchess --remote --command "SELECT id, name, elo, held_elo, claimed FROM players WHERE held_elo IS NOT NULL"
npx wrangler d1 execute hexchess --remote --command "UPDATE players SET elo = held_elo, held_elo = NULL WHERE id = '<the id>' AND held_elo IS NOT NULL"
```

To keep a held player off the leaderboard instead: `UPDATE players SET hidden = 1 WHERE id = '<the id>'`.
The last nights' runs: `SELECT kind, datetime(at / 1000, 'unixepoch'), summary FROM legacy_runs ORDER BY id DESC LIMIT 5`.

**Turning it off when D6 ends** (plan §6.6): once Firestore's rules refuse new games and ratings,
let the sync run one more night, then set `LEGACY_SYNC = "false"` in `wrangler.toml` and
`npm run deploy`. The claim keeps working without it, for as long as 2.0 links FirebaseAuth.

### What Sawyer does

**Once, now (phase C4): the service account, and a rehearsal on the Mac.**

1. console.cloud.google.com, with the project **hexchess-2ca93** picked at the top.
2. IAM & Admin ▸ Service Accounts ▸ **Create service account**. Name: `hexchess-worker`. Roles:
   **Cloud Datastore Viewer** and **Firebase Authentication Viewer**. Done.
3. Click `hexchess-worker` ▸ **Keys** ▸ Add key ▸ Create new key ▸ JSON ▸ Create. A file downloads
   to Downloads, named like `hexchess-2ca93-1a2b3c4d5e6f.json`.
4. In Terminal:
   ```sh
   cd ~/Documents/Chexx/Backend/cloudflare
   npm run export -- ~/Downloads/hexchess-2ca93-1a2b3c4d5e6f.json
   ```
   It prints how many sign-ins and documents it read. Compare the sign-ins with Firebase console ▸
   Authentication ▸ Users (the count at the bottom).
5. Import it into the database on the Mac only (no `--remote`):
   ```sh
   npm run import -- import/firebase-export-<today>.json --dry-run
   npm run import -- import/firebase-export-<today>.json
   ```
   Every line should end ✓. Compare its top ten with 1.x's leaderboard. Then find your own account
   and check it came with your Apple or Google id:
   ```sh
   npx wrangler d1 execute hexchess --local --command "SELECT p.id, p.name, p.elo, i.kind FROM players p JOIN identities i ON i.player = p.id WHERE p.name = 'Sawyer'"
   ```
6. Delete the rehearsal's key: Google Cloud ▸ `hexchess-worker` ▸ Keys ▸ the bin icon by it. Then
   delete its file from Downloads and the Bin, and the rehearsal's files: `rm -r import`.

Each use gets a key of its own, deleted when it's done with. The Worker's key, for the claim and the
sync, is made when staging is set up (plan §9.4: *Google Cloud* step 4, then
`npx wrangler secret put GOOGLE_SERVICE_KEY` with `--env staging`, and again without it for
production).

**Launch day (phase C6)**, once Apple has approved 2.0, production is deployed, and its migrations
are applied (plan §9.4). In Terminal, in `~/Documents/Chexx/Backend/cloudflare`:

1. Make a fresh key: Google Cloud ▸ IAM & Admin ▸ Service Accounts ▸ `hexchess-worker` ▸ Keys ▸ Add
   key ▸ Create new key ▸ JSON.
2. Export Firebase as it is now:
   ```sh
   npm run export -- ~/Downloads/<the new key>.json
   ```
3. A dry run against production. It writes nothing, and says what it would do:
   ```sh
   npm run import -- import/firebase-export-<today>.json --remote --dry-run
   ```
   "In the database" should say every player is new (or a few already claimed, if anyone has 2.0).
4. The import. It asks you to type `yes`:
   ```sh
   npm run import -- import/firebase-export-<today>.json --remote
   ```
   Every line should end ✓. Compare the top ten with 1.x's leaderboard. If anything says
   `✗ DIFFERENT`, stop and tell Claude what it printed; the import is safe to run again once fixed.
5. App Store Connect ▸ Hex Chess ▸ the 2.0 version ▸ **Release This Version**. (2.0 is set to go
   out by itself on 31 December 2026 at 3 p.m. Pacific, so this step is skipped and the import runs
   before then.)
6. Back in Google Cloud ▸ `hexchess-worker` ▸ Keys: delete the key you made in step 1 (the bin icon),
   and delete its file from Downloads and the Bin. Keep `import/` as the import's archive (plan
   §6.6), somewhere private, or delete it.
7. The next morning, check the first night's sync ran:
   ```sh
   npx wrangler d1 execute hexchess --remote --command "SELECT kind, datetime(at / 1000, 'unixepoch'), summary FROM legacy_runs ORDER BY id DESC LIMIT 3"
   ```
