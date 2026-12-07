// Signing in and linking against a real local D1 (CLOUDFLARE_PLAN.md §3): the 16 cases of
// `Tests/App/GameCenterAccountTests.swift`, now the server's, each through `POST /v1/session` with a
// Game Center signature made with the test's certificate; decision C15 (a Google account that has an
// account of its own is merged in, not refused); and bringing a 1.x player back with Apple, Google
// or the claim on first launch. The claim's reads of Firestore are test/worker/legacy.test.ts's.

import { env } from "cloudflare:workers";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { deviceSubject } from "../../src/auth/device";
import { appleProof, callJSON, firebaseToken, gameCenterProof, googleProof, guest, newDevice, signIn, standInForTheWorld, type Session } from "./helpers";

const longAgo = 1_700_000_000_000;
const lately = 1_790_000_000_000;
const P = "T:player";

interface Seed {
  name?: string;
  country?: string;
  elo?: number | null;
  achievements?: Record<string, boolean>;
  progress?: { totalWins?: number; winningOpenings?: string[] };
  created?: number;
  ways?: [string, string][];
  /** A device this account is signed in on. */
  device?: string;
}

/** An account as the 1.x import or an earlier sign-in left it. */
async function seed(id: string, s: Seed = {}): Promise<void> {
  const ways = [...(s.ways ?? [])];
  if (s.device) ways.push(["device", await deviceSubject(s.device)]);
  await env.DB.batch([
    env.DB.prepare("INSERT INTO players (id, name, country, elo, achievements, progress, created, seen) VALUES (?, ?, ?, ?, ?, ?, ?, ?)").bind(
      id,
      s.name ?? "",
      s.country ?? "",
      s.elo === undefined ? 1000 : s.elo,
      JSON.stringify(s.achievements ?? {}),
      JSON.stringify(s.progress ?? {}),
      s.created ?? longAgo,
      s.created ?? longAgo,
    ),
    ...ways.map(([kind, subject]) => env.DB.prepare("INSERT INTO identities (kind, subject, player, added) VALUES (?, ?, ?, ?)").bind(kind, subject, id, s.created ?? longAgo)),
  ]);
}

async function exists(id: string): Promise<boolean> {
  return (await env.DB.prepare("SELECT 1 FROM players WHERE id = ?").bind(id).first()) !== null;
}

const gameCenter = (device: string, alias = "Hexie", player = P) => gameCenterProof(player, alias).then((proof) => signIn(device, proof));

beforeEach(() => {
  standInForTheWorld();
});
afterEach(() => vi.restoreAllMocks());

