# hexchess-online

The Hex Chess online server on Cloudflare: phases C1 and C2 of
[`docs/CLOUDFLARE_PLAN.md`](../../docs/CLOUDFLARE_PLAN.md). One Worker signs players in, keeps
their profiles, photos and ratings in D1 and R2, and hands each game to its own Durable Object, which
referees it with a TypeScript port of Gliński's rules and works out the ratings itself.

**Nothing here is live.** No Cloudflare, Firebase or Google Cloud resource has been created for it;
the database ids in `wrangler.toml` are placeholders. Everything below runs on the Mac. Putting it
live is Sawyer's (plan §9.4), and the app moves onto it in phase C3.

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
| `npm test` | every test: about 525, in under a minute |
| `npm run typecheck` | the Worker and both test projects |
| `npm run dev` | the whole server at `http://127.0.0.1:8787`, with D1, R2 and the objects kept in `.wrangler/` |
| `npm run fuzz -- 2000 7` | 2,000 fresh random games (seed 7) from Swift's rules, checked against the port |
| `npm run fixtures` | writes `test/fixtures/` again from the Swift that ships; run after a rules or Elo change |

`fuzz` and `fixtures` build the `hexchess` tool (`swift build`), so they need Xcode's toolchain.

Under `npm run dev`, `DEV_AUTH` lets anyone sign in as anyone:

```sh
curl -s -X POST http://127.0.0.1:8787/v1/session -H 'Content-Type: application/json' \
  -d '{"proof": {"kind": "dev", "name": "alice"}, "device": {"secret": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}}'
```

`GET /v1/dev/pushes` lists the notifications that would have gone to the signed-in player's
devices (no APNs key is set locally). Production never sets `DEV_AUTH`; a test checks
`wrangler.toml` doesn't.

Never run `wrangler deploy`, `wrangler login`, `wrangler secret`, or `wrangler d1 … --remote` from
here: those reach the real account.

## What's where

```
src/index.ts          the router (plan §4.1), the cron
src/rules/            Gliński's rules, ported from HexChessKit/Core; hexPgn's two-number moves
src/games/            the referee (match.ts), Elo as 1.x has it, results and ratings in D1, game routes
src/durable/          GameObject (one game) and MatchmakingObject (Random Match)
src/accounts/         sign-in and the merge rules of plan §3.4 and §3.6, profiles, the leaderboard, the sweep
src/auth/             each proof: device secret, Game Center, Apple, Google, Firebase (the 1.x claim), Play Games
src/push/             APNs straight from the Worker; FCM stubbed until Android
src/avatar/           photos in R2
migrations/           the D1 schema
test/unit/            Node: perft, the 200 1.x games, fuzz, Elo, every proof check, the referee
test/worker/          the Workers runtime: real objects, D1 and R2, sockets, alarms, eviction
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
  games a day for one pair), shadow mode, Random Match, push, the alarms, and eviction.

Nothing leaves the Mac in the tests: Apple's and Google's keys are answered by the test, and any
other address fails it.
