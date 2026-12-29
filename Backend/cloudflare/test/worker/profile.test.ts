// A player's own things (CLOUDFLARE_PLAN.md §4.1): name and flag, achievements, photo in R2, push
// devices, the leaderboard, another player's profile, and deleting the account.

import { createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import { leaderboard, photo } from "../../src/accounts/routes";
import { avatarKey } from "../../src/avatar/avatar";
import { call, callJSON, devPlayer, guest } from "./helpers";

const jpeg = (fill: number, size = 600) => {
  const bytes = new Uint8Array(size).fill(fill);
  bytes.set([0xff, 0xd8, 0xff, 0xe0]);
  return bytes;
};

describe("the player's profile", () => {
  it("takes a new name and flag, and refuses a bad one", async () => {
    const alice = await devPlayer("alice");
    expect((await callJSON("/v1/me", { method: "PATCH", token: alice.token, body: { name: "  Alice B  ", country: "NL" } })).body).toMatchObject({ name: "Alice B", country: "NL" });
    expect(await callJSON("/v1/me", { method: "PATCH", token: alice.token, body: { name: "   " } })).toEqual({ status: 400, body: { error: "badName" } });
    // The leaderboard is for strangers: nobody is shown by a whole email address.
    expect((await callJSON("/v1/me", { method: "PATCH", token: alice.token, body: { name: "alice.b@example.com" } })).body).toMatchObject({ name: "alice.b" });
    expect(await callJSON("/v1/me", { method: "PATCH", token: alice.token, body: { country: "Netherlands" } })).toEqual({ status: 400, body: { error: "badCountry" } });
    expect((await callJSON("/v1/me", { method: "PATCH", token: alice.token, body: { country: "" } })).body).toMatchObject({ country: "" });
  });

  it("keeps every achievement ever sent and the larger counts, so sending twice is harmless", async () => {
    const alice = await devPlayer("alice");
    const send = (body: unknown) => callJSON("/v1/me/achievements", { method: "POST", token: alice.token, body });
    await send({ unlocked: ["hex_machina"], progress: { totalWins: 5, winningOpenings: ["f5", "e4"] } });
    await send({ unlocked: ["hexathon"], progress: { totalWins: 3, winningOpenings: ["d3"] } });
    const { body } = await send({ unlocked: ["hexathon"], progress: { totalWins: 3, winningOpenings: ["d3"] } });
    expect(body).toEqual({ achievements: { hex_machina: true, hexathon: true }, progress: { totalWins: 5, winningOpenings: ["d3", "e4", "f5"] } });
    expect((await callJSON("/v1/me", { token: alice.token })).body).toMatchObject(body as object);
    expect((await send({ unlocked: "hexathon" })).status).toBe(400);
    expect((await send({ unlocked: ["../x"] })).status).toBe(400);
    expect((await send({ progress: { totalWins: -1 } })).status).toBe(400);
  });

  it("adds up the wins of a player's devices, each once", async () => {
    const alice = await devPlayer("alice");
    const [phone, ipad] = [crypto.randomUUID(), crypto.randomUUID()];
    const report = async (totalWins: number, tally?: unknown) =>
      (await callJSON<{ progress: unknown }>("/v1/me/achievements", { method: "POST", token: alice.token, body: { unlocked: [], progress: { totalWins }, ...(tally ? { tally } : {}) } })).body.progress;
    await report(15);
    expect(await report(16, { id: phone, wins: 1 })).toEqual({ totalWins: 16, tallies: { [phone]: 1 } });
    expect(await report(17, { id: ipad, wins: 2 })).toEqual({ totalWins: 18, tallies: { [phone]: 1, [ipad]: 2 } });
    // Again, as after an answer that never arrived.
    const kept = { totalWins: 18, tallies: { [phone]: 1, [ipad]: 2 } };
    expect(await report(17, { id: ipad, wins: 2 })).toEqual(kept);
    expect((await callJSON("/v1/me", { token: alice.token })).body).toMatchObject({ progress: kept });
    // Nobody else hears of any of it.
    const bob = await devPlayer("bob");
    expect(Object.keys((await callJSON<object>(`/v1/players/${alice.player.id}`, { token: bob.token })).body)).not.toContain("progress");
    const refused = await callJSON("/v1/me/achievements", { method: "POST", token: alice.token, body: { tally: { id: "constructor", wins: 1 } } });
    expect(refused).toEqual({ status: 400, body: { error: "badAchievements" } });
  });

  it("keeps an achievement and the win that earned it, sent at once", async () => {
    const alice = await devPlayer("alice");
    const send = (body: unknown) => callJSON("/v1/me/achievements", { method: "POST", token: alice.token, body });
    const phone = crypto.randomUUID();
    await Promise.all([send({ unlocked: ["hexathon"], progress: {} }), send({ unlocked: [], progress: { totalWins: 26 }, tally: { id: phone, wins: 26 } })]);
    expect((await callJSON("/v1/me", { token: alice.token })).body).toMatchObject({ achievements: { hexathon: true }, progress: { totalWins: 26, tallies: { [phone]: 26 } } });
  });

  it("shows another player as `PlayerProfile` does: name, flag, photo, rating, and nothing of theirs", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    await callJSON("/v1/me/achievements", { method: "POST", token: bob.token, body: { unlocked: ["hexathon"] } });
    const { status, body } = await callJSON(`/v1/players/${bob.player.id}`, { token: alice.token });
    expect(status).toBe(200);
    expect(body).toEqual({ id: bob.player.id, name: "bob", country: "", elo: 1000, guest: false, avatar: null, photoURL: null });
    expect((await call("/v1/players/nobody", { token: alice.token })).status).toBe(404);
  });
});

