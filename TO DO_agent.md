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
- [x] Share sends a link that opens the game to step through (2026-12-08): `SharedGame` (`HexChessKit/Formats`, `Tests/Formats/SharedGameTests`), `GameReplay`, `ReplayMode`, `GameSetup.replay`, `HomeView.open`; UI test `GameUITests.testAFinishedGamesLinkOpensItToStepThrough`.
- [x] The link's preview in a message is that game's board (2026-12-08, Sawyer chose "One link, its board"): the Worker `hexchess-share` (`Backend/cloudflare/src/share`, `wrangler.share.toml`, `test/unit/share.test.ts`), and Share sends the link alone (`GameShare`, `ShareAnchor`, `GameShareTests`). The Worker is live since 2026-12-10 (version `d895f28a`, deployed at Sawyer's word).
Notes:
- The link is `https://owlorchard.com/hexchess/game?g=<variant id>&w=<name>&wi=<player id>&b=…&bi=…&m=<moves>&e=<rw|rb|d>`. `m` is three base-62 characters a move in Gliński's game, `(from × tiles + to) × (pieces + 1) + promotion`. It was after a `#` for a few hours, so that the site never saw the game; it went after the `?` so that the site can draw it. `SharedGameTests.mateLink` and `promotionsLink` are links written out, in the server's tests too, and must never change.
- Nothing has shipped with it, so until 2.0 is out the format can still change. After that it is for good.
- The Worker: `GET /hexchess/game?…` is a page with `og:title` ("Sam wins by Checkmate! · Hex Chess") and `og:image`; `GET /hexchess/game.png?…` is the board, 1080 pixels a side, about 120 KB and 50 ms. `link.ts` is `SharedGame`'s reading over again (moves on trust, as the app plays them); `picture.ts` fills each tile from its three pairs of edges and lays the app's piece pictures over (`scripts/share-pieces.sh` → `pieces.ts`); `png.ts` writes and reads PNG with `CompressionStream`. The last move's tiles are tinted and a mated king lies on its side on red, as in the app. It keeps nothing: no binding but a rate limit (120 a minute an address), `invocation_logs = false`. A route needs its `*` to match an address with a `?`; anything else under `/hexchess/game*` is handed on to the site with `fetch(request)` (the site's Worker is on the custom domain, which a route stands in front of).
- Checked on this Mac: `npm run dev:share`, and Apple's own fetcher (`LPMetadataProvider`, which Messages uses) reads the title and loads the picture from it. Checked live on 2026-12-10, a few seconds after the deploy (the picture's address answered the site's 404 for those seconds): the route answers the page, the picture (the mated king on its side on red) and the icon, a link that is not whole answers 404, and the site's other pages, the invite's included, are the site's. Not checked anywhere: the bubble in Messages. `wrangler dev` gives a request the route's host unless told `--local-upstream`, which `dev:share` passes, so that the page's picture is asked of the Mac too.
- Choices made without asking, Sawyer's to change: the picture is beige and from White's side whoever shares (the link would need an item for the theme and the side); the page and the title are English, as the invite's page is (the server could take the phone's language from `Accept-Language` and the app's string catalogue); the page is plain, with its own few styles, not the site's header and footer.
- The share sheet is `UIActivityViewController` with one item, the link (`NSSharingServicePicker` on the Mac), opened from the arrow (`ShareAnchor`); not `ShareLink`, which cannot leave Reminders out (Sawyer, 2026-12-08). The item gives the sheet no preview of its own, so the system asks the site, and the sheet's head is what a message will show. Until the Worker is live that head is the bare address.
- Gone: the picture the app drew (`GamePicture`, a few hours old), and `GameTranscript.message`. Still there, tested and sent nowhere: `GameTranscript.text`, the game written out with its moves numbered. Delete it, or give it a button of its own (Copy Moves), when Sawyer says which.
- The site (OwlOrchardWebsite) has `/hexchess/game` in its association file and a section *Sharing a finished game* in Hex Chess's privacy policy, published on 2026-12-10 at Sawyer's word (that repository's commit `1fb2755`). Only a phone checks the tap itself; `-invite <link>` at launch stands in for it in the simulator.
- A link's icon (Sawyer, 2026-12-08: a shared link shows the studio's owl; "have the app icon be the favicon", from `flatIcon512.png` in HexChessCollection). The Worker answers `/hexchess/game-icon.png`, that flat icon at 192 pixels (`icon.ts`, written by `scripts/share-pieces.sh`), and the game's page names it as both its `icon` and its `apple-touch-icon` (`page.ts`, tested); Apple's link fetcher, asked of the Worker on this Mac, takes that file. An invite's page is the site's, whose `head()` named the owl as every page's `apple-touch-icon`, which the fetcher takes before the page's own icon (checked against the live invite page). At Sawyer's word ("Yes, edit it", then "Yes, push it") the same icon is in the OwlOrchardWebsite repository, commit `5775202` on `main`, pushed, which publishes the site: `public/assets/hexchess-flat-192.png`, a `favicon` in Hex Chess's `APPS` entry and `FAVICON` in `tools/build.py`, the three Hex Chess pages rebuilt, `README.md`. The fetcher, asked of the rebuilt invite page served on this Mac, takes the flat icon; the studio's home page still has the owl.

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
