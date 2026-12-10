// The Lock Screen's Live Activity, kept up to date from here (push/live.ts): a player's phone that
// is locked has put the app to sleep, so after each move the other player makes, their activity is
// sent the board, and at the end the result. Without an APNs key what would have been sent is kept
// for `GET /v1/dev/pushes`, kind `liveactivity`.

import { describe, expect, it } from "vitest";
import { Match } from "../../src/games/match";
import { sendPush } from "../../src/push/apns";
import { liveGame, livePayload, resultLasts } from "../../src/push/live";
import { Game } from "../../src/rules/game";
import { decodeMove } from "../../src/rules/hexpgn";
import { call, callJSON, devPlayer, guest, type Session } from "./helpers";
import { mateWinner, playByHTTP, shortestMate, startedGame, wire } from "./play";

interface Kept {
  token: string;
  payload: { aps: { timestamp: number; event: string; "content-state": Record<string, unknown>; "dismissal-date"?: number } };
}

/** The Live Activity pushes kept for `player`, oldest first. */
async function kept(player: Session): Promise<Kept[]> {
  const all = (await callJSON<(Kept & { kind: string })[]>("/v1/dev/pushes", { token: player.token })).body;
  return all.filter((push) => push.kind === "liveactivity");
}

const token = (digit: string) => digit.repeat(160);
const follow = (code: string, player: Session, body: unknown) => call(`/v1/games/${code}/live-activity`, { method: "PUT", token: player.token, body });
const post = (code: string, action: string, player: Session, body?: unknown) => callJSON(`/v1/games/${code}/${action}`, { method: "POST", token: player.token, body });
/** Long enough for a push that is coming to have been kept. */
const settle = () => new Promise((resolve) => setTimeout(resolve, 100));

/** The board after `moves`, as the server writes it. */
function boardAfter(moves: [number, number][]): string {
  const game = new Game();
  for (const move of moves) game.play(decodeMove(move, game.sideToMove)!);
  return game.letters();
}