describe("a photo", () => {
  it("is a small JPEG, kept in R2 under a version of its own and served for good", async () => {
    const alice = await devPlayer("alice");
    const first = await callJSON<{ version: string }>("/v1/me/avatar", { method: "PUT", token: alice.token, body: jpeg(1) });
    expect(first.status).toBe(200);
    expect(first.body.version).toMatch(/^[0-9a-f]{16}$/);
    expect((await callJSON("/v1/me", { token: alice.token })).body).toMatchObject({ avatar: first.body.version });

    const photo = await call(`/v1/avatars/${alice.player.id}/${first.body.version}`);
    expect(photo.status).toBe(200);
    expect(photo.headers.get("Content-Type")).toBe("image/jpeg");
    expect(photo.headers.get("Cache-Control")).toContain("immutable");
    expect(new Uint8Array(await photo.arrayBuffer())).toEqual(jpeg(1));

    // A new photo takes the old one's place, in R2 too.
    const second = await callJSON<{ version: string }>("/v1/me/avatar", { method: "PUT", token: alice.token, body: jpeg(2) });
    expect(second.body.version).not.toBe(first.body.version);
    const kept = await env.AVATARS.list({ prefix: `${alice.player.id}/` });
    expect(kept.objects.map((o) => o.key)).toEqual([`${alice.player.id}/${second.body.version}.jpg`]);
  });

  it("refuses what isn't a JPEG, and one too big", async () => {
    const alice = await devPlayer("alice");
    expect((await callJSON("/v1/me/avatar", { method: "PUT", token: alice.token, body: new TextEncoder().encode("<svg/>") })).body).toEqual({ error: "expectedJPEG" });
    expect((await call("/v1/me/avatar", { method: "PUT", token: alice.token, body: jpeg(3, 65 * 1024) })).status).toBe(413);
    expect((await call("/v1/avatars/nobody/0123456789abcdef")).status).toBe(404);
    expect((await call("/v1/avatars/nobody/..%2F..%2Fx")).status).toBe(404);
  });
});

describe("push devices", () => {
  const token = "a".repeat(64);

  it("belong to whoever is signed in on the phone now, and go when the player turns notifications off", async () => {
    const alice = await devPlayer("alice");
    const bob = await devPlayer("bob");
    expect((await callJSON(`/v1/me/devices/${token}`, { method: "PUT", token: alice.token, body: { kind: "apns", sandbox: true, turns: true } })).body).toEqual({ token, kind: "apns", sandbox: true, turns: true });
    await callJSON(`/v1/me/devices/${token}`, { method: "PUT", token: bob.token, body: { kind: "apns", sandbox: false, turns: false } });
    const row = await env.DB.prepare("SELECT player, sandbox, turns FROM devices WHERE token = ?").bind(token).first();
    expect(row).toEqual({ player: bob.player.id, sandbox: 0, turns: 0 });
    // Alice can't remove Bob's.
    expect((await call(`/v1/me/devices/${token}`, { method: "DELETE", token: alice.token })).status).toBe(204);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM devices").first<{ n: number }>()).toEqual({ n: 1 });
    expect((await call(`/v1/me/devices/${token}`, { method: "DELETE", token: bob.token })).status).toBe(204);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM devices").first<{ n: number }>()).toEqual({ n: 0 });
  });

  it("refuses a token that isn't one, or a kind it doesn't know", async () => {
    const alice = await devPlayer("alice");
    expect((await call("/v1/me/devices/short", { method: "PUT", token: alice.token, body: {} })).status).toBe(400);
    expect((await call(`/v1/me/devices/${token}`, { method: "PUT", token: alice.token, body: { kind: "sms" } })).status).toBe(400);
  });
});

