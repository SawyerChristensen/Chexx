// Online games for the Worker tests: the 1.x games that replay by the rules, and making, joining
// and playing a game the way the app does.

import { runInDurableObject } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { expect } from "vitest";
import type { GameObject } from "../../src/durable/game-object";
import type { GameView, Match } from "../../src/games/match";
import { Game } from "../../src/rules/game";
import { decodeHexPgn, encodeMove } from "../../src/rules/hexpgn";
import { glinski } from "../../src/rules/variant";
import { callJSON, type Session } from "./helpers";

export const day = 24 * 60 * 60 * 1000;
export const cell = (name: string) => glinski.board.cellNamed(name);
export const wire = (from: string, to: string): [number, number] => [cell(from), cell(to)];

/** The 1.x games that replay by the rules (the rest need 1.x's late en passant), as wire moves. */
export const replayable = env.TEST_V1_GAMES.flatMap((game) => {
  try {
    const moves = decodeHexPgn(game.hexPgn);
    Game.replaying(moves);
    return [{ moves: moves.map(encodeMove), status: game.status }];
  } catch {
    return [];
  }
});
export const shortestMate = replayable.filter((g) => g.status === "checkmate").sort((a, b) => a.moves.length - b.moves.length)[0];
/** White moves first: an even number of moves ending in mate means Black gave it. */
export const mateWinner = shortestMate.moves.length % 2 === 0 ? "black" : "white";

export async function newGame(maker: Session): Promise<GameView> {
  const { status, body } = await callJSON<GameView>("/v1/games", { method: "POST", token: maker.token });
  expect(status).toBe(201);
  return body;
}

/** A game made by `black` and joined by `white`. */
export async function startedGame(black: Session, white: Session): Promise<GameView> {
  const game = await newGame(black);
  const { status, body } = await callJSON<GameView>(`/v1/games/${game.code}/join`, { method: "POST", token: white.token });
  expect(status).toBe(200);
  return body;
}

/** Plays `moves` from `from` on by HTTP, each by the player whose turn it is. */
export async function playByHTTP(code: string, moves: [number, number][], seats: { white: Session; black: Session }, from = 0): Promise<GameView> {
  let last: GameView | null = null;
  for (let ply = from; ply < moves.length; ply++) {
    const player = ply % 2 === 0 ? seats.white : seats.black;
    const { status, body } = await callJSON<GameView>(`/v1/games/${code}/moves`, { method: "POST", token: player.token, body: { ply, move: moves[ply] } });
    expect(status, `ply ${ply}: ${JSON.stringify(body)}`).toBe(200);
    last = body;
  }
  return last!;
}

export const elo = async (id: string) => (await env.DB.prepare("SELECT elo FROM players WHERE id = ?").bind(id).first<{ elo: number | null }>())?.elo;
export const gameObject = (code: string) => env.GAME.get(env.GAME.idFromName(code));

/** Moves a game's clock back, as if it had been made, moved or ended `by` ms earlier. */
export async function age(code: string, by: number): Promise<void> {
  await runInDurableObject(gameObject(code), (instance: GameObject) => {
    const inside = instance as unknown as { match: Match; save(): void };
    const r = inside.match.record;
    r.created -= by;
    if (r.started) r.started -= by;
    if (r.lastMove) r.lastMove -= by;
    if (r.ended) r.ended -= by;
    inside.save();
  });
}
