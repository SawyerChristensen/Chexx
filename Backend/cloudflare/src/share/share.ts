// What the studio's site answers for a finished game's link (`link.ts`):
//
//   GET /hexchess/game?g=…&m=…       the page, whose preview in a message is the game's board
//   GET /hexchess/game.png?g=…&m=…   that board, as a picture
//   GET /hexchess/game-icon.png      the link's icon: the app's, the same for every game
//
// The first two are worked out from the link each time. Nothing is kept: no database, no cache of the
// Worker's own, and no log of the address (`wrangler.share.toml`).

import { iconPNG } from "./icon";
import { readGame } from "./link";
import { gamePage, iconPath, notAGamePage } from "./page";
import { draw } from "./picture";
import { encodePNG } from "./png";

export const pagePath = "/hexchess/game";
export const picturePath = "/hexchess/game.png";

/** Null for an address that is not the page's, the picture's or the icon's. */
export async function answer(request: Request): Promise<Response | null> {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, "");
  if (path !== pagePath && path !== picturePath && path !== iconPath) return null;
  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response("Method not allowed", { status: 405, headers: { Allow: "GET, HEAD" } });
  }

  if (path === iconPath) {
    const png = Uint8Array.from(atob(iconPNG), (c) => c.charCodeAt(0));
    return new Response(png, { headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=604800" } });
  }

  const shared = readGame(url.search.slice(1));
  if (path === picturePath) {
    if (!shared) return new Response("Not a finished game", { status: 404, headers: { "Content-Type": "text/plain; charset=utf-8" } });
    const png = await encodePNG(await draw(shared.game));
    // A game's board never changes, so whoever asked may keep it.
    return new Response(png, { headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=604800" } });
  }

  if (!shared) return html(notAGamePage(), 404);
  // The picture's address has only what the board is drawn from: the same picture whoever played.
  const { g, m, e } = shared.items;
  const picture = `${url.origin}${picturePath}?g=${g}${m ? `&m=${m}` : ""}${e ? `&e=${e}` : ""}`;
  return html(gamePage(shared, url.href, picture), 200);
}

function html(page: string, status: number): Response {
  return new Response(page, {
    status,
    headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": status === 200 ? "public, max-age=3600" : "no-store",
      "X-Robots-Tag": "noindex",
      // The names on the page are anyone's to write: nothing on it runs, whatever they hold.
      "Content-Security-Policy": "default-src 'none'; img-src 'self' https://owlorchard.com https://toolbox.marketingtools.apple.com; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'",
    },
  });
}
