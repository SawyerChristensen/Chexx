-- Hex Chess online: players, the ways into their accounts, their devices, and every finished game's
-- result (CLOUDFLARE_PLAN.md §2.3). Apply locally with `npx wrangler d1 migrations apply hexchess
-- --local`; the tests apply it themselves.

CREATE TABLE players (
  id TEXT PRIMARY KEY,                       -- a 1.x player's Firebase uid; new players get one of the same shape
  name TEXT NOT NULL DEFAULT '',
  country TEXT NOT NULL DEFAULT '',          -- a flag: two capital letters, or empty
  elo INTEGER,                               -- NULL: a guest, who has no rating
  photo_url TEXT,                            -- 1.x's Google photo, kept as a link
  avatar TEXT,                               -- the version of the photo in R2, or NULL
  achievements TEXT NOT NULL DEFAULT '{}',   -- JSON: {"hex_machina": true, ...}, as the users document holds them
  progress TEXT NOT NULL DEFAULT '{}',       -- JSON: {"totalWins": 12, "winningOpenings": ["e4"]}
  email TEXT,                                -- an email-and-password 1.x player's, from the import
  created INTEGER NOT NULL,                  -- milliseconds since 1970
  seen INTEGER NOT NULL,
  claimed INTEGER NOT NULL DEFAULT 0,        -- 1 once a 1.x player has opened 2.0
  hidden INTEGER NOT NULL DEFAULT 0          -- 1 keeps a player off the leaderboard (a rude name)
);
CREATE INDEX players_by_elo ON players(elo DESC) WHERE elo IS NOT NULL AND hidden = 0;
CREATE INDEX guests_by_seen ON players(seen) WHERE elo IS NULL;

CREATE TABLE identities (                    -- the ways into an account
  kind TEXT NOT NULL,                        -- gamecenter | playgames | google | apple | device | firebase | dev
  subject TEXT NOT NULL,                     -- teamPlayerID, Play Games id, Google or Apple `sub`, hash of the device secret, Firebase uid
  player TEXT NOT NULL REFERENCES players(id),
  added INTEGER NOT NULL,
  PRIMARY KEY (kind, subject)
);
CREATE INDEX identities_by_player ON identities(player);

CREATE TABLE devices (                       -- one row a device, not one token a player
  token TEXT PRIMARY KEY,
  player TEXT NOT NULL,
  kind TEXT NOT NULL,                        -- apns | fcm
  sandbox INTEGER NOT NULL,                  -- 1 for a build run from Xcode
  turns INTEGER NOT NULL,                    -- Settings ▸ Online Turn Notification
  updated INTEGER NOT NULL
);
CREATE INDEX devices_by_player ON devices(player);

CREATE TABLE results (
  game TEXT PRIMARY KEY,                     -- the game's own id (its code is reused once it is gone)
  code TEXT NOT NULL,
  black TEXT NOT NULL,
  white TEXT NOT NULL,
  outcome TEXT NOT NULL,                     -- checkmate | stalemate | repetition | quietMoveLimit | abandoned | disputed
  winner TEXT,                               -- black | white | NULL
  black_before INTEGER, white_before INTEGER, black_after INTEGER, white_after INTEGER,
  rated INTEGER NOT NULL,                    -- 0 against a guest, past three a day, or where the server and an app disagreed
  applied INTEGER NOT NULL DEFAULT 0,        -- 1 once the changes are in both players' ratings
  voided INTEGER NOT NULL DEFAULT 0,         -- 1 if an app's report disagreed afterwards and the changes were taken back
  pair TEXT NOT NULL,                        -- the two players, sorted: "a|b"
  day TEXT NOT NULL,                         -- the UTC day it ended: "2026-12-04"
  ended INTEGER NOT NULL
);
CREATE INDEX results_by_pair ON results(pair, day);

CREATE TABLE disagreements (                 -- shadow mode: every time the server's rules and an app's differ
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game TEXT NOT NULL,
  code TEXT NOT NULL,
  ply INTEGER NOT NULL,
  kind TEXT NOT NULL,                        -- illegalMove | endReport
  detail TEXT NOT NULL,
  at INTEGER NOT NULL
);

CREATE TABLE pushes (                        -- what would have been sent, where nothing can be: no APNs key, or FCM (stubbed)
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  player TEXT NOT NULL,
  kind TEXT NOT NULL,
  token TEXT NOT NULL,
  payload TEXT NOT NULL,
  at INTEGER NOT NULL
);
CREATE INDEX pushes_by_player ON pushes(player, id);
