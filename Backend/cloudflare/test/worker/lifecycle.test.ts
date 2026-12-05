// What happens around a game (CLOUDFLARE_PLAN.md §2.2, §2.5): Random Match, your-move
// notifications, the alarms that end and remove games, and a game that survives its object being
// evicted.

import { evictDurableObject, runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { GameObject } from "../../src/durable/game-object";
import type { GameView } from "../../src/games/match";
import { call, callJSON, devPlayer, openSocket } from "./helpers";
import { age, day, elo, gameObject, newGame, playByHTTP, shortestMate, startedGame, wire } from "./play";

afterEach(() => vi.restoreAllMocks());

describe("Random Match", () => {
  it("pairs the two who have waited longest, the first as Black, in a game already begun", async () => {
    const [alice, bob, cat] = await Promise.all(["alice", "bob", "cat"].map((n) => devPlayer(n)));
    const first = await openSocket("/v1/queue/socket", alice.token);
    expect(await first.next("waiting")).toEqual({ t: "waiting" });
    const second = await openSocket("/v1/queue/socket", bob.token);
    const a = await first.next("matched");
    const b = await second.next("matched");
    expect(a).toEqual(b);
    expect((await first.closed).code).toBe(1000);
    const game = (await callJSON<GameView>(`/v1/games/${a.code}`, { token: alice.token })).body;
    expect(game).toMatchObject({ status: "playing", random: true, black: { id: alice.player.id }, white: { id: bob.player.id } });
    // A third waits alone.
    const third = await openSocket("/v1/queue/socket", cat.token);
    await third.next("waiting");
    expect(await env.QUEUE.get(env.QUEUE.idFromName("queue")).waitingCount()).toBe(1);
  });

  it("never pairs a player with themselves: a second socket takes the first one's place", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const phone = await openSocket("/v1/queue/socket", alice.token);
    const ipad = await openSocket("/v1/queue/socket", alice.token);
    expect((await phone.closed).code).toBe(4000);
    await ipad.next("waiting");
    expect(await env.QUEUE.get(env.QUEUE.idFromName("queue")).waitingCount()).toBe(1);
    const other = await openSocket("/v1/queue/socket", bob.token);
    expect((await ipad.next("matched")).code).toBe((await other.next("matched")).code);
  });

  it("closing the socket leaves the queue", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const leaving = await openSocket("/v1/queue/socket", alice.token);
    await leaving.next("waiting");
    leaving.ws.close(1000, "bye");
    await vi.waitFor(async () => expect(await env.QUEUE.get(env.QUEUE.idFromName("queue")).waitingCount()).toBe(0));
    const staying = await openSocket("/v1/queue/socket", bob.token);
    await staying.next("waiting");
    expect(staying.frames.some((f) => f.t === "matched")).toBe(false);
  });
});

describe("your-move notifications", () => {
  it("go to the opponent's devices with turns on when no socket of theirs is open, as 1.x words them", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    await callJSON(`/v1/me/devices/${"a".repeat(64)}`, { method: "PUT", token: alice.token, body: { kind: "apns", sandbox: true, turns: true } });
    await callJSON(`/v1/me/devices/${"c".repeat(64)}`, { method: "PUT", token: alice.token, body: { kind: "apns", turns: false } });
    const game = await startedGame(alice, bob);
    await playByHTTP(game.code, [wire("e4", "e5")], { white: bob, black: alice });
    await vi.waitFor(async () => expect((await callJSON<unknown[]>("/v1/dev/pushes", { token: alice.token })).body.length).toBe(1));
    const [push] = (await callJSON<{ kind: string; token: string; payload: { aps: { alert: { title: string; body: string } }; gameId: string } }[]>("/v1/dev/pushes", { token: alice.token })).body;
    expect(push).toMatchObject({ kind: "apns", token: "a".repeat(64), payload: { aps: { alert: { title: "Hex Chess", body: "bob made a move. It's your turn!" } }, gameId: game.code } });

    // With the game open, the socket is enough.
    const socket = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    await socket.next("game");
    socket.send({ t: "move", ply: 1, move: wire("e7", "e6") });
    await playByHTTP(game.code, [wire("e4", "e5"), wire("e7", "e6"), wire("f5", "f6")], { white: bob, black: alice }, 2);
    await socket.next("move");
    await new Promise((resolve) => setTimeout(resolve, 100));
    expect((await callJSON<unknown[]>("/v1/dev/pushes", { token: alice.token })).body.length).toBe(1);
  });
});

describe("the alarm", () => {
  it("removes a game nobody joined in 7 days, freeing its code", async () => {
    const alice = await devPlayer("alice");
    const game = await newGame(alice);
    expect(await runDurableObjectAlarm(gameObject(game.code))).toBe(true);
    expect((await call(`/v1/games/${game.code}`, { token: alice.token })).status).toBe(200);
    await age(game.code, 8 * day);
    expect(await runDurableObjectAlarm(gameObject(game.code))).toBe(true);
    expect((await call(`/v1/games/${game.code}`, { token: alice.token })).status).toBe(404);
  });

  it("ends a game nobody has moved in for 90 days, unrated, and tells whoever is watching", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    await playByHTTP(game.code, [wire("e4", "e5")], { white: bob, black: alice });
    const socket = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    await socket.next("game");
    await age(game.code, 91 * day);
    await runDurableObjectAlarm(gameObject(game.code));
    expect(await socket.next("over")).toMatchObject({ outcome: { kind: "abandoned", winner: null }, rated: false });
    expect(await elo(alice.player.id)).toBe(1000);
    expect((await env.DB.prepare("SELECT outcome, rated FROM results").first())).toEqual({ outcome: "abandoned", rated: 0 });
  });

  it("removes a finished game 7 days after its end", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    await playByHTTP(game.code, shortestMate.moves, { white: bob, black: alice });
    await runDurableObjectAlarm(gameObject(game.code));
    expect((await call(`/v1/games/${game.code}`, { token: alice.token })).status).toBe(200);
    await age(game.code, 8 * day);
    await runDurableObjectAlarm(gameObject(game.code));
    expect((await call(`/v1/games/${game.code}`, { token: alice.token })).status).toBe(404);
    // The result stays in D1.
    expect((await env.DB.prepare("SELECT COUNT(*) AS n FROM results").first<{ n: number }>())?.n).toBe(1);
  });
});

describe("eviction", () => {
  it("a game carries on from storage after its object is evicted, sockets and all", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    const black = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    await black.next("game");
    await playByHTTP(game.code, shortestMate.moves.slice(0, 6), { white: bob, black: alice });
    for (let i = 0; i < 6; i++) await black.next("move");

    await evictDurableObject(gameObject(game.code));

    expect((await callJSON<GameView>(`/v1/games/${game.code}`, { token: alice.token })).body.moves).toEqual(shortestMate.moves.slice(0, 6));
    const end = await playByHTTP(game.code, shortestMate.moves, { white: bob, black: alice }, 6);
    expect(end).toMatchObject({ status: "over", end: { kind: "checkmate" }, rated: true });
    // The hibernated socket heard the rest.
    expect((await black.next("over")).outcome).toMatchObject({ kind: "checkmate" });
  });

  it("a code nobody uses leaves no game object behind", async () => {
    const alice = await devPlayer("alice");
    expect((await call("/v1/games/NOBODY", { token: alice.token })).status).toBe(404);
    const stored = await runInDurableObject(gameObject("NOBODY"), (_: GameObject, state) => state.storage.sql.exec("SELECT COUNT(*) AS n FROM sqlite_master").one().n);
    expect(stored).toBe(0);
  });
});
