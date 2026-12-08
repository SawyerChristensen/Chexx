// The page a finished game's link leads to where Hex Chess is not installed, and what a message
// app reads to preview the link: the game's result for a title, and its board for a picture
// (`picture.ts`). Where the app is installed the link opens it instead, and the page is only read
// for the preview. In English alone, as the invite's page is (the studio site's
// `hexchess/invite.html`). No script.

import { White } from "../rules/variant";
import { resultText, type SharedGame } from "./link";
import { pictureSize } from "./picture";

const appStore = "https://apps.apple.com/us/app/hex-chess/id6743667749";
const appStoreID = "6743667749";
const site = "https://owlorchard.com";

/** Text as it may stand in a page: a name in a link is anyone's to write. */
export function escaped(text: string): string {
  return text.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

/** The page for `shared`, the game at `link`, whose board is the picture at `picture`. */
export function gamePage(shared: SharedGame, link: string, picture: string): string {
  const result = resultText(shared);
  const players = shared.names.map((name, side) => name && `${side === White ? "White" : "Black"}: ${name}`).filter(Boolean);
  const description = "A finished game of Hex Chess. Open it in the app to step through it, move by move.";
  return page({
    title: `${result} · Hex Chess`,
    head: `<meta name="description" content="${description}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Owl Orchard">
<meta property="og:title" content="${escaped(result)} · Hex Chess">
<meta property="og:description" content="${description}">
<meta property="og:url" content="${escaped(link)}">
<meta property="og:image" content="${escaped(picture)}">
<meta property="og:image:type" content="image/png">
<meta property="og:image:width" content="${pictureSize}">
<meta property="og:image:height" content="${pictureSize}">
<meta property="og:image:alt" content="The board as the game ended.">
<meta name="twitter:card" content="summary_large_image">
<meta name="apple-itunes-app" content="app-id=${appStoreID}, app-argument=${escaped(link)}">`,
    body: `<h1>${escaped(result)}</h1>
${players.length ? `<p class="players">${escaped(players.join(" · "))}</p>` : ""}
<img class="board" src="${escaped(picture)}" width="${pictureSize}" height="${pictureSize}" alt="The board as the game ended.">
<p>A friend shared this game with you. Step through it, move by move, in Hex Chess.</p>
${badge}
<p class="help">Once Hex Chess is installed, tap the link again to open the game.</p>`,
  });
}

/** For a link that is not one whole finished game: cut short on its way, or written by hand. */
export function notAGamePage(): string {
  return page({
    title: "Hex Chess",
    head: `<meta name="apple-itunes-app" content="app-id=${appStoreID}">`,
    body: `<h1>This link is not a whole game</h1>
<p>A game shared from Hex Chess is one long link, and this one has lost a part on its way. Ask for it again.</p>
${badge}`,
  });
}

const badge = `<a class="store" href="${appStore}"><picture><source srcset="https://toolbox.marketingtools.apple.com/api/v2/badges/download-on-the-app-store/white/en-us" media="(prefers-color-scheme: dark)"><img src="https://toolbox.marketingtools.apple.com/api/v2/badges/download-on-the-app-store/black/en-us" alt="Download on the App Store" width="168" height="56"></picture></a>`;

/** Where the Worker answers the link's icon (`share.ts`). */
export const iconPath = "/hexchess/game-icon.png";

// The link's icon, in a share sheet and a browser's tab, is Hex Chess's and not the studio's owl:
// the app's icon, flat and square (`icon.ts`), which the Worker answers itself, so that it needs
// nothing of the site's. Both lines, since a message app takes the second before the first: on the
// site's own pages the second names the owl, and an invite's link has the owl for its icon
// whatever the first says.
const icons = `<link rel="icon" href="${iconPath}" type="image/png">
<link rel="apple-touch-icon" href="${iconPath}">`;

function page(parts: { title: string; head: string; body: string }): string {
  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escaped(parts.title)}</title>
<meta name="robots" content="noindex">
${icons}
<meta name="theme-color" content="#fbfaf7" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#12140f" media="(prefers-color-scheme: dark)">
${parts.head}
<style>
:root { color-scheme: light dark; --page: #fbfaf7; --text: #1d1f1a; --muted: #6b6f64; --accent: #a3662e; }
@media (prefers-color-scheme: dark) { :root { --page: #12140f; --text: #f1f0ea; --muted: #a3a79b; --accent: #e8ab6f; } }
body { margin: 0; background: var(--page); color: var(--text); font: 17px/1.5 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
main { max-width: 440px; margin: 0 auto; padding: 28px 22px 48px; text-align: center; }
.app { display: inline-flex; align-items: center; gap: 12px; color: inherit; text-decoration: none; text-align: left; }
.app img { width: 56px; height: 56px; }
.app b { display: block; color: var(--accent); letter-spacing: 0.04em; text-transform: uppercase; font-size: 0.8rem; }
.app small, .players, .help { color: var(--muted); font-size: 0.92rem; }
h1 { margin: 22px 0 4px; font-size: 1.7rem; line-height: 1.2; text-wrap: balance; }
.players { margin: 0; }
.board { display: block; width: 100%; height: auto; margin: 18px 0; border-radius: 18px; }
.store { display: inline-block; margin-top: 6px; line-height: 0; }
.store img { height: 56px; width: auto; }
</style>
</head>
<body>
<main>
<a class="app" href="${site}/hex-chess.html"><img src="${site}/assets/hexchess-icon.png" width="56" height="56" alt=""><span><b>Hex Chess</b><small>Free on the App Store</small></span></a>
${parts.body}
</main>
</body>
</html>
`;
}
