// The requests about games (CLOUDFLARE_PLAN.md §4.1). Each goes to the game's own `GameObject`,
// named by its code, which decides; these only read the request and say what came of it.

import type { Refusal } from "../durable/game-object";
import type { Env } from "../env";
import { json, notFound, readBody } from "../http";
import { readFollower } from "../push/live";
import { newCode, readCode } from "./match";

const gameOf = (env: Env, code: string) => env.GAME.get(env.GAME.idFromName(code));

/** `POST /v1/games`: the server picks the code and seats the maker as Black. */
export async function createGame(env: Env, player: string): Promise<Response> {
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = newCode();
    const game = await gameOf(env, code).create(crypto.randomUUID(), code, player, null);
    if (game) return json(game, 201);
  }
  return json({ error: "tryAgain" }, 503);
}

export async function getGame(env: Env, value: string): Promise<Response> {
  const code = readCode(value);
  const game = code ? await gameOf(env, code).view() : null;
  return game ? json(game) : notFound();
}

/** `POST /v1/games/<code>/join`: the White seat, or a resume for a player already seated. */
export async function joinGame(env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  if (!code) return notFound();
  const answer = await gameOf(env, code).join(player);
  if ("game" in answer) return json(answer.game);
  if (answer.error === "full") return json({ error: "full" }, 409);
  if (answer.error === "signIn") return json({ error: "signIn" }, 401);
  return notFound();
}

/** `POST /v1/games/<code>/moves` `{ply, move}`: for when the socket is closed. */
export async function postMove(request: Request, env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  const body = await readBody(request);
  if (!code) return notFound();
  if (!body) return json({ error: "expected JSON" }, 400);
  const answer = await gameOf(env, code).move(player, body.ply, body.move);
  if ("game" in answer) return json(answer.game);
  if ("refused" in answer) return json({ error: "refused", ply: answer.refused.ply, reason: answer.refused.reason }, 409);
  return notFound();
}

/** `POST /v1/games/<code>/end` `{ply, outcome}`: in shadow mode, the end the app saw (§5). */
export async function reportEnd(request: Request, env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  const body = await readBody(request);
  if (!code) return notFound();
  if (!body) return json({ error: "expected JSON" }, 400);
  const answer = await gameOf(env, code).report(player, body.ply, body.outcome);
  return "error" in answer ? notFound() : new Response(null, { status: 204 });
}

/** `POST /v1/games/<code>/resign`: the player gives the game up. Answers with the game, over. */
export async function resignGame(env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  if (!code) return notFound();
  return ending(await gameOf(env, code).resign(player));
}

/** `POST /v1/games/<code>/draw` `{action}`: `offer` a draw, or `accept` or `decline` the other
 *  player's. Answers with the game: over once a draw is agreed, else with `drawOffer` as it stands. */
export async function drawGame(request: Request, env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  const body = await readBody(request);
  if (!code) return notFound();
  if (!body) return json({ error: "expected JSON" }, 400);
  return ending(await gameOf(env, code).draw(player, body.action));
}

/** A `MoveAnswer` as it comes back from the game's object. */
function ending(answer: { game: unknown } | { refused: Refusal } | { error: "notFound" }): Response {
  if ("game" in answer) return json(answer.game);
  if ("refused" in answer) return json({ error: "refused", ply: answer.refused.ply, reason: answer.refused.reason }, 409);
  return notFound();
}

/** `PUT /v1/games/<code>/live-activity` `{token, sandbox, opponentName}`: where the player's Live
 *  Activity of the game is, to be sent the board after each of the other player's moves (push/live.ts). */
export async function followGame(request: Request, env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  const body = await readBody(request);
  if (!code) return notFound();
  const follower = body ? readFollower(body) : null;
  if (!follower) return json({ error: "expected a token and a name" }, 400);
  const answer = await gameOf(env, code).follow(player, follower);
  if (answer === "followed") return new Response(null, { status: 204 });
  if (answer === "notYours") return json({ error: "notYourGame" }, 403);
  return notFound();
}

/** `DELETE /v1/games/<code>`: leaves a game nobody joined (`OnlineMatch.leave`). */
export async function leaveGame(env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  if (!code) return notFound();
  const answer = await gameOf(env, code).leave(player);
  if (answer === "left") return new Response(null, { status: 204 });
  if (answer === "started") return json({ error: "started" }, 409);
  if (answer === "notYours") return json({ error: "notYourGame" }, 403);
  return notFound();
}

/** `GET /v1/games/<code>/socket`: handed to the game, with the player the token named. */
export async function gameSocket(request: Request, env: Env, value: string, player: string): Promise<Response> {
  const code = readCode(value);
  if (!code) return notFound();
  return gameOf(env, code).fetch(withPlayer(request, player));
}

/** `GET /v1/queue/socket`: Random Match. */
export async function queueSocket(request: Request, env: Env, player: string): Promise<Response> {
  return env.QUEUE.get(env.QUEUE.idFromName("queue")).fetch(withPlayer(request, player));
}

/** The request as the object gets it: whatever `X-Player-Id` came in is replaced by the one proved. */
function withPlayer(request: Request, player: string): Request {
  const headers = new Headers(request.headers);
  headers.set("X-Player-Id", player);
  return new Request(request, { headers });
}

export function wantsSocket(request: Request): boolean {
  return request.method === "GET" && request.headers.get("Upgrade")?.toLowerCase() === "websocket";
}
