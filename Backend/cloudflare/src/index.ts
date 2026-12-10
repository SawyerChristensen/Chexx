// The Hex Chess Worker, `hexchess-online` (docs/CLOUDFLARE_PLAN.md): signs players in, keeps their
// profiles, photos and ratings in D1 and R2, and hands each game to its own `GameObject`, which
// referees it with the TypeScript port of the rules. Random Match is one `MatchmakingObject`.

import {
  addIdentity,
  deleteDevice,
  deleteMe,
  leaderboard,
  me,
  photo,
  playerProfile,
  putDevice,
  reportAchievements,
  session,
  setAvatar,
  updateMe,
} from "./accounts/routes";
import { authenticate } from "./auth/session";
import type { Env } from "./env";
import { createGame, drawGame, followGame, gameSocket, getGame, joinGame, leaveGame, postMove, queueSocket, reportEnd, resignGame, wantsSocket } from "./games/routes";
import { address, clientVersion, isOlder, json, limited, notFound, signInFirst, slowDown } from "./http";
import { keptPushes } from "./push/push";
import { sweep } from "./accounts/sweep";
import { syncLegacy } from "./legacy/sync";

// The main module exports only the handlers and the Durable Object classes: the runtime refuses to
// start with anything else exported here.
export { GameObject } from "./durable/game-object";
export { MatchmakingObject } from "./durable/matchmaking-object";

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "");
    const method = request.method;
    try {
      if (path === "/v1/health" && method === "GET") {
        if (await limited(env.LIMIT_OPEN, address(request))) return slowDown();
        return await health(env);
      }
      if (path === "/v1/status" && method === "GET") {
        return json({ minimum: env.MINIMUM_CLIENT, ...(env.STATUS_MESSAGE ? { message: env.STATUS_MESSAGE } : {}) });
      }
      // An app the server no longer serves is told so, whatever it asked (§4.3).
      const version = clientVersion(request);
      if (version && isOlder(version, env.MINIMUM_CLIENT)) return json({ error: "updateRequired", minimum: env.MINIMUM_CLIENT }, 426);

      // Photos are public and never change: the cache answers most of them.
      const avatar = /^\/v1\/avatars\/([^/]+)\/([^/]+)$/.exec(path);
      if (avatar && method === "GET") return await photo(request, env, ctx, avatar[1], avatar[2]);

      if (path === "/v1/session" && method === "POST") {
        if (await limited(env.LIMIT_SIGN_IN, address(request))) return slowDown();
        return await session(request, env);
      }

      // Everything below is the signed-in player's.
      const claims = await authenticate(request, env.SESSION_SECRET);
      if (!claims) return path.startsWith("/v1/") ? signInFirst() : notFound();
      const player = claims.sub;
      if (await limited(env.LIMIT_PLAYER, player)) return slowDown();
      return await signedIn(request, env, ctx, path, player);
    } catch (e) {
      console.error(e);
      return json({ error: "server error" }, 500);
    }
  },

  /** Nightly: guests nobody has used for 180 days go, with their photos, and kept pushes over a week
   *  old. Players with a rating stay until they delete their account. Then, while `LEGACY_SYNC` is
   *  on, 1.x players who haven't updated are brought up to date from Firestore (plan §6.3). */
  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    const now = Date.now();
    // Each step's failure is logged, and doesn't keep the other from running.
    for (const step of [() => sweep(env, now), () => syncLegacy(env, now)]) {
      try {
        await step();
      } catch (e) {
        console.error(e);
      }
    }
  },
} satisfies ExportedHandler<Env>;

async function signedIn(request: Request, env: Env, ctx: ExecutionContext, path: string, player: string): Promise<Response> {
  const method = request.method;
  switch (`${method} ${path}`) {
    case "GET /v1/me":
      return me(env, player);
    case "PATCH /v1/me":
      return updateMe(request, env, player);
    case "DELETE /v1/me":
      return deleteMe(env, player);
    case "POST /v1/me/identities":
      return addIdentity(request, env, player);
    case "PUT /v1/me/avatar":
      return setAvatar(request, env, player);
    case "POST /v1/me/achievements":
      return reportAchievements(request, env, player);
    case "GET /v1/leaderboard":
      return leaderboard(request, env, ctx, player);
    case "POST /v1/games":
      if (await limited(env.LIMIT_GAMES, player)) return slowDown();
      return createGame(env, player);
    case "GET /v1/queue/socket":
      return wantsSocket(request) ? queueSocket(request, env, player) : json({ error: "expected a socket" }, 426);
    case "GET /v1/dev/pushes":
      if (env.DEV_AUTH !== "true") return notFound();
      return json(await keptPushes(env.DB, player));
  }

  const device = /^\/v1\/me\/devices\/([^/]+)$/.exec(path);
  if (device && method === "PUT") return putDevice(request, env, player, decodeURIComponent(device[1]));
  if (device && method === "DELETE") return deleteDevice(env, player, decodeURIComponent(device[1]));

  const profile = /^\/v1\/players\/([^/]+)$/.exec(path);
  if (profile && method === "GET") return playerProfile(env, profile[1]);

  const game = /^\/v1\/games\/([A-Za-z]+)(?:\/(join|moves|end|resign|draw|live-activity|socket))?$/.exec(path);
  if (game) {
    const [, code, action] = game;
    if (!action && method === "GET") return getGame(env, code);
    if (!action && method === "DELETE") return leaveGame(env, code, player);
    if (action === "join" && method === "POST") {
      if (await limited(env.LIMIT_GAMES, player)) return slowDown();
      return joinGame(env, code, player);
    }
    if (action === "moves" && method === "POST") return postMove(request, env, code, player);
    if (action === "end" && method === "POST") return reportEnd(request, env, code, player);
    if (action === "resign" && method === "POST") return resignGame(env, code, player);
    if (action === "draw" && method === "POST") return drawGame(request, env, code, player);
    if (action === "live-activity" && method === "PUT") return followGame(request, env, code, player);
    if (action === "socket") return wantsSocket(request) ? gameSocket(request, env, code, player) : json({ error: "expected a socket" }, 426);
  }
  return notFound();
}

/** `GET /v1/health`: D1 answers, and so does a `GameObject`. */
async function health(env: Env): Promise<Response> {
  try {
    const [row, game] = await Promise.all([env.DB.prepare("SELECT 1 AS ok").first<{ ok: number }>(), env.GAME.get(env.GAME.idFromName("health")).ping()]);
    if (row?.ok === 1 && game) return new Response("ok", { headers: { "Content-Type": "text/plain" } });
  } catch (e) {
    console.error(`health failed: ${e}`);
  }
  return new Response("unhealthy", { status: 503, headers: { "Content-Type": "text/plain" } });
}
