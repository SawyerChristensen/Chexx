-- Bringing 1.x players over (CLOUDFLARE_PLAN.md §6): a rating the claim or the nightly sync held back,
-- and a log of the launch-day import and each night's sync.

-- A 1.x rating that rose more than 200 since 2.0 last took one (§6.3), waiting for Sawyer to let it
-- through (README, *The nightly sync*). NULL: nothing held.
ALTER TABLE players ADD COLUMN held_elo INTEGER;

CREATE TABLE legacy_runs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL,                        -- import | sync; the sync waits for the first import
  at INTEGER NOT NULL,                       -- milliseconds since 1970
  summary TEXT NOT NULL                      -- JSON: the counts
);
