# The wire, by example

What the app and the Hex Chess server (`Backend/cloudflare`) say to each other, one example of
each, recorded from `npm run dev` (`docs/CLOUDFLARE_PLAN.md` §4 and §7.6). Both sides test
against these files: `Tests/App/WireTests.swift` encodes the app's requests and compares them with
the examples, and decodes the answers; `Backend/cloudflare/test/worker/wire.test.ts` sends the
requests as they stand and checks that the server's answers in the same game have the same shape.
Change a file only with both sides.

| File | What |
| --- | --- |
| `session-request.json` | `POST /v1/session`, a made-up player (`-devPlayer`) |
| `session-answer.json` | its answer: the session, and the player as `GET /v1/me` gives them |
| `profile-change.json`, `me.json` | `PATCH /v1/me`, and its answer |
| `achievements-report.json`, `achievements-answer.json` | `POST /v1/me/achievements`, and its answer |
| `device-request.json` | `PUT /v1/me/devices/<APNs token>`: Settings ▸ Online Turn Notification |
| `game-waiting.json` | `POST /v1/games`: a game made, waiting for White |
| `move-request.json` | `POST /v1/games/<code>/moves`, and the socket's `move` frame without its `t` |
| `end-report.json` | `POST /v1/games/<code>/end`: the end the app saw |
| `game-frames.json` | the game socket's frames: `game`, `joined`, `move`, `over`, `refused` |
| `game-over.json` | `GET /v1/games/<code>` once the game is over, rated |
| `queue-frames.json` | Random Match's socket: `waiting`, then `matched` |
| `leaderboard.json` | `GET /v1/leaderboard?limit=100` |
| `player.json` | `GET /v1/players/<id>` |
| `push-turn.json` | a turn notification as APNs delivers it |