describe("the leaderboard", () => {
  it("ranks rated players by rating, the earlier first at a tie, without guests or hidden players, and says where the asker stands", async () => {
    const players = await Promise.all(["ann", "ben", "cat", "dan", "eve"].map((name) => devPlayer(name)));
    const somebody = await guest();
    const ratings: Record<string, number> = { ann: 1100, ben: 1300, cat: 1100, dan: 900, eve: 1500 };
    for (const p of players) await env.DB.prepare("UPDATE players SET elo = ?, created = ? WHERE id = ?").bind(ratings[p.player.name], { ann: 1, cat: 2 }[p.player.name] ?? 3, p.player.id).run();
    await env.DB.prepare("UPDATE players SET hidden = 1 WHERE name = 'eve'").run();

    const { body } = await callJSON<{ rows: { rank: number; name: string; elo: number }[]; me: { rank: number; elo: number } | null }>("/v1/leaderboard?limit=10", { token: players[3].token });
    expect(body.rows.map((r) => [r.rank, r.name, r.elo])).toEqual([
      [1, "ben", 1300],
      [2, "ann", 1100],
      [2, "cat", 1100],
      [4, "dan", 900],
    ]);
    expect(body.me).toEqual({ rank: 4, elo: 900 });
    expect((await callJSON<{ me: unknown }>("/v1/leaderboard?limit=7", { token: somebody.token })).body.me).toBeNull();
  });
});

describe("staging's leaderboard", () => {
  const staging = { ...env, LIVE_DB: env.TEST_LIVE_DB, LIVE_AVATARS: env.TEST_LIVE_AVATARS };
  const version = "0123456789abcdef";

  async function ask<T>(answer: (ctx: ExecutionContext) => Promise<Response>): Promise<{ status: number; body: T }> {
    const ctx = createExecutionContext();
    const response = await answer(ctx);
    const body = (response.headers.get("Content-Type") === "image/jpeg" ? new Uint8Array(await response.arrayBuffer()) : await response.json()) as T;
    await waitOnExecutionContext(ctx);
    return { status: response.status, body };
  }

  it("is production's: its players and ratings, not those of the games tried here", async () => {
    const tester = await devPlayer("tester");
    await env.DB.prepare("UPDATE players SET elo = 2000 WHERE id = ?").bind(tester.player.id).run();
    const add = env.TEST_LIVE_DB.prepare("INSERT INTO players (id, name, elo, created, seen) VALUES (?, ?, ?, 1, 1)");
    await env.TEST_LIVE_DB.batch([add.bind("liveAda", "Ada", 1400), add.bind(tester.player.id, "tester", 1010)]);

    const request = () => new Request("https://staging.test/v1/leaderboard?limit=10");
    const { body } = await ask<{ rows: { name: string; elo: number }[]; me: unknown }>((ctx) => leaderboard(request(), staging, ctx, tester.player.id));
    expect(body.rows.map((r) => [r.name, r.elo])).toEqual([["Ada", 1400], ["tester", 1010]]);
    expect(body.me).toEqual({ rank: 2, elo: 1010 });
    // Someone who has only ever played here has no place on it.
    expect((await ask<{ me: unknown }>((ctx) => leaderboard(request(), staging, ctx, "onlyOnStaging"))).body.me).toBeNull();
  });

  it("shows production's photos, and its own first", async () => {
    await env.TEST_LIVE_AVATARS.put(avatarKey("liveAda", version), jpeg(5));
    await env.TEST_LIVE_AVATARS.put(avatarKey("both", version), jpeg(6));
    await env.AVATARS.put(avatarKey("both", version), jpeg(7));
    const picture = (player: string, settings = staging as typeof env, host = "staging.test") =>
      ask<Uint8Array>((ctx) => photo(new Request(`https://${host}/v1/avatars/${player}/${version}`), settings, ctx, player, version));
    expect((await picture("liveAda")).body).toEqual(jpeg(5));
    expect((await picture("both")).body).toEqual(jpeg(7));
    expect((await picture("nobody")).status).toBe(404);
    // Production has neither, and shows only its own.
    expect((await picture("liveAda", env, "production.test")).status).toBe(404);
  });
});

describe("deleting the account", () => {
  it("takes the player, their ways in, devices and photos, and their token no longer works", async () => {
    const alice = await devPlayer("alice");
    await callJSON("/v1/me/avatar", { method: "PUT", token: alice.token, body: jpeg(4) });
    await callJSON(`/v1/me/devices/${"b".repeat(64)}`, { method: "PUT", token: alice.token, body: {} });
    expect((await call("/v1/me", { method: "DELETE", token: alice.token })).status).toBe(204);
    expect((await call("/v1/me", { token: alice.token })).status).toBe(401);
    for (const table of ["players", "identities", "devices"]) {
      expect(await env.DB.prepare(`SELECT COUNT(*) AS n FROM ${table}`).first<{ n: number }>(), table).toEqual({ n: 0 });
    }
    expect((await env.AVATARS.list()).objects).toEqual([]);
    // The same Game Center player (here, the same dev name) starts again from nothing.
    expect((await devPlayer("alice", alice.device)).happened).toBe("new");
  });
});
