// The wire as the app has it (CLOUDFLARE_PLAN.md §7.6): `Tests/Support/Wire` holds an example of each
// request the app sends and each answer and frame it reads, and `Tests/App/WireTests.swift` checks
// the app against the same files. Here, each request is sent as it stands and must be taken, and
// each answer the server gives in the same game must have the example's shape: the same keys, and
// values of the same kinds. If either side drifts, one of the two tests fails.

import { runInDurableObject } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import { fewestPlayers } from "../../src/accounts/today";
import type { GameView } from "../../src/games/match";
import { fewestMatches, type Search } from "../../src/games/outlook";
import { newsPayload, newsWords, type GameNews } from "../../src/push/push";
import { call, callJSON, devPlayer, openSocket } from "./helpers";

type JSONValue = null | boolean | number | string | JSONValue[] | { [key: string]: JSONValue };
const example = (name: string) => {
  const value = env.TEST_WIRE[name];
  if (value === undefined) throw new Error(`no Tests/Support/Wire/${name}.json`);
  return value as JSONValue;
};

/** Fails unless `actual` has `expected`'s shape: an object the same keys, an array items like the
 *  example's first, a value the same kind, a null a null. */
function expectShape(actual: unknown, expected: JSONValue, path = "$"): void {
  if (expected === null) return expect(actual, path).toBeNull();
  if (Array.isArray(expected)) {
    expect(Array.isArray(actual), `${path} is an array`).toBe(true);
    if (expected.length > 0) (actual as unknown[]).forEach((item, i) => expectShape(item, expected[0], `${path}[${i}]`));
    return;
  }
  if (typeof expected === "object") {
    expect(actual !== null && typeof actual === "object" && !Array.isArray(actual), `${path} is an object`).toBe(true);
    const object = actual as Record<string, unknown>;
    expect(Object.keys(object).sort(), `${path}'s keys`).toEqual(Object.keys(expected).sort());
    for (const key of Object.keys(expected)) expectShape(object[key], expected[key], `${path}.${key}`);
    return;
  }
  expect(typeof actual, path).toBe(typeof expected);
}

