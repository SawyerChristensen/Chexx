// wrangler.toml, read as text: what must never go live.

import { readdirSync, readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const toml = readFileSync(new URL("../../wrangler.toml", import.meta.url), "utf8");
const lines = toml.split("\n").filter((line) => !line.trim().startsWith("#"));

describe("src/index.ts", () => {
  // workerd refuses to start a Worker whose main module exports anything but handlers and classes;
  // the tests' runtime doesn't mind, so only `wrangler dev` or a deploy would notice.
  it("exports only the handlers and the Durable Object classes", () => {
    const index = readFileSync(new URL("../../src/index.ts", import.meta.url), "utf8");
    const exported = index.split("\n").filter((line) => line.startsWith("export "));
    expect(exported).toEqual([
      'export { GameObject } from "./durable/game-object";',
      'export { MatchmakingObject } from "./durable/matchmaking-object";',
      "export default {",
    ]);
  });
});

describe("wrangler.toml", () => {
  it("never sets DEV_AUTH, which lets anyone sign in as anyone", () => {
    expect(lines.some((line) => /DEV_AUTH/.test(line))).toBe(false);
  });

  it("holds no secret", () => {
    for (const secret of ["SESSION_SECRET", "APNS_KEY ", "APNS_KEY=", "PLAY_GAMES_CLIENT_SECRET", "GOOGLE_SERVICE_KEY", "PRIVATE KEY"]) {
      expect(lines.some((line) => line.replace(/\s+/g, " ").includes(secret)), secret).toBe(false);
    }
  });

  it("gives every rate limit a namespace of its own", () => {
    const ids = [...toml.matchAll(/namespace_id = "(\d+)"/g)].map((m) => m[1]);
    expect(ids.length).toBe(8);
    expect(new Set(ids).size).toBe(ids.length);
  });

  it("starts in shadow mode, in production and staging", () => {
    expect([...toml.matchAll(/^SHADOW_MODE = "true"$/gm)].length).toBe(2);
  });

  it("syncs 1.x players nightly in production only: staging imports nobody", () => {
    const [production, staging] = toml.split("[env.staging]");
    expect(production).toMatch(/^LEGACY_SYNC = "true"$/m);
    expect(staging).toMatch(/^LEGACY_SYNC = "false"$/m);
  });

  it("gives staging production's players and photos, for its leaderboard alone to read", () => {
    const [production, staging] = toml.split("[env.staging]");
    expect(production).not.toMatch(/^binding = "LIVE_/m);
    const id = /database_id = "([^"]+)"/.exec(production)![1];
    const bucket = /bucket_name = "([^"]+)"/.exec(production)![1];
    expect(staging).toContain(`binding = "LIVE_DB"\ndatabase_name = "hexchess"\ndatabase_id = "${id}"`);
    expect(staging).toContain(`binding = "LIVE_AVATARS"\nbucket_name = "${bucket}"`);
    // The import takes the first bucket and `DB`: staging's own must come first.
    expect(/bucket_name = "([^"]+)"/.exec(staging)![1]).toBe("hexchess-avatars-staging");

    // The Worker's code names them in two lines, each a read.
    const source = new URL("../../src/", import.meta.url);
    const uses = readdirSync(source, { recursive: true, encoding: "utf8" })
      .filter((name) => name.endsWith(".ts") && name !== "env.ts")
      .flatMap((name) => readFileSync(new URL(name, source), "utf8").split("\n").filter((line) => line.includes("LIVE_")).map((line) => `${name}: ${line.trim()}`));
    expect(uses).toEqual([
      "accounts/routes.ts: const object = (await env.AVATARS.get(avatarKey(player, version))) ?? (await env.LIVE_AVATARS?.get(avatarKey(player, version)));",
      "accounts/routes.ts: const db = env.LIVE_DB ?? env.DB;",
    ]);
  });

  it("keeps .dev.vars, and the export and import's files, out of git", () => {
    const ignored = readFileSync(new URL("../../.gitignore", import.meta.url), "utf8").split("\n");
    expect(ignored).toContain(".dev.vars");
    expect(ignored).toContain("import/");
  });
});
