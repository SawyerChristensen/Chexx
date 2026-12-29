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
| `achievements-report.json`, `achievements-answer.json` | `POST /v1/me/achievements` as 2.0 sends it, and its answer |
| `tally-report.json`, `tally-answer.json` | the same since 2.1, with the wins of this device alone (`tally`), sent after the two above, and its answer: every device's tally, added to the win from before |
| `device-request.json` | `PUT /v1/me/devices/<APNs token>`: Settings ▸ Online Turn Notification |
| `game-waiting.json` | `POST /v1/games`: a game made, waiting for White |
| `move-request.json` | `POST /v1/games/<code>/moves`, and the socket's `move` frame without its `t` |
| `end-report.json` | `POST /v1/games/<code>/end`: the end the app saw |
| `game-frames.json` | the game socket's frames: `game`, `joined`, `move`, `draw`, `over`, `refused` |
| `game-over.json` | `GET /v1/games/<code>` once the game is over, rated |
| `resign-request.json`, `game-resigned.json` | `POST /v1/games/<code>/resign`, and its answer: the game, over |
| `draw-request.json`, `game-draw-offered.json` | `POST /v1/games/<code>/draw` (`offer`, `accept` or `decline`), and its answer: the game, the offer standing |
| `game-drawn.json` | the answer to `accept`: the game, drawn by agreement |
| `draw-refused.json` | the answer to an offer made too soon after the last: 409, as a move refused |
| `queue-frames.json` | Random Match's socket: `waiting`, with how many played today and how many seconds a search usually takes (each null where the server cannot tell), then `matched` |
| `leaderboard.json` | `GET /v1/leaderboard?limit=100` |
| `player.json` | `GET /v1/players/<id>` |
| `live-activity-request.json` | `PUT /v1/games/<code>/live-activity`: the Lock Screen's activity of the game, its push token and the name it shows the opponent by |
| `live-activity-pushes.json` | what the server pushes to that activity, as APNs delivers it: the game after Alice's `Rxi2+` and after her mate, as Bob (White) sees it. `WireTests` decodes each as ActivityKit does and checks it is the app's own `LiveGame`. Written by the server's `liveGame` and `livePayload` (`src/push/live.ts`), not recorded |
| `pushes.json` | every notification about a game, as APNs delivers it: the opponent moved, made the move that ended the game, resigned, offered a draw or accepted yours; each with the opponent's name and without. Its `loc-key` is a key in `HexChess/Resources/Localizable.xcstrings`, which `WireTests` checks in every language, and a move's or a resignation's `sound` is a file the app carries (`HexChess/Resources/NotificationSounds`), which it checks too |

The resignation and the draws are two more games, of another alice and bob who both began at
1000, recorded from the server as its own tests run it: in QMSJQN Bob offers a draw after two
moves, Alice declines, Bob's second offer is too soon, and Alice resigns; in YDLYAC they agree a
draw before a move is made.