describe("the wire, as the app has it", () => {
  it("signs in as the app does, and answers as the app reads", async () => {
    const { status, body } = await callJSON("/v1/session", { method: "POST", body: example("session-request") });
    expect(status).toBe(200);
    expectShape(body, example("session-answer"));
  });

  it("changes the profile, the achievements and the device as the app asks", async () => {
    const alice = await devPlayer("alice");
    const me = await callJSON("/v1/me", { method: "PATCH", token: alice.token, body: example("profile-change") });
    expect(me.status).toBe(200);
    expectShape(me.body, example("me"));
    const kept = await callJSON("/v1/me/achievements", { method: "POST", token: alice.token, body: example("achievements-report") });
    expect(kept.body).toEqual(example("achievements-answer"));
    const added = await callJSON("/v1/me/achievements", { method: "POST", token: alice.token, body: example("tally-report") });
    expect(added.body).toEqual(example("tally-answer"));
    const token = "0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9";
    const device = await callJSON(`/v1/me/devices/${token}`, { method: "PUT", token: alice.token, body: example("device-request") });
    expect(device.status).toBe(200);
  });

  it("plays a whole game as the app plays it, and tells it as the app reads it", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const made = await callJSON<GameView>("/v1/games", { method: "POST", token: alice.token });
    expectShape(made.body, example("game-waiting"));
    const socket = await openSocket(`/v1/games/${made.body.code}/socket`, alice.token);
    await socket.next("game");
    await callJSON(`/v1/games/${made.body.code}/join`, { method: "POST", token: bob.token });
    await socket.next("joined");
    // A draw offered before a move is made, which Alice's first move turns down without a word:
    // the socket's `draw` frame, and a game that goes on as if nobody had asked.
    const offer = await call(`/v1/games/${made.body.code}/draw`, { method: "POST", token: bob.token, body: example("draw-request") });
    expect(offer.status).toBe(200);
    await socket.next("draw");

    // The example game, a 1.x game that ends in mate, each move sent as the app sends one.
    const moves = (example("game-over") as { moves: [number, number][] }).moves;
    const request = example("move-request") as { ply: number; move: [number, number] };
    expect(request.move).toEqual(moves[0]);
    // Black first: refused.
    socket.send({ t: "move", ...request });
    await socket.next("refused");
    for (const [ply, move] of moves.entries()) {
      const mover = ply % 2 === 0 ? bob : alice;
      const played = await call(`/v1/games/${made.body.code}/moves`, { method: "POST", token: mover.token, body: { ...request, ply, move } });
      expect(played.status, `move ${ply}`).toBe(200);
    }
    await socket.next("over");
    const end = await call(`/v1/games/${made.body.code}/end`, { method: "POST", token: alice.token, body: example("end-report") });
    expect(end.status).toBe(204);

    const over = await callJSON<GameView>(`/v1/games/${made.body.code}`, { token: alice.token });
    expectShape(over.body, example("game-over"));
    expect(over.body).toMatchObject({ moves, rated: true, end: (example("game-over") as { end: JSONValue }).end });
    for (const frame of example("game-frames") as { t: string }[]) {
      const sent = socket.frames.find((f) => f.t === frame.t);
      expect(sent, `a "${frame.t}" frame`).toBeDefined();
      expectShape(sent, frame as JSONValue, frame.t);
    }

    expectShape((await callJSON("/v1/leaderboard?limit=100", { token: alice.token })).body, example("leaderboard"));
    expectShape((await callJSON(`/v1/players/${bob.player.id}`, { token: alice.token })).body, example("player"));
  });

  it("takes a draw offered and a game given up as the app sends them, and answers as the app reads", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const start = async () => {
      const made = await callJSON<GameView>("/v1/games", { method: "POST", token: alice.token });
      await callJSON(`/v1/games/${made.body.code}/join`, { method: "POST", token: bob.token });
      return `/v1/games/${made.body.code}`;
    };
    const send = (path: string, player: typeof alice, body: unknown) => callJSON<GameView>(path, { method: "POST", token: player.token, body });

    // The example game: two moves, Bob offers, Alice declines, Bob asks again too soon, Alice resigns.
    const resignedExample = example("game-resigned") as { moves: [number, number][]; end: JSONValue };
    const game = await start();
    for (const [ply, move] of resignedExample.moves.entries()) {
      expect((await send(`${game}/moves`, ply % 2 === 0 ? bob : alice, { ply, move })).status).toBe(200);
    }
    const offered = await send(`${game}/draw`, bob, example("draw-request"));
    expect(offered.status).toBe(200);
    expectShape(offered.body, example("game-draw-offered"));
    expect(offered.body).toMatchObject({ status: "playing", drawOffer: "white" });
    const declined = await send(`${game}/draw`, alice, { action: "decline" });
    expect(declined.body).toMatchObject({ status: "playing", drawOffer: null });
    const tooSoon = await send(`${game}/draw`, bob, example("draw-request"));
    expect(tooSoon.status).toBe(409);
    expect(tooSoon.body).toEqual(example("draw-refused"));
    const resigned = await send(`${game}/resign`, alice, example("resign-request"));
    expect(resigned.status).toBe(200);
    expectShape(resigned.body, example("game-resigned"));
    expect(resigned.body).toMatchObject({ status: "over", rated: true, end: resignedExample.end });

    // And a draw agreed before a move.
    const second = await start();
    await send(`${second}/draw`, alice, example("draw-request"));
    const drawn = await send(`${second}/draw`, bob, { action: "accept" });
    expect(drawn.status).toBe(200);
    expectShape(drawn.body, example("game-drawn"));
    expect(drawn.body).toMatchObject({ status: "over", rated: true, end: (example("game-drawn") as { end: JSONValue }).end });
  });

  it("follows a Live Activity as the app asks, and sends it the game as the app reads it", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const made = await callJSON<GameView>("/v1/games", { method: "POST", token: alice.token });
    await callJSON(`/v1/games/${made.body.code}/join`, { method: "POST", token: bob.token });
    const followed = await call(`/v1/games/${made.body.code}/live-activity`, { method: "PUT", token: bob.token, body: example("live-activity-request") });
    expect(followed.status).toBe(204);

    // The example game: Bob plays White and follows it; Alice's moves are sent to him, her mate last.
    const moves = (example("game-over") as { moves: [number, number][] }).moves;
    for (const [ply, move] of moves.entries()) {
      const mover = ply % 2 === 0 ? bob : alice;
      expect((await call(`/v1/games/${made.body.code}/moves`, { method: "POST", token: mover.token, body: { ply, move } })).status).toBe(200);
    }
    type Push = { kind: string; payload: { aps: { event: string; "content-state": { lastMove: number[]; lastUpdated: number } } } };
    const sent = async () => (await callJSON<Push[]>("/v1/dev/pushes", { token: bob.token })).body.filter((p) => p.kind === "liveactivity");
    await expect.poll(async () => (await sent()).length).toBe(moves.length / 2);
    const examples = example("live-activity-pushes") as Record<"update" | "end", { aps: { "content-state": { lastMove: number[] } } }>;
    for (const [event, expected] of Object.entries(examples)) {
      const push = (await sent()).find((p) => p.payload.aps["content-state"].lastMove.join() === expected.aps["content-state"].lastMove.join());
      expect(push, event).toBeDefined();
      expectShape(push!.payload, expected as unknown as JSONValue, event);
      // All but the times, which are now's.
      const { lastUpdated: _, ...state } = push!.payload.aps["content-state"];
      const { lastUpdated: __, ...expectedState } = expected.aps["content-state"] as { lastMove: number[]; lastUpdated?: number };
      expect(push!.payload.aps.event).toBe(event);
      expect(state, event).toEqual(expectedState);
    }
  });

  it("sends only the notifications the app has the words for, each naming its game", () => {
    const pushes = example("pushes") as Record<string, { named: { gameId: string }; unnamed: { gameId: string } }>;
    expect(Object.keys(pushes).sort()).toEqual(Object.keys(newsWords).sort());
    for (const [news, { named, unnamed }] of Object.entries(pushes)) {
      expect(newsPayload(news as GameNews, "alice", named.gameId), news).toEqual(named);
      expect(newsPayload(news as GameNews, "", unnamed.gameId), news).toEqual(unnamed);
    }
  });

  it("pairs Random Match as the app waits for it", async () => {
    // Enough players today, and enough searches before, for the server to say what to expect.
    const [carol, dave] = await Promise.all(["carol", "dave", ...Array.from({ length: fewestPlayers }, (_, i) => `player${i}`)].map((n) => devPlayer(n)));
    await runInDurableObject(env.QUEUE.get(env.QUEUE.idFromName("queue")), (_, state) =>
      state.storage.put("searches", Array<Search>(fewestMatches).fill({ waited: 95_000, matched: true, ended: Date.now() })),
    );
    const first = await openSocket("/v1/queue/socket", carol.token);
    await first.next("waiting");
    await openSocket("/v1/queue/socket", dave.token);
    await first.next("matched");
    const frames = example("queue-frames") as { t: string }[];
    for (const frame of frames) expectShape(first.frames.find((f) => f.t === frame.t), frame as JSONValue, frame.t);
  });
});
