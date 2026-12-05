// Online games against the real `GameObject` (CLOUDFLARE_PLAN.md §2.2, §4, §5): whole games over
// sockets and over HTTP, the 1.x games replayed through the server, ratings worked out by the
// server (§5.1) with decision C10's limits, and shadow mode. Random Match, push, the alarms and
// eviction are in lifecycle.test.ts.

import { env } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { rating } from "../../src/games/elo";
import type { GameView } from "../../src/games/match";
import { call, callJSON, devPlayer, guest, openSocket } from "./helpers";
import { elo, gameObject, mateWinner, newGame, playByHTTP, replayable, shortestMate, startedGame, wire } from "./play";

afterEach(() => vi.restoreAllMocks());

describe("making and joining a game", () => {
  it("the server picks a six-letter code and seats the maker as Black; the one who joins is White", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const made = await newGame(alice);
    expect(made).toMatchObject({ status: "waiting", random: false, black: { id: alice.player.id, name: "alice", rating: 1000 }, white: null, moves: [] });
    expect(made.code).toMatch(/^[A-Z]{6}$/);
    const joined = await callJSON<GameView>(`/v1/games/${made.code.toLowerCase()}/join`, { method: "POST", token: bob.token });
    expect(joined.body).toMatchObject({ status: "playing", toMove: "white", white: { id: bob.player.id }, black: { id: alice.player.id } });
    expect((await callJSON(`/v1/games/${made.code}`, { token: alice.token })).body).toMatchObject({ status: "playing" });
  });

  it("joining your own game is a resume; a third player finds it full; a code nobody uses is 404", async () => {
    const [alice, bob, cat] = await Promise.all(["alice", "bob", "cat"].map((n) => devPlayer(n)));
    const game = await newGame(alice);
    expect((await callJSON(`/v1/games/${game.code}/join`, { method: "POST", token: alice.token })).body).toMatchObject({ status: "waiting" });
    await callJSON(`/v1/games/${game.code}/join`, { method: "POST", token: bob.token });
    expect((await callJSON(`/v1/games/${game.code}/join`, { method: "POST", token: bob.token })).body).toMatchObject({ status: "playing" });
    expect(await callJSON(`/v1/games/${game.code}/join`, { method: "POST", token: cat.token })).toEqual({ status: 409, body: { error: "full" } });
    expect((await call("/v1/games/QQQQQQ", { token: cat.token })).status).toBe(404);
    expect((await call("/v1/games/QQQQQQ/join", { method: "POST", token: cat.token })).status).toBe(404);
  });

  it("a game nobody joined can be left, and is gone; a started one can't, and nobody else's", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const waiting = await newGame(alice);
    expect((await call(`/v1/games/${waiting.code}`, { method: "DELETE", token: bob.token })).status).toBe(403);
    expect((await call(`/v1/games/${waiting.code}`, { method: "DELETE", token: alice.token })).status).toBe(204);
    expect((await call(`/v1/games/${waiting.code}`, { token: alice.token })).status).toBe(404);
    const started = await startedGame(alice, bob);
    expect(await callJSON(`/v1/games/${started.code}`, { method: "DELETE", token: alice.token })).toEqual({ status: 409, body: { error: "started" } });
  });
});