describe("Game Center (GameCenterAccountTests, on the server)", () => {
  it("a guest becomes the Game Center player, under their alias", async () => {
    const before = await guest();
    const after = await gameCenter(before.device);
    expect(after.status).toBe(200);
    expect(after.happened).toBe("linked");
    expect(after.player).toMatchObject({ id: before.player.id, name: "Hexie", guest: false, elo: 1000, identities: ["gamecenter"] });
  });

  it("an Apple account keeps everything and loses Apple", async () => {
    const device = newDevice();
    await seed("apple", { name: "Ana", country: "PL", elo: 1300, achievements: { hex_machina: true }, ways: [["apple", "a.1"]], device });
    const after = await gameCenter(device);
    expect(after.player).toMatchObject({ id: "apple", identities: ["gamecenter"], elo: 1300, country: "PL", achievements: { hex_machina: true } });
    // Signing in with Apple no longer leads anywhere.
    expect((await signIn(newDevice(), await appleProof("a.1"))).status).toBe(404);
  });

  it("a 1.x name gives way to the Game Center name", async () => {
    const device = newDevice();
    await seed("apple", { name: "Ana", elo: 1300, ways: [["apple", "a.2"]], device });
    expect((await gameCenter(device)).player.name).toBe("Hexie");
  });

  it("a new player is named after their alias, and still is at the next launch", async () => {
    const device = newDevice();
    const first = await gameCenter(device);
    expect(first).toMatchObject({ happened: "new", player: { name: "Hexie", elo: 1000 } });
    expect((await signIn(device)).player).toMatchObject({ id: first.player.id, name: "Hexie" });
  });

  it("a new alias renames the player", async () => {
    const device = newDevice();
    await gameCenter(device);
    expect((await gameCenter(device, "Hexagon")).player.name).toBe("Hexagon");
  });

  it("a name changed elsewhere gives way at the next Game Center sign-in", async () => {
    const device = newDevice();
    const first = await gameCenter(device);
    await callJSON("/v1/me", { method: "PATCH", token: first.token, body: { name: "Somebody" } });
    expect((await gameCenter(device)).player.name).toBe("Hexie");
  });

  it("a player without Game Center keeps the name they chose", async () => {
    const device = newDevice();
    await seed("google", { name: "Cy", elo: 1222, ways: [["google", "g.1"]], device });
    const session = await signIn(device);
    expect((await callJSON("/v1/me", { method: "PATCH", token: session.token, body: { name: "Cyrus" } })).body).toMatchObject({ name: "Cyrus" });
    expect((await signIn(device)).player.name).toBe("Cyrus");
  });

  it("an email account keeps its rating, and only Game Center shows as a way in", async () => {
    const device = newDevice();
    // A 1.x email player: the import gave them only their Firebase uid, for the claim.
    await seed("email", { name: "Bo", elo: 1111, ways: [["firebase", "uid-email"]], device });
    const after = await gameCenter(device);
    expect(after.player).toMatchObject({ id: "email", identities: ["gamecenter"], elo: 1111 });
  });

  it("a Google account keeps Google, for Android", async () => {
    const device = newDevice();
    await seed("google", { name: "Cy", elo: 1222, ways: [["google", "g.2"]], device });
    expect((await gameCenter(device)).player).toMatchObject({ id: "google", identities: ["google", "gamecenter"], elo: 1222 });
  });

  it("the same player again changes nothing", async () => {
    const device = newDevice();
    const first = await gameCenter(device);
    const again = await gameCenter(device);
    expect(again.happened).toBe("signedIn");
    expect(again.player).toEqual(first.player);
  });

  it("a guest moves into the account their player has already, and the guest goes", async () => {
    await seed("ipad", { name: "Dee", elo: 1200, ways: [["gamecenter", P]] });
    const before = await guest();
    const after = await gameCenter(before.device);
    expect(after).toMatchObject({ happened: "switched", player: { id: "ipad", elo: 1200, name: "Hexie" } });
    expect(await exists(before.player.id)).toBe(false);
    expect((await signIn(before.device)).player.id).toBe("ipad");
  });

  it("the older account here is kept, and the other folded in", async () => {
    const device = newDevice();
    await seed("phone", { name: "Ana", elo: 1300, created: longAgo, achievements: { hex_machina: true }, progress: { totalWins: 12, winningOpenings: ["e4"] }, ways: [["apple", "a.3"]], device });
    await seed("ipad", { name: "Hexie", country: "NL", elo: 1020, created: lately, achievements: { hexathon: true }, progress: { totalWins: 3, winningOpenings: ["f5"] }, ways: [["gamecenter", P]] });
    const after = await gameCenter(device);
    expect(after.happened).toBe("merged");
    expect(after.player).toMatchObject({
      id: "phone",
      identities: ["gamecenter"],
      elo: 1300,
      country: "NL",
      achievements: { hex_machina: true, hexathon: true },
      progress: { totalWins: 12, winningOpenings: ["e4", "f5"] },
    });
    expect(await exists("ipad")).toBe(false);
  });

  it("the older account elsewhere is kept, and this one folded in", async () => {
    const device = newDevice();
    await seed("new", { name: "Ana", elo: 1000, created: lately, achievements: { hexathon: true }, ways: [["apple", "a.4"]], device });
    await seed("old", { name: "Ana", elo: 1300, created: longAgo, achievements: { hex_machina: true }, ways: [["gamecenter", P]] });
    const after = await gameCenter(device);
    expect(after).toMatchObject({ happened: "merged", player: { id: "old", elo: 1300, achievements: { hex_machina: true, hexathon: true } } });
    expect(await exists("new")).toBe(false);
    expect((await signIn(device)).player.id).toBe("old");
  });

  it("another player's account makes way for this player's own, and stays theirs", async () => {
    const device = newDevice();
    await seed("sam", { name: "Sam", elo: 1500, ways: [["gamecenter", "T:sam"]], device });
    await seed("kim", { name: "Kim", elo: 1111, ways: [["gamecenter", P]] });
    const after = await gameCenter(device);
    expect(after).toMatchObject({ happened: "switched", player: { id: "kim", name: "Hexie", elo: 1111 } });
    expect(await exists("sam")).toBe(true);
    expect((await signIn(device)).player.id).toBe("kim");
    // Sam signs in on their own phone and finds their account as it was.
    expect((await gameCenter(newDevice(), "Sam", "T:sam")).player).toMatchObject({ id: "sam", elo: 1500 });
  });

  it("another Game Center player on a device that has none makes a new account", async () => {
    const device = newDevice();
    await seed("sam", { name: "Sam", elo: 1500, ways: [["gamecenter", "T:sam"]], device });
    const after = await gameCenter(device, "Newbie", "T:newbie");
    expect(after.happened).toBe("new");
    expect(after.player.id).not.toBe("sam");
  });

  it("links Google", async () => {
    const session = await gameCenter(newDevice());
    const { status, body } = await callJSON<{ player: Session["player"]; happened: string }>("/v1/me/identities", { method: "POST", token: session.token, body: { proof: await googleProof("g.link", "https://lh3.googleusercontent.com/a/link=s96-c") } });
    expect(status).toBe(200);
    expect(body).toMatchObject({ happened: "linked", player: { id: session.player.id, identities: ["gamecenter", "google"], photoURL: "https://lh3.googleusercontent.com/a/link=s96-c" } });
  });

  it("a Google account with an account of its own is the same person: the two become the older (decision C15)", async () => {
    await seed("g-old", { name: "Cy", elo: 1250, created: longAgo, achievements: { hexathon: true }, ways: [["google", "g.old"]] });
    const session = await gameCenter(newDevice());
    const { status, body } = await callJSON<{ player: Session["player"]; happened: string; token?: string }>("/v1/me/identities", { method: "POST", token: session.token, body: { proof: await googleProof("g.old") } });
    expect(status).toBe(200);
    expect(body).toMatchObject({ happened: "merged", player: { id: "g-old", elo: 1250 } });
    expect(body.player.identities.sort()).toEqual(["gamecenter", "google"]);
    expect(await exists(session.player.id)).toBe(false);
    // The app signs in as the kept account from now on: the answer carries its token.
    expect((await callJSON("/v1/me", { token: body.token })).body).toMatchObject({ id: "g-old" });
  });

  it("a newer Google account is folded into this one (C15)", async () => {
    const session = await gameCenter(newDevice());
    await seed("g-new", { name: "Cy", elo: 1000, created: Date.now() + 1000, achievements: { hexathon: true }, ways: [["google", "g.new"]] });
    const { body } = await callJSON<{ player: Session["player"]; happened: string; token?: string }>("/v1/me/identities", { method: "POST", token: session.token, body: { proof: await googleProof("g.new") } });
    expect(body).toMatchObject({ happened: "merged", player: { id: session.player.id, achievements: { hexathon: true } } });
    expect(body.token).toBeUndefined();
    expect(await exists("g-new")).toBe(false);
  });

  it("refuses a second Game Center player on one account: that's a sign-in, not a link", async () => {
    const session = await gameCenter(newDevice());
    expect(await callJSON("/v1/me/identities", { method: "POST", token: session.token, body: { proof: await gameCenterProof("T:other", "Other") } })).toEqual({ status: 409, body: { error: "anotherPlayer" } });
  });

  it("refuses a proof that doesn't hold", async () => {
    const proof = { ...(await gameCenterProof(P, "Hexie")), teamPlayerID: "T:someone-else" };
    expect((await signIn(newDevice(), proof)).status).toBe(401);
  });
});

