# Hex Chess — Agent To Do

Working file for auto-dev agents. Humans don't normally read this; be as technical as needed.

## How this file works
- Each `##` heading in the Features part matches a feature line in `TO DO.md` exactly (without the status text after " — ").
- Under a heading: ordered `- [ ]` / `- [x]` / `- [-]` tasks, nested as deep as needed, plus free-form `Notes:` bullets (context, file paths, gotchas).
- A task that can't start until a human task is done says so inline: `(needs 👤: <exact human task text>)`.
- A feature heading with only `Notes:` and no checkboxes hasn't been started. The agent that starts it writes the tasks.
- Once a feature is done, delete its section here: git keeps the history. Everything under `# Reference` at the bottom is context only.

---

# Features

## Game screen: game-over card with player names, Rematch, New Game, Review and Share
- [ ] Share: the moves as text, for now (`GameOverCard`, `HexChess/Features/Game/`).
- [ ] New Game, back to the menu page the game came from, if the card should have it as well as Rematch: the corner's chevron already leaves the game.
Notes:
- Done: the card is rebuilt (both players with a crown over the winner, the score, names instead of colours online and nearby, the rating change), with Rematch and View Board against the CPU and in Pass & Play, View Board and Main Menu online and nearby. View Board is the review: the buttons under the board step back through the finished game.

## What's New: a line for the new game screen
- [ ] Once the game screen's items above are done, add a line for them to the draft What's New (`scripts/metadata.json`, `whats_new`), in English and the other 21 languages, after the line about the new look. Keep it under `_max_chars`.
Notes:
- Say what a player sees: the player bars with what each side has taken, the last move lit, dots where a piece may go, coordinates round the board, stepping back through a game, resigning and offering a draw online, the new end-of-game card. Only what shipped.

## Shadow mode off, two weeks after launch
- [ ] Set `SHADOW_MODE = "false"` for production in `Backend/cloudflare/wrangler.toml` (and staging with it), and say what changes: an app's end report no longer takes back a rating, and the server's own referee decides (`docs/CLOUDFLARE_PLAN.md` §5). (needs 👤: Two weeks after 2.0 is released, tell Claude, then deploy what it changes.)
Notes:
- Read the logs of the first two weeks first (Sawyer has them): any end report that disagreed with the server's referee is a bug in one of the two rules ports, to fix before shadow mode goes.
- Never run `wrangler deploy` yourself; Sawyer deploys.

## 2.0 into `main`, tagged `v2.0`
- [ ] Merge the branch 2.0 shipped from into `main` and tag it `v2.0`; ask before pushing. (needs 👤: When 2.0 is live on the App Store, tell Claude to merge it into `main` and tag it.)
Notes:
- The plan says `app-rewrite`, but 2.0's work has gone on in `menu-polish` since (it holds `app-rewrite` and the Cloudflare branches). Ask Sawyer which branch the App Store build came from.

## 1.x wind-down (C7)
- [ ] At D6's end (six months after 2.0 unless Sawyer says otherwise): the closing Firestore rules (`Backend/firestore.rules`), one last nightly sync, then the sync off (`docs/CLOUDFLARE_PLAN.md` §6.3, §6.6). (needs 👤: When D6 ends, deploy the closing Firestore rules Claude writes, and delete the functions.)
- [ ] 12 months after 2.0: remove FirebaseAuth, `FirebaseLegacySession`, GoogleSignIn and `GoogleService-Info.plist` from the app, with "Signed in before 2.0?" (`GuestProfile`). Then update `CLAUDE.md`.
Notes:
- Firebase 12 and GoogleSignIn 10 were never taken: both leave the app here, so a major bump in between is not worth it.

---

# Reference

## Online on Cloudflare (2.0)
- C1 to C5 are done and merged into `menu-polish`: the server (`Backend/cloudflare`), the rules port, the app on the Worker, the 1.x import and claim (rehearsed 2026-12-05 with Sawyer's real export: 61 players), and staging (`https://hexchess-staging.owlorchard.com/v1`). C6 is launch day, Sawyer's; its commands are in `Backend/cloudflare/README.md`, *Launch day (phase C6)*.
- Never run `wrangler deploy`, `wrangler secret`, `wrangler d1 … --remote` or any `firebase` command: Sawyer runs those. Never rename or remove a Durable Object class or a `[[migrations]]` tag: it deletes the storage.
- 1.x never signed in to Firebase with Game Center: a 1.x player is found by uid (the claim), Apple `sub` and Google `sub` only. FCM is stubbed until Android.

## Tooling gotcha: an Xcode build can miss an edit
- After editing a test file with a script, `xcodebuild build-for-testing` once reported success with the new test method absent from the built bundle, and `-only-testing:` naming a method that isn't there exits 0 having run nothing. Compare the executed test count against what you expect; `touch` edited files before building if it is short.