describe("a whole game", () => {
  it("over sockets: each move reaches both, and the end carries the ratings the server worked out", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    const black = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    const white = await openSocket(`/v1/games/${game.code}/socket`, bob.token);
    expect(await black.next("game")).toMatchObject({ game: { code: game.code, status: "playing", moves: [] } });
    await white.next("game");

    for (const [ply, move] of shortestMate.moves.entries()) {
      (ply % 2 === 0 ? white : black).send({ t: "move", ply, move });
      expect(await black.next("move")).toEqual({ t: "move", ply, move });
      expect(await white.next("move")).toEqual({ t: "move", ply, move });
    }
    const over = await white.next("over");
    const winner = mateWinner === "black" ? alice : bob;
    const loser = mateWinner === "black" ? bob : alice;
    const won = rating(1000, 1000, 1);
    const lost = rating(1000, 1000, 0);
    expect(over).toMatchObject({ outcome: { kind: "checkmate", winner: mateWinner, ply: shortestMate.moves.length }, rated: true });
    expect(await black.next("over")).toEqual(over);
    expect(await elo(winner.player.id)).toBe(won);
    expect(await elo(loser.player.id)).toBe(lost);
    expect(won).toBe(1016);
    const result = await env.DB.prepare("SELECT outcome, winner, rated, applied FROM results").first();
    expect(result).toEqual({ outcome: "checkmate", winner: mateWinner, rated: 1, applied: 1 });
    // The game is over: no more moves.
    white.send({ t: "move", ply: shortestMate.moves.length, move: wire("e4", "e5") });
    expect(await white.next("refused")).toMatchObject({ reason: "notPlaying" });
  });

  it("refuses over the socket a move out of turn, and plays a retry once", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    const black = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    const white = await openSocket(`/v1/games/${game.code}/socket`, bob.token);
    black.send({ t: "move", ply: 0, move: wire("e7", "e6") });
    expect(await black.next("refused")).toEqual({ t: "refused", ply: 0, reason: "notYourTurn" });
    white.send({ t: "move", ply: 0, move: wire("e4", "e5") });
    white.send({ t: "move", ply: 0, move: wire("e4", "e5") });
    await black.next("move");
    black.send({ t: "move", ply: 1, move: wire("e7", "e6") });
    await white.next("move");
    await white.next("move");
    expect((await callJSON<GameView>(`/v1/games/${game.code}`, { token: alice.token })).body.moves).toEqual([wire("e4", "e5"), wire("e7", "e6")]);
    // Ping is answered without the game.
    white.ws.send(JSON.stringify({ t: "ping" }));
    expect(await white.next("pong")).toEqual({ t: "pong" });
  });

  it("only its two players may open a game's socket", async () => {
    const [alice, bob, cat] = await Promise.all(["alice", "bob", "cat"].map((n) => devPlayer(n)));
    const game = await startedGame(alice, bob);
    expect((await call(`/v1/games/${game.code}/socket`, { token: cat.token, headers: { Upgrade: "websocket" } })).status).toBe(403);
    expect((await call(`/v1/games/${game.code}/socket`, { token: cat.token, headers: { Upgrade: "websocket", "X-Player-Id": alice.player.id } })).status).toBe(403);
    expect((await call(`/v1/games/${game.code}/socket`, { token: alice.token })).status).toBe(426);
  });

  it("over HTTP, for when the socket is closed: the same game, the same refusals", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    expect(await callJSON(`/v1/games/${game.code}/moves`, { method: "POST", token: alice.token, body: { ply: 0, move: wire("e7", "e6") } })).toEqual({ status: 409, body: { error: "refused", ply: 0, reason: "notYourTurn" } });
    expect((await callJSON(`/v1/games/${game.code}/moves`, { method: "POST", token: bob.token, body: { ply: 0, move: "e4e5" } })).body).toMatchObject({ reason: "unreadable" });
    const end = await playByHTTP(game.code, shortestMate.moves, { white: bob, black: alice });
    expect(end).toMatchObject({ status: "over", end: { kind: "checkmate", winner: mateWinner }, rated: true });
  });

  it("every 1.x game that replays by the rules ends on the server as 1.x saw it", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const ends: Record<string, string[]> = { checkmate: ["checkmate"], stalemate: ["stalemate"], threefold: ["repetition"], fiftyMove: ["quietMoveLimit"], ongoing: ["playing"], check: ["playing"] };
    expect(replayable.length).toBeGreaterThan(150);
    // Straight to each game's object, as the socket does: by HTTP this many moves would trip the
    // per-player rate limit, as it should. Each game is its own object, so they run side by side.
    const replay = async (fixture: (typeof replayable)[number], index: number) => {
      const code = `REPLAY${String.fromCharCode(65 + Math.floor(index / 26), 65 + (index % 26))}`.slice(-6);
      const stub = gameObject(code);
      expect(await stub.create(crypto.randomUUID(), code, alice.player.id, bob.player.id)).not.toBeNull();
      for (const [ply, move] of fixture.moves.entries()) {
        const answer = await stub.move(ply % 2 === 0 ? bob.player.id : alice.player.id, ply, move);
        expect("game" in answer, `game ${index}, ply ${ply}: ${JSON.stringify(answer)}`).toBe(true);
      }
      const end = (await stub.view())!;
      expect(ends[fixture.status], `game ${index}`).toContain(end.end?.kind ?? end.status);
      expect(end.moves).toEqual(fixture.moves);
    };
    for (let i = 0; i < replayable.length; i += 25) await Promise.all(replayable.slice(i, i + 25).map((fixture, j) => replay(fixture, i + j)));
  }, 120_000);
});

