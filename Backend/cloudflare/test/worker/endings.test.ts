// Resigning, and offering a draw, against the real `GameObject`: by HTTP and down the socket, what
// both players hear, and what the server makes of the ratings.

import { env } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { rating } from "../../src/games/elo";
import type { GameView } from "../../src/games/match";
import { call, callJSON, devPlayer, guest, openSocket } from "./helpers";
import { elo, newGame, playByHTTP, shortestMate, startedGame, wire } from "./play";

afterEach(() => vi.restoreAllMocks());

const post = (code: string, action: string, token: string, body?: unknown) => callJSON<GameView>(`/v1/games/${code}/${action}`, { method: "POST", token, body });

describe("resigning", () => {
  it("ends the game, lost, and both players hear it with the ratings", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const game = await startedGame(alice, bob);
    const black = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    const white = await openSocket(`/v1/games/${game.code}/socket`, bob.token);
    await playByHTTP(game.code, shortestMate.moves.slice(0, 3), { white: bob, black: alice });

    // It is Black's turn: White resigns all the same.
    const resigned = await post(game.code, "resign", bob.token);
    expect(resigned.status).toBe(200);
    expect(resigned.body).toMatchObject({ status: "over", toMove: null, drawOffer: null, end: { kind: "resignation", winner: "black", ply: 3 }, rated: true });
    const over = await black.next("over");
    expect(over).toMatchObject({ outcome: { kind: "resignation", winner: "black", ply: 3 }, rated: true });
    expect(await white.next("over")).toEqual(over);
    expect(await elo(alice.player.id)).toBe(rating(1000, 1000, 1));
    expect(await elo(bob.player.id)).toBe(rating(1000, 1000, 0));
    expect(await env.DB.prepare("SELECT outcome, winner, rated, applied FROM results").first()).toEqual({ outcome: "resignation", winner: "black", rated: 1, applied: 1 });

    // Again is harmless; the winner has nothing to resign; and no more moves.
    expect((await post(game.code, "resign", bob.token)).status).toBe(200);
    expect(await post(game.code, "resign", alice.token)).toEqual({ status: 409, body: { error: "refused", ply: null, reason: "notPlaying" } });
    expect((await post(game.code, "moves", alice.token, { ply: 3, move: shortestMate.moves[3] })).status).toBe(409);
    // Shadow mode: a move that crossed with the resignation takes nothing back.
    expect(await elo(alice.player.id)).toBe(rating(1000, 1000, 1));
    expect((await env.DB.prepare("SELECT COUNT(*) AS n FROM disagreements").first<{ n: number }>())?.n).toBe(0);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM results").first()).toEqual({ n: 1 });
  });

  it("down the socket too; only a player may, and only once the game has begun", async () => {
    const [alice, bob, cat] = await Promise.all(["alice", "bob", "cat"].map((n) => devPlayer(n)));
    const waiting = await newGame(alice);
    expect(await post(waiting.code, "resign", alice.token)).toEqual({ status: 409, body: { error: "refused", ply: null, reason: "notPlaying" } });
    expect((await post("QQQQQQ", "resign", alice.token)).status).toBe(404);

    const game = await startedGame(alice, bob);
    expect(await post(game.code, "resign", cat.token)).toEqual({ status: 409, body: { error: "refused", ply: null, reason: "notYourGame" } });
    const black = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    black.send({ t: "resign" });
    expect(await black.next("over")).toMatchObject({ outcome: { kind: "resignation", winner: "white", ply: 0 } });
    black.send({ t: "draw", action: "offer" });
    expect(await black.next("refused")).toEqual({ t: "refused", ply: null, reason: "notPlaying" });
  });

  it("against a guest moves nobody's rating", async () => {
    const alice = await devPlayer("alice");
    const visitor = await guest();
    const game = await startedGame(alice, visitor);
    expect((await post(game.code, "resign", visitor.token)).body).toMatchObject({ end: { kind: "resignation", winner: "black" }, rated: false, ratings: null });
    expect(await elo(alice.player.id)).toBe(1000);
  });
});