describe("a 1.x player coming back", () => {
  it("with Apple: the account the import made, and a guest here gives way", async () => {
    await seed("ana", { name: "Ana", elo: 1300, ways: [["apple", "a.back"]] });
    const before = await guest();
    const after = await signIn(before.device, await appleProof("a.back"));
    expect(after).toMatchObject({ status: 200, happened: "switched", player: { id: "ana", elo: 1300, identities: ["apple"] } });
    expect(await exists(before.player.id)).toBe(false);
  });

  it("with Google: the same", async () => {
    await seed("cy", { name: "Cy", elo: 1222, ways: [["google", "g.back"]] });
    expect((await signIn(newDevice(), await googleProof("g.back"))).player).toMatchObject({ id: "cy", elo: 1222 });
  });

  it("2.0 makes no new account with Apple or Google", async () => {
    expect(await signIn(newDevice(), await appleProof("a.unknown"))).toMatchObject({ status: 404, error: "noAccount" });
    expect(await signIn(newDevice(), await googleProof("g.unknown"))).toMatchObject({ status: 404, error: "noAccount" });
  });

  it("the claim on first launch: the device joins the imported account, and it is marked claimed", async () => {
    await seed("uid-ana", { name: "Ana", elo: 1300, ways: [["firebase", "uid-ana"], ["apple", "a.claim"]] });
    const device = newDevice();
    const after = await signIn(device, { kind: "device" }, { firebaseIdToken: await firebaseToken("uid-ana") });
    expect(after).toMatchObject({ status: 200, legacy: "claimed", happened: "switched", player: { id: "uid-ana", elo: 1300 } });
    expect((await env.DB.prepare("SELECT claimed FROM players WHERE id = 'uid-ana'").first<{ claimed: number }>())?.claimed).toBe(1);
    expect((await signIn(device)).player.id).toBe("uid-ana");
  });

  it("the claim with Game Center at once: one account, the older kept", async () => {
    await seed("uid-bo", { name: "Bo", elo: 1111, created: longAgo, ways: [["firebase", "uid-bo"]] });
    const device = newDevice();
    const proof = await gameCenterProof("T:bo", "Bo GC");
    const after = await signIn(device, proof, { firebaseIdToken: await firebaseToken("uid-bo", "password") });
    expect(after).toMatchObject({ legacy: "claimed", player: { id: "uid-bo", elo: 1111, name: "Bo GC", identities: ["gamecenter"] } });
  });

  it("a claim 1.x has nothing for (no users document) says so, and signs in as usual", async () => {
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uid-later") });
    expect(after).toMatchObject({ status: 200, legacy: "none", happened: "new", player: { guest: true } });
  });

  it("a 1.x guest's Firebase sign-in claims nothing", async () => {
    expect((await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uid-anon", "anonymous") })).status).toBe(401);
  });
});