describe("a Live Activity", () => {
  it("is sent the board after each of the opponent's moves, socket or not, and never after the player's own", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const game = await startedGame(alice, bob);
    expect((await follow(game.code, alice, { token: token("a"), sandbox: true, opponentName: "Bob" })).status).toBe(204);
    const moves = [wire("e4", "e5"), wire("e7", "e6"), wire("f5", "f6")];

    await playByHTTP(game.code, moves.slice(0, 1), { white: bob, black: alice });
    await expect.poll(async () => (await kept(alice)).length).toBe(1);
    const [first] = await kept(alice);
    expect(first.token).toBe(token("a"));
    expect(first.payload.aps.event).toBe("update");
    expect(first.payload.aps["content-state"]).toEqual({
      variant: "glinski",
      opponentName: "Bob",
      playsWhite: false,
      whiteToMove: false,
      board: boardAfter(moves.slice(0, 1)),
      lastMove: moves[0],
      lastUpdated: expect.any(Number),
    });
    // Seconds since 2001, as Foundation reads a date.
    const seconds = first.payload.aps["content-state"].lastUpdated as number;
    expect(Math.abs(seconds + 978_307_200 - first.payload.aps.timestamp)).toBeLessThan(2);

    // Her own move she saw as she made it; Bob follows nothing.
    await playByHTTP(game.code, moves.slice(0, 2), { white: bob, black: alice }, 1);
    await settle();
    expect(await kept(alice)).toHaveLength(1);
    expect(await kept(bob)).toHaveLength(0);

    await playByHTTP(game.code, moves, { white: bob, black: alice }, 2);
    await expect.poll(async () => (await kept(alice)).length).toBe(2);
    expect((await kept(alice))[1].payload.aps["content-state"]).toMatchObject({ board: boardAfter(moves), lastMove: moves[2], whiteToMove: false });
  });

  it("is told how the game ended and keeps it a while, then is forgotten", async () => {
    const [alice, bob] = await Promise.all(["alice", "bob"].map((n) => devPlayer(n)));
    const resigned = await startedGame(alice, bob);
    await follow(resigned.code, alice, { token: token("a"), sandbox: true, opponentName: "bob" });
    await post(resigned.code, "resign", bob);
    await expect.poll(async () => (await kept(alice)).length).toBe(1);
    const [end] = await kept(alice);
    expect(end.payload.aps).toMatchObject({ event: "end", "content-state": { result: "won", ending: "Resignation", lastMove: [] } });
    expect(end.payload.aps["dismissal-date"]).toBe(end.payload.aps.timestamp + resultLasts);
    // Over, it has nothing more to show: following it again keeps nothing.
    expect((await follow(resigned.code, alice, { token: token("a"), sandbox: true, opponentName: "bob" })).status).toBe(204);

    const drawn = await startedGame(alice, bob);
    await follow(drawn.code, bob, { token: token("b"), sandbox: false, opponentName: "alice" });
    await post(drawn.code, "draw", bob, { action: "offer" });
    await settle();
    expect(await kept(bob)).toHaveLength(0);
    await post(drawn.code, "draw", alice, { action: "accept" });
    await expect.poll(async () => (await kept(bob)).length).toBe(1);
    expect((await kept(bob))[0].payload.aps).toMatchObject({ event: "end", "content-state": { result: "drawn", ending: "Agreement", playsWhite: true } });

    const [loser, winner] = mateWinner === "white" ? [alice, bob] : [bob, alice];
    const mated = await startedGame(alice, bob);
    await follow(mated.code, loser, { token: token("c"), sandbox: true, opponentName: "them" });
    const before = (await kept(loser)).length;
    await playByHTTP(mated.code, shortestMate.moves, { white: bob, black: alice });
    const winnersMoves = mateWinner === "white" ? Math.ceil(shortestMate.moves.length / 2) : Math.floor(shortestMate.moves.length / 2);
    await expect.poll(async () => (await kept(loser)).length).toBe(before + winnersMoves);
    const last = (await kept(loser)).find((push) => push.token === token("c") && push.payload.aps.event === "end");
    expect(last?.payload.aps["content-state"]).toMatchObject({ result: "lost", ending: "Checkmate", board: boardAfter(shortestMate.moves) });
    expect(typeof last?.payload.aps["content-state"].check).toBe("number");
    // A resignation after the end is refused, and nothing more is sent.
    await post(mated.code, "resign", winner);
    await settle();
    expect((await kept(loser)).length).toBe(before + winnersMoves);
  });

  it("is followed only by a player in the game, with a token and a name", async () => {
    const [alice, bob, carol] = await Promise.all(["alice", "bob", "carol"].map((n) => devPlayer(n)));
    const game = await startedGame(alice, bob);
    const body = { token: token("a"), sandbox: true, opponentName: "bob" };
    expect((await follow(game.code, carol, body)).status).toBe(403);
    expect((await follow("ZZZZZZ", alice, body)).status).toBe(404);
    expect((await follow(game.code, alice, { ...body, token: "A".repeat(160) })).status).toBe(400);
    expect((await follow(game.code, alice, { ...body, token: "a".repeat(32) })).status).toBe(400);
    expect((await follow(game.code, alice, { token: token("a"), sandbox: true })).status).toBe(400);
    expect((await follow(game.code, alice, { ...body, opponentName: "x".repeat(201) })).status).toBe(400);
    // A guest's activity is followed as anyone's.
    const visitor = await guest();
    const second = await startedGame(alice, visitor);
    expect((await follow(second.code, visitor, body)).status).toBe(204);
  });

  it("goes to APNs as a Live Activity's push, on the app's topic for them", async () => {
    const pair = (await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
    const pkcs8 = new Uint8Array((await crypto.subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
    const key = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...pkcs8))}\n-----END PRIVATE KEY-----`;
    const config = { key, keyId: "LIVEKEY001", teamId: "TEAM000001", topic: "SawyerChristensen.Chexx" };
    const sent: { url: string; headers: Headers; body: unknown }[] = [];
    const fetcher = (async (url: string, init: RequestInit) => {
      sent.push({ url, headers: new Headers(init.headers), body: JSON.parse(init.body as string) });
      return new Response(null, { status: 200 });
    }) as unknown as typeof fetch;
    const now = 1_800_000_000_000;
    const payload = livePayload({ variant: "glinski", opponentName: "Sam", playsWhite: true, whiteToMove: true, board: ".", lastMove: [], lastUpdated: 0 }, now);
    const result = await sendPush(config, { token: token("d"), sandbox: false }, { type: "liveactivity", payload, lasts: 60, priority: 10 }, now, fetcher);
    expect(result).toBe("sent");
    expect(sent[0].url).toBe(`https://api.push.apple.com/3/device/${token("d")}`);
    expect(sent[0].headers.get("apns-push-type")).toBe("liveactivity");
    expect(sent[0].headers.get("apns-topic")).toBe("SawyerChristensen.Chexx.push-type.liveactivity");
    expect(sent[0].body).toEqual({ aps: { timestamp: now / 1000, event: "update", "content-state": payload.aps["content-state"] } });

    // A notification keeps the app's own topic.
    await sendPush(config, { token: token("d"), sandbox: true }, { payload: {}, lasts: 60, priority: 10 }, now, fetcher);
    expect(sent[1].headers.get("apns-push-type")).toBe("alert");
    expect(sent[1].headers.get("apns-topic")).toBe("SawyerChristensen.Chexx");
  });

  it("is left as it was by an end the app has no words for: a game nobody moved in for 90 days", () => {
    const seat = (id: string) => ({ id, name: id, country: "", avatar: null, rating: 1000 });
    const match = Match.waiting("game-1", "ABCDEF", seat("bea"), 0);
    match.start(seat("wes"), seat("bea"), 1);
    expect(liveGame(match, "white", "bea", 2)).toMatchObject({ playsWhite: true, whiteToMove: true, lastMove: [] });
    match.abandon(3);
    expect(liveGame(match, "white", "bea", 4)).toBeNull();
  });
});
