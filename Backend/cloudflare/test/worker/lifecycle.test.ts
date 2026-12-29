// What happens around a game (CLOUDFLARE_PLAN.md §2.2, §2.5): Random Match, the notifications of
// moves, resignations and draws, the alarms that end and remove games, and a game that survives its
// object being evicted.

import { evictDurableObject, runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { playersToday } from "../../src/accounts/today";
import type { GameObject } from "../../src/durable/game-object";
import type { GameView } from "../../src/games/match";
import type { Search } from "../../src/games/outlook";
import { newsPayload } from "../../src/push/push";
import { call, callJSON, devPlayer, guest, openSocket, type Session } from "./helpers";
import { age, day, elo, gameObject, mateWinner, newGame, playByHTTP, shortestMate, startedGame, wire } from "./play";

afterEach(() => vi.restoreAllMocks());

/** What the notifications kept for `player` say, oldest first (`GET /v1/dev/pushes`). */
async function told(player: Session): Promise<string[]> {
  const kept = (await callJSON<{ payload: { aps: { alert: { body: string } } } }[]>("/v1/dev/pushes", { token: player.token })).body;
  return kept.map((push) => push.payload.aps.alert.body);
}

/** Signs `player`'s phone up for notifications, as Settings ▸ Online Turn Notification does. */
async function notifies(player: Session, token: string): Promise<void> {
  await callJSON(`/v1/me/devices/${token}`, { method: "PUT", token: player.token, body: { kind: "apns", sandbox: true, turns: true } });
}

const post = (code: string, action: string, player: Session, body?: unknown) => callJSON<GameView>(`/v1/games/${code}/${action}`, { method: "POST", token: player.token, body });
/** Long enough for a notification that is coming to have been kept. */
const settle = () => new Promise((resolve) => setTimeout(resolve, 100));

describe("Random Match", () => {
  it("pairs the two who have waited longest, the first as Black, in a game already begun", async () => {
    const [alice, bob, cat] = await Promise.all(["alice", "bob", "cat"].map((n) => devPlayer(n)));
    const first = await openSocket("/v1/queue/socket", alice.token);
    expect(await first.next("waiting")).toEqual({ t: "waiting", players: null, wait: null });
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

  it("tells whoever waits how many played today, once that is ten, and only those on 2.0", async () => {
    const players = await Promise.all(Array.from({ length: 10 }, (_, i) => devPlayer(`player${i}`)));
    const longAgo = Date.now() - 25 * 60 * 60 * 1000;
    await env.DB.prepare("UPDATE players SET seen = ? WHERE id = ?").bind(longAgo, players[9].player.id).run();
    // A 1.x player the import brought over today, who has not opened 2.0.
    await env.DB.prepare("INSERT INTO players (id, name, elo, created, seen) VALUES ('imported', 'Ana', 1000, ?, ?)").bind(longAgo, Date.now()).run();
    const nine = await openSocket("/v1/queue/socket", players[0].token);
    expect(await nine.next("waiting")).toMatchObject({ players: null });

    // The count is kept a minute; another object counts afresh.
    await env.DB.prepare("UPDATE players SET seen = ? WHERE id = ?").bind(Date.now(), players[9].player.id).run();
    expect(await playersToday(env.DB, Date.now())).toBe(10);
  });

  it("tells whoever waits how long it usually takes, from how the last searches went", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const queue = env.QUEUE.get(env.QUEUE.idFromName("queue"));
    const kept = () => runInDurableObject(queue, (_, state) => state.storage.get<Search[]>("searches"));
    // A match: one search, the first player's. Bob found someone there.
    const first = await openSocket("/v1/queue/socket", alice.token);
    await first.next("waiting");
    const second = await openSocket("/v1/queue/socket", bob.token);
    await second.next("matched");
    await vi.waitFor(async () => expect(await kept()).toMatchObject([{ matched: true }]));
    // Given up: a search too. One moved to another device goes on there.
    const phone = await openSocket("/v1/queue/socket", alice.token);
    await phone.next("waiting");
    const ipad = await openSocket("/v1/queue/socket", alice.token);
    await ipad.next("waiting");
    ipad.ws.close(1000, "bye");
    await vi.waitFor(async () => expect(await kept()).toMatchObject([{ matched: true }, { matched: false }]));

    const now = Date.now();
    await runInDurableObject(queue, (_, state) => state.storage.put("searches", [40, 50, 90, 100, 200].map((s) => ({ waited: s * 1000, matched: true, ended: now }))));
    const waiting = await openSocket("/v1/queue/socket", alice.token);
    expect(await waiting.next("waiting")).toMatchObject({ wait: 90 });
  });
});

describe("notifications", () => {
  it("of a move go to the opponent's devices with turns on when no socket of theirs is open, as 1.x words them", async () => {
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

  it("of a resignation, a draw offered and a draw accepted go to the other player; a draw declined, or a retry, tells nobody", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    await notifies(alice, "a".repeat(64));
    await notifies(bob, "b".repeat(64));
    const game = await startedGame(alice, bob);
    await post(game.code, "draw", bob, { action: "offer" });
    await vi.waitFor(async () => expect(await told(alice)).toEqual(["bob offers a draw."]));
    await post(game.code, "draw", alice, { action: "decline" });
    await post(game.code, "resign", bob);
    await post(game.code, "resign", bob);
    await vi.waitFor(async () => expect(await told(alice)).toEqual(["bob offers a draw.", "bob resigned. You won!"]));

    // Offering while the other's offer stands accepts it: the one who offered first hears.
    const second = await startedGame(alice, bob);
    await post(second.code, "draw", alice, { action: "offer" });
    await vi.waitFor(async () => expect(await told(bob)).toEqual(["alice offers a draw."]));
    await post(second.code, "draw", bob, { action: "offer" });
    await vi.waitFor(async () => expect((await told(alice)).at(-1)).toBe("bob accepted your draw offer."));

    // With the game open, the socket is enough.
    const third = await startedGame(alice, bob);
    const socket = await openSocket(`/v1/games/${third.code}/socket`, alice.token);
    await socket.next("game");
    await post(third.code, "resign", bob);
    await socket.next("over");
    await settle();
    expect(await told(alice)).toHaveLength(3);
    expect(await told(bob)).toEqual(["alice offers a draw."]);
  });

  it("of the move that ends a game tell the other player it is over", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const [loser, winnerName] = mateWinner === "white" ? [alice, "bob"] : [bob, "alice"];
    await notifies(loser, "a".repeat(64));
    const game = await startedGame(alice, bob);
    await playByHTTP(game.code, shortestMate.moves, { white: bob, black: alice });
    const n = shortestMate.moves.length;
    const winnersMoves = mateWinner === "white" ? Math.ceil(n / 2) : Math.floor(n / 2);
    expect(winnersMoves).toBeLessThan(50);
    const expected = [...Array<string>(winnersMoves - 1).fill(`${winnerName} made a move. It's your turn!`), `${winnerName} made a move. The game is over.`];
    // Sorted: each is kept as it is sent, and two sent close together may land either way round.
    await vi.waitFor(async () => expect((await told(loser)).sort()).toEqual(expected.sort()));
  });

  it("call a player without a name 'your opponent', and put any name in as it is", async () => {
    const alice = await devPlayer("alice");
    await notifies(alice, "a".repeat(64));
    const visitor = await guest();
    const game = await startedGame(alice, visitor);
    await post(game.code, "resign", visitor);
    await vi.waitFor(async () => expect(await told(alice)).toEqual(["Your opponent resigned. You won!"]));
    const [push] = (await callJSON<{ payload: unknown }[]>("/v1/dev/pushes", { token: alice.token })).body;
    expect(push.payload).toEqual(newsPayload("resigned", "", game.code));
    expect(newsPayload("turn", "a$&b", game.code).aps.alert).toEqual({ title: "Hex Chess", body: "a$&b made a move. It's your turn!", "loc-key": "%@ made a move. It's your turn!", "loc-args": ["a$&b"] });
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