describe("offering a draw", () => {
  it("accepted, the game is drawn by agreement and rated as a draw", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    await env.DB.prepare("UPDATE players SET elo = 1200 WHERE id = ?").bind(alice.player.id).run();
    const game = await startedGame(alice, bob);
    const black = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    const white = await openSocket(`/v1/games/${game.code}/socket`, bob.token);

    const offered = await post(game.code, "draw", bob.token, { action: "offer" });
    expect(offered).toMatchObject({ status: 200, body: { status: "playing", drawOffer: "white" } });
    expect(await black.next("draw")).toEqual({ t: "draw", by: "white" });
    expect(await white.next("draw")).toEqual({ t: "draw", by: "white" });
    // Someone who opens the game now finds the offer waiting.
    const late = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    expect(await late.next("game")).toMatchObject({ game: { drawOffer: "white" } });

    black.send({ t: "draw", action: "accept" });
    const over = await white.next("over");
    expect(over).toMatchObject({ outcome: { kind: "agreement", winner: null, ply: 0 }, rated: true });
    expect(over.ratings).toEqual({ black: { before: 1200, after: rating(1200, 1000, 0.5) }, white: { before: 1000, after: rating(1000, 1200, 0.5) } });
    expect(await elo(alice.player.id)).toBe(rating(1200, 1000, 0.5));
    expect(rating(1200, 1000, 0.5)).toBeLessThan(1200);
    expect((await callJSON<GameView>(`/v1/games/${game.code}`, { token: bob.token })).body).toMatchObject({ status: "over", drawOffer: null, end: { kind: "agreement", winner: null } });
    expect(await env.DB.prepare("SELECT outcome, winner, rated FROM results").first()).toEqual({ outcome: "agreement", winner: null, rated: 1 });
  });

  it("declined, or left behind by a move, it is gone, and the game goes on", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const game = await startedGame(alice, bob);
    const white = await openSocket(`/v1/games/${game.code}/socket`, bob.token);

    expect(await post(game.code, "draw", alice.token, { action: "accept" })).toEqual({ status: 409, body: { error: "refused", ply: null, reason: "noOffer" } });
    expect((await call(`/v1/games/${game.code}/draw`, { method: "POST", token: alice.token })).status).toBe(400);
    await post(game.code, "draw", alice.token, { action: "offer" });
    expect(await white.next("draw")).toEqual({ t: "draw", by: "black" });
    expect((await post(game.code, "draw", bob.token, { action: "decline" })).body).toMatchObject({ status: "playing", drawOffer: null });
    expect(await white.next("draw")).toEqual({ t: "draw", by: null });
    // One offer a move each.
    expect(await post(game.code, "draw", alice.token, { action: "offer" })).toEqual({ status: 409, body: { error: "refused", ply: null, reason: "tooSoon" } });

    // White offers, and Black, who has not answered, is the next but one to move: White's own move
    // leaves the offer, Black's puts it away.
    white.send({ t: "draw", action: "offer" });
    expect(await white.next("draw")).toEqual({ t: "draw", by: "white" });
    white.send({ t: "move", ply: 0, move: wire("e4", "e5") });
    await white.next("move");
    expect((await callJSON<GameView>(`/v1/games/${game.code}`, { token: bob.token })).body.drawOffer).toBe("white");
    await post(game.code, "moves", alice.token, { ply: 1, move: wire("e7", "e6") });
    await white.next("move");
    expect(await white.next("draw")).toEqual({ t: "draw", by: null });
    expect((await callJSON<GameView>(`/v1/games/${game.code}`, { token: bob.token })).body).toMatchObject({ status: "playing", drawOffer: null, moves: [wire("e4", "e5"), wire("e7", "e6")] });
  });
});
