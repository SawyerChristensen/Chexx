// The Worker's front door (CLOUDFLARE_PLAN.md §4): health, status, old apps told to update, tokens,
// and the nightly sweep.

import { env } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { sweep } from "../../src/accounts/sweep";
import { call, callJSON, devPlayer, guest } from "./helpers";

afterEach(() => vi.restoreAllMocks());

describe("the front door", () => {
  it("GET /v1/health answers ok when D1 and a game object do", async () => {
    const response = await call("/v1/health");
    expect(response.status).toBe(200);
    expect(await response.text()).toBe("ok");
  });

  it("GET /v1/status says the oldest app served", async () => {
    expect(await callJSON("/v1/status")).toEqual({ status: 200, body: { minimum: "2.0" } });
  });

  it("tells an app older than MINIMUM_CLIENT to update, whatever it asks, and lets 2.0 and later in", async () => {
    for (const client of ["iOS/1.3.2 (40)", "Android/1.9 (3)"]) {
      expect(await callJSON("/v1/session", { method: "POST", body: {}, headers: { "X-HexChess-Client": client } })).toEqual({ status: 426, body: { error: "updateRequired", minimum: "2.0" } });
      expect((await call("/v1/me", { headers: { "X-HexChess-Client": client } })).status).toBe(426);
    }
    for (const client of ["iOS/2.0 (1)", "macOS/2.0.1 (7)", "iOS/2.1 (12)"]) {
      expect((await call("/v1/me", { headers: { "X-HexChess-Client": client } })).status).toBe(401);
    }
  });

  it("wants a token for everything a player owns, and a good one", async () => {
    expect(await callJSON("/v1/me")).toEqual({ status: 401, body: { error: "signIn" } });
    expect((await callJSON("/v1/me", { token: "made.up" })).status).toBe(401);
    const alice = await devPlayer("alice");
    expect((await callJSON("/v1/me", { token: alice.token })).body).toMatchObject({ id: alice.player.id, name: "alice" });
    const [body, signature] = alice.token.split(".");
    expect((await callJSON("/v1/me", { token: `${body}x.${signature}` })).status).toBe(401);
  });

  it("answers an unknown route 404", async () => {
    const alice = await devPlayer("alice2");
    expect((await call("/v1/nothing", { token: alice.token })).status).toBe(404);
    expect((await call("/v1/games/ABCDEF/nothing", { token: alice.token })).status).toBe(404);
  });

  it("opens /v1/dev/ only where DEV_AUTH is on", async () => {
    const alice = await devPlayer("alice3");
    expect((await callJSON("/v1/dev/pushes", { token: alice.token })).body).toEqual([]);
  });
});

describe("the nightly sweep", () => {
  it("removes guests nobody has used for 180 days, and nobody with a rating", async () => {
    const old = await guest();
    const recent = await guest();
    const rated = await devPlayer("old-timer");
    const day = 24 * 60 * 60 * 1000;
    await env.DB.prepare("UPDATE players SET seen = ? WHERE id IN (?, ?)").bind(Date.now() - 181 * day, old.player.id, rated.player.id).run();

    const { guests } = await sweep(env, Date.now());

    expect(guests).toBe(1);
    const left = await env.DB.prepare("SELECT id FROM players").all<{ id: string }>();
    const ids = left.results.map((r) => r.id);
    expect(ids).not.toContain(old.player.id);
    expect(ids).toContain(recent.player.id);
    expect(ids).toContain(rated.player.id);
    const ways = await env.DB.prepare("SELECT COUNT(*) AS n FROM identities WHERE player = ?").bind(old.player.id).first<{ n: number }>();
    expect(ways?.n).toBe(0);
    // The device signs in again as a new guest.
    const again = await guest(old.device);
    expect(again.happened).toBe("new");
  });
});
