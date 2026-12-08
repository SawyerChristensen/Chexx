// The Worker `hexchess-share` (`wrangler.share.toml`): a finished game's link, on the studio's
// site. It stands in front of the site at `owlorchard.com/hexchess/game*` and answers the game's
// page and its board's picture (`share.ts`); anything else under that address is the site's, and
// is handed on to it.
//
// A Worker of its own, not part of `hexchess-online`: it needs no database and no player, only the
// rules, so it can go live before launch day and stay up whatever the game server does.

import { address, limited } from "../http";
import { answer } from "./share";

interface Env {
  /** Pictures cost a few dozen milliseconds each: so many a minute from one address. */
  LIMIT_SHARE?: RateLimit;
}

const handedOn = "X-HexChess-Handed-On";

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      if (await limited(env.LIMIT_SHARE, address(request))) {
        return new Response("Too many requests", { status: 429, headers: { "Retry-After": "60" } });
      }
      const answered = await answer(request);
      if (answered) return answered;
      // Not this Worker's: the site answers, as if this Worker were not in front of it. On a Mac
      // no site is behind it and the request would come straight back, so it is handed on once.
      if (request.headers.has(handedOn)) return new Response("Not found", { status: 404 });
      const onward = new Request(request);
      onward.headers.set(handedOn, "1");
      return await fetch(onward);
    } catch (e) {
      // The error alone: the address is the game, and is not written down.
      console.error(e);
      return new Response("Server error", { status: 500 });
    }
  },
} satisfies ExportedHandler<Env>;