describe("ratings (decision C10)", () => {
  it("a game against a guest moves nobody's rating", async () => {
    const alice = await devPlayer("alice");
    const visitor = await guest();
    const game = await startedGame(alice, visitor);
    const end = await playByHTTP(game.code, shortestMate.moves, { white: visitor, black: alice });
    expect(end).toMatchObject({ status: "over", rated: false, ratings: null });
    expect(await elo(alice.player.id)).toBe(1000);
    expect(await elo(visitor.player.id)).toBeNull();
  });

  it("the same two players get three rated games a day, whoever made them", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const rated: boolean[] = [];
    for (let i = 0; i < 4; i++) {
      const [black, white] = i % 2 === 0 ? [alice, bob] : [bob, alice];
      const game = await startedGame(black, white);
      rated.push((await playByHTTP(game.code, shortestMate.moves, { white, black })).rated === true);
    }
    expect(rated).toEqual([true, true, true, false]);
    // Each counted game moved both ratings from where the last left them.
    const count = await env.DB.prepare("SELECT COUNT(*) AS n FROM results WHERE rated = 1").first<{ n: number }>();
    expect(count?.n).toBe(3);
    expect((await elo(alice.player.id))! + (await elo(bob.player.id))!).toBe(2000);
  });

  it("the ratings in the seats are those as the game started", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    await env.DB.prepare("UPDATE players SET elo = 1200 WHERE id = ?").bind(alice.player.id).run();
    const game = await startedGame(alice, bob);
    expect(game.black?.rating).toBe(1200);
    const end = await playByHTTP(game.code, shortestMate.moves, { white: bob, black: alice });
    const blackScore = mateWinner === "black" ? 1 : 0;
    expect(end.ratings).toEqual({
      black: { before: 1200, after: rating(1200, 1000, blackScore) },
      white: { before: 1000, after: rating(1000, 1200, 1 - blackScore) },
    });
  });
});

describe("shadow mode (wrangler.toml starts with it on)", () => {
  it("plays an illegal move all the same, records it, and the game is unrated", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    const after = await callJSON<GameView>(`/v1/games/${game.code}/moves`, { method: "POST", token: bob.token, body: { ply: 0, move: wire("e4", "e7") } });
    expect(after.body.moves).toEqual([wire("e4", "e7")]);
    const disagreements = await env.DB.prepare("SELECT code, ply, kind FROM disagreements").all();
    expect(disagreements.results).toEqual([{ code: game.code, ply: 1, kind: "illegalMove" }]);
  });

  it("an app that saw another end takes back the ratings", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    const end = await playByHTTP(game.code, shortestMate.moves, { white: bob, black: alice });
    expect(end.rated).toBe(true);
    // The same end changes nothing.
    expect((await call(`/v1/games/${game.code}/end`, { method: "POST", token: alice.token, body: { ply: shortestMate.moves.length, outcome: `checkmate ${mateWinner}` } })).status).toBe(204);
    expect(await elo(alice.player.id)).not.toBe(1000);
    // Another does.
    const socket = await openSocket(`/v1/games/${game.code}/socket`, alice.token);
    await socket.next("game");
    socket.send({ t: "end", ply: shortestMate.moves.length, outcome: "stalemate white" });
    expect(await socket.next("over")).toMatchObject({ rated: false, ratings: null });
    expect(await elo(alice.player.id)).toBe(1000);
    expect(await elo(bob.player.id)).toBe(1000);
    expect(await env.DB.prepare("SELECT rated, voided FROM results").first()).toEqual({ rated: 0, voided: 1 });
    expect((await env.DB.prepare("SELECT kind FROM disagreements").first())?.kind).toBe("endReport");
  });

  it("an app that saw an end the server didn't ends the game, disputed and unrated", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    const game = await startedGame(alice, bob);
    await playByHTTP(game.code, shortestMate.moves.slice(0, 4), { white: bob, black: alice });
    await call(`/v1/games/${game.code}/end`, { method: "POST", token: bob.token, body: { ply: 4, outcome: "checkmate white" } });
    expect((await callJSON<GameView>(`/v1/games/${game.code}`, { token: bob.token })).body).toMatchObject({ status: "over", end: { kind: "disputed" }, rated: false });
  });
});
