// Bringing 1.x players over, against a real local D1 and R2 and a made-up Firebase (test/fake-google.ts):
// the claim's reads of Firestore (CLOUDFLARE_PLAN.md §6.2, steps 3 to 5) and the nightly sync (§6.3).
// Every request to Google is answered here; the Worker signs its own token with the stand-in key
// vitest.config.ts makes.

import { createScheduledController } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../../src/index";
import { run } from "../../src/legacy/claim";
import { legacyPlayer, type LegacyDocument, type LegacySignIn } from "../../src/legacy/players";
import { insertPlayer } from "../../src/legacy/rows";
import { syncLegacy } from "../../src/legacy/sync";
import { jpegBase64, signIn as firebaseSignIn } from "../fake-google";
import { appleProof, callJSON, firebaseToken, gameCenterProof, google, googleProof, newDevice, signIn, standInForTheWorld } from "./helpers";

const now = Date.now();
const longAgo = 1_690_000_000_000;

interface Row {
  id: string;
  name: string;
  country: string;
  elo: number | null;
  held_elo: number | null;
  avatar: string | null;
  achievements: string;
  progress: string;
  claimed: number;
}

async function row(id: string): Promise<Row | null> {
  return env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(id).first<Row>();
}

async function holder(kind: string, subject: string): Promise<string | null> {
  return (await env.DB.prepare("SELECT player FROM identities WHERE kind = ? AND subject = ?").bind(kind, subject).first<{ player: string }>())?.player ?? null;
}

function document(fields: Partial<LegacyDocument>): LegacyDocument {
  return { name: "", country: "", rating: 1000, achievements: {}, progress: {}, photoURL: null, photo: null, created: longAgo, ...fields };
}

function appleSignIn(sub: string): LegacySignIn {
  return { providers: ["apple.com"], created: longAgo, email: null, apple: sub, google: null, gameCenter: null };
}

/** A player as the launch-day import brought them over. */
async function imported(uid: string, fields: Partial<LegacyDocument>, signIn: LegacySignIn = appleSignIn(`a.${uid}`)): Promise<void> {
  const judged = await legacyPlayer({ uid, signIn, document: document(fields) }, longAgo);
  if ("skip" in judged) throw new Error(judged.skip);
  await run(env.DB, insertPlayer(judged.player, longAgo, { hold: false }).statements);
}

/** The launch-day import's line in the log, which the sync waits for. */
async function importRan(): Promise<void> {
  await env.DB.prepare("INSERT INTO legacy_runs (kind, at, summary) VALUES ('import', ?, '{}')").bind(longAgo).run();
}

/** `users/{uid}` in the made-up Firestore. */
function inFirestore(uid: string, fields: Record<string, unknown>): void {
  google.firebase.users.set(uid, { fields });
}

/** The query README.md gives Sawyer for letting a held-back rating through. */
async function letThrough(id: string): Promise<void> {
  await env.DB.prepare("UPDATE players SET elo = held_elo, held_elo = NULL WHERE id = ? AND held_elo IS NOT NULL").bind(id).run();
}

beforeEach(() => {
  standInForTheWorld();
});
afterEach(() => vi.restoreAllMocks());

describe("the claim reads Firestore", () => {
  it("brings over a player the import hasn't: their document, their photo, and their Apple id from the token", async () => {
    inFirestore("uidNia00001", { displayName: "Nia", country: "KE", eloScore: 1180, achievements: { hexathon: true }, achievementProgress: { totalWins: 5 }, avatar: jpegBase64(9) });
    const device = newDevice();
    const token = await firebaseToken("uidNia00001", "apple.com", { "apple.com": ["a.nia"], email: ["nia@example.com"] }, "nia@example.com");
    const after = await signIn(device, { kind: "device" }, { firebaseIdToken: token });
    expect(after).toMatchObject({ status: 200, legacy: "claimed", happened: "switched", player: { id: "uidNia00001", name: "Nia", country: "KE", elo: 1180, achievements: { hexathon: true }, progress: { totalWins: 5 } } });
    const nia = (await row("uidNia00001"))!;
    expect(nia.claimed).toBe(1);
    expect(await env.AVATARS.get(`uidNia00001/${nia.avatar}.jpg`)).not.toBeNull();
    // Firestore was read once, though the player was both brought in and claimed.
    expect(google.firebase.requests).toEqual(["GET firestore.googleapis.com/v1/projects/hexchess-2ca93/databases/(default)/documents/users/uidNia00001"]);
    // Apple came along, so Sign in with Apple on another phone finds the account.
    expect((await signIn(newDevice(), await appleProof("a.nia"))).player.id).toBe("uidNia00001");
    // An Apple player's email isn't kept: only an email-and-password player's.
    expect((await env.DB.prepare("SELECT email FROM players WHERE id = 'uidNia00001'").first<{ email: string | null }>())?.email).toBeNull();
  });

  it("holds back the rating of a player new to 2.0 that is more than 200 above where everyone starts", async () => {
    inFirestore("uidHigh0001", { displayName: "Hi", eloScore: 1500 });
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uidHigh0001") });
    expect(after).toMatchObject({ legacy: "claimed", player: { id: "uidHigh0001", elo: 1000 } });
    expect((await row("uidHigh0001"))?.held_elo).toBe(1500);
  });

  it("says later when Firestore can't be read, joins nothing, and keeps nothing", async () => {
    google.firebase.failWith = 503;
    inFirestore("uidDown0001", { displayName: "Dot", eloScore: 1200 });
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uidDown0001") });
    expect(after).toMatchObject({ status: 200, legacy: "later", happened: "new", player: { guest: true } });
    expect(await row("uidDown0001")).toBeNull();
  });

  it("brings an imported player up to date first: rating, name, flag, and achievements, which only grow", async () => {
    await imported("uidAna00001", { name: "Ana", country: "PL", rating: 1300, achievements: { hex_machina: true }, progress: { totalWins: 10, winningOpenings: ["f5"] } });
    inFirestore("uidAna00001", { displayName: "Ana K", country: "DE", eloScore: 1350, achievements: { hexathon: true }, achievementProgress: { totalWins: 12, winningOpenings: ["e4"] } });
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uidAna00001") });
    expect(after).toMatchObject({
      legacy: "claimed",
      player: { id: "uidAna00001", name: "Ana K", country: "DE", elo: 1350, achievements: { hex_machina: true, hexathon: true }, progress: { totalWins: 12, winningOpenings: ["e4", "f5"] } },
    });
    expect((await row("uidAna00001"))?.claimed).toBe(1);
  });

  it("holds back a rating that rose more than 200 since the import, until Sawyer lets it through", async () => {
    await imported("uidFake0001", { name: "Fay", rating: 1300 });
    inFirestore("uidFake0001", { displayName: "Fay", eloScore: 1550 });
    const warned = vi.spyOn(console, "warn").mockImplementation(() => {});
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uidFake0001") });
    expect(after.player.elo).toBe(1300);
    expect((await row("uidFake0001"))?.held_elo).toBe(1550);
    expect(warned.mock.calls.flat().join("\n")).toContain("held back a 1.x rating: uidFake0001 (Fay) 1300 → 1550");
    await letThrough("uidFake0001");
    expect(await row("uidFake0001")).toMatchObject({ elo: 1550, held_elo: null });
  });

  it("leaves an account 2.0 already owns alone, without reading Firestore", async () => {
    await imported("uidOwn00001", { name: "Oz", rating: 1300 });
    await env.DB.prepare("UPDATE players SET claimed = 1, elo = 1320 WHERE id = 'uidOwn00001'").run();
    inFirestore("uidOwn00001", { displayName: "Oz", eloScore: 1250 });
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uidOwn00001") });
    expect(after).toMatchObject({ legacy: "claimed", player: { id: "uidOwn00001", elo: 1320 } });
    expect(google.firebase.requests).toEqual([]);
  });

  it("goes ahead with an imported account as it stands when Firestore can't be read", async () => {
    await imported("uidAsIs0001", { name: "Al", rating: 1250 });
    google.firebase.failWith = 503;
    vi.spyOn(console, "warn").mockImplementation(() => {});
    const after = await signIn(newDevice(), { kind: "device" }, { firebaseIdToken: await firebaseToken("uidAsIs0001") });
    expect(after).toMatchObject({ legacy: "claimed", player: { id: "uidAsIs0001", elo: 1250 } });
    expect((await row("uidAsIs0001"))?.claimed).toBe(1);
  });

  it("happens on any first sign-in to an imported account: Sign in with Apple on a phone that never had 1.x", async () => {
    await imported("uidBea00001", { name: "Bea", rating: 1200 }, appleSignIn("a.bea"));
    inFirestore("uidBea00001", { displayName: "Bea", eloScore: 1232, achievements: { hexplorer: true } });
    const after = await signIn(newDevice(), await appleProof("a.bea"));
    expect(after).toMatchObject({ player: { id: "uidBea00001", elo: 1232, achievements: { hexplorer: true } } });
    expect((await row("uidBea00001"))?.claimed).toBe(1);
  });

  it("happens when a Game Center player links the Google of an imported account (C15): the 1.x account is kept, claimed, and current", async () => {
    await imported("uidCy000001", { name: "Cy", rating: 1260 }, { ...appleSignIn("a.cy"), providers: ["google.com"], apple: null, google: "g.cy" });
    inFirestore("uidCy000001", { displayName: "Cy", eloScore: 1290 });
    const gc = await signIn(newDevice(), await gameCenterProof("T:cy", "Cy GC"));
    const { body } = await callJSON<{ player: { id: string; elo: number }; happened: string }>("/v1/me/identities", { method: "POST", token: gc.token, body: { proof: await googleProof("g.cy") } });
    expect(body).toMatchObject({ happened: "merged", player: { id: "uidCy000001", elo: 1290 } });
    expect((await row("uidCy000001"))?.claimed).toBe(1);
    expect(await holder("gamecenter", "T:cy")).toBe("uidCy000001");
  });
});

describe("the nightly sync", () => {
  it("does nothing while LEGACY_SYNC is off", async () => {
    await importRan();
    inFirestore("uidAny00001", { displayName: "Any", eloScore: 1100 });
    expect(await syncLegacy({ ...env, LEGACY_SYNC: "false" }, now)).toBeNull();
    expect(google.firebase.requests).toEqual([]);
  });

  it("waits for the launch-day import", async () => {
    inFirestore("uidAny00001", { displayName: "Any", eloScore: 1100 });
    vi.spyOn(console, "log").mockImplementation(() => {});
    expect(await syncLegacy(env, now)).toBeNull();
    expect(google.firebase.requests).toEqual([]);
    expect(await row("uidAny00001")).toBeNull();
  });

  it("brings 1.x players who haven't updated up to date, a page at a time, and leaves claimed ones alone", async () => {
    await importRan();
    await imported("uidUp000001", { name: "Up", country: "PL", rating: 1300, achievements: { hex_machina: true }, photo: jpegBase64(1) });
    await env.AVATARS.put(`uidUp000001/${(await row("uidUp000001"))!.avatar}.jpg`, Uint8Array.from(atob(jpegBase64(1)), (c) => c.charCodeAt(0)));
    await imported("uidFaker001", { name: "Fk", rating: 1300 });
    await imported("uidMine0001", { name: "Mi", rating: 1300 });
    await env.DB.prepare("UPDATE players SET claimed = 1 WHERE id = 'uidMine0001'").run();
    await imported("uidSame0001", { name: "Sa", country: "JP", rating: 1111 });

    google.firebase.firestorePage = 2;
    inFirestore("uidUp000001", { displayName: "Up Too", country: "DE", eloScore: 1500, achievements: { hexathon: true }, avatar: jpegBase64(2) });
    inFirestore("uidFaker001", { displayName: "Fk", eloScore: 1501 });
    inFirestore("uidMine0001", { displayName: "Mi", eloScore: 2000 });
    inFirestore("uidSame0001", { displayName: "Sa", country: "JP", eloScore: 1111 });
    // Joined 1.x after the import: brought over by the import's rules, once their sign-in is looked up.
    inFirestore("uidLate0001", { displayName: "La", eloScore: 1100 });
    google.firebase.signIns.push(firebaseSignIn("uidLate0001", { "apple.com": "a.late" }));
    inFirestore("uidLateHi01", { displayName: "Lh", eloScore: 1400 });
    google.firebase.signIns.push(firebaseSignIn("uidLateHi01", { "google.com": "g.latehi" }));
    inFirestore("uidGone0001", { displayName: "Go", eloScore: 1200 });
    inFirestore("uidAnon0001", { displayName: "An", eloScore: 1200 });
    google.firebase.signIns.push(firebaseSignIn("uidAnon0001"));

    vi.spyOn(console, "log").mockImplementation(() => {});
    const warned = vi.spyOn(console, "warn").mockImplementation(() => {});
    const report = (await syncLegacy(env, now))!;
    expect(report).toMatchObject({ documents: 8, refreshed: 2, unchanged: 1, imported: 2, claimed: 1, skipped: { noSignIn: 1, guest: 1 }, photos: 1 });
    expect(report.held.map((h) => [h.player, h.from, h.to])).toEqual([
      ["uidFaker001", 1300, 1501],
      ["uidLateHi01", 1000, 1400],
    ]);
    expect(warned.mock.calls.flat().join("\n")).toContain("the 1.x sync held back a 1.x rating: uidFaker001 (Fk) 1300 → 1501");

    // A rise of 200 exactly is taken; name, flag and photo follow; achievements only grow.
    const up = (await row("uidUp000001"))!;
    expect(up).toMatchObject({ name: "Up Too", country: "DE", elo: 1500, held_elo: null, claimed: 0 });
    expect(JSON.parse(up.achievements)).toEqual({ hex_machina: true, hexathon: true });
    const photos = (await env.AVATARS.list({ prefix: "uidUp000001/" })).objects.map((o) => o.key);
    expect(photos).toEqual([`uidUp000001/${up.avatar}.jpg`]);
    expect(await row("uidFaker001")).toMatchObject({ elo: 1300, held_elo: 1501 });
    expect(await row("uidMine0001")).toMatchObject({ elo: 1300, claimed: 1 });
    expect(await row("uidLate0001")).toMatchObject({ name: "La", elo: 1100, held_elo: null, claimed: 0 });
    expect(await row("uidLateHi01")).toMatchObject({ elo: 1000, held_elo: 1400 });
    expect(await row("uidGone0001")).toBeNull();
    expect(await row("uidAnon0001")).toBeNull();
    expect(await holder("apple", "a.late")).toBe("uidLate0001");
    expect(await holder("firebase", "uidLate0001")).toBe("uidLate0001");

    // Firestore's mask keeps device tokens and emails out of every read.
    expect(google.firebase.requests.filter((r) => r.startsWith("GET firestore")).length).toBe(4);
    const log = await env.DB.prepare("SELECT kind, summary FROM legacy_runs WHERE kind = 'sync'").all<{ kind: string; summary: string }>();
    expect(log.results.length).toBe(1);
    expect(JSON.parse(log.results[0].summary)).toMatchObject({ documents: 8, imported: 2 });

    // The next night: nothing new, and the held ratings stay held.
    const again = (await syncLegacy(env, now + 86_400_000))!;
    expect(again).toMatchObject({ documents: 8, refreshed: 0, unchanged: 5, imported: 0, claimed: 1 });
    expect(await row("uidFaker001")).toMatchObject({ elo: 1300, held_elo: 1501 });

    // Let through, the rating stands, and the sync agrees with it.
    await letThrough("uidFaker001");
    expect((await syncLegacy(env, now + 2 * 86_400_000))!.refreshed).toBe(0);
    expect(await row("uidFaker001")).toMatchObject({ elo: 1501, held_elo: null });
  });

  it("stops for the night when Google doesn't answer, and says so in the log", async () => {
    await importRan();
    inFirestore("uidAny00001", { displayName: "Any", eloScore: 1100 });
    google.firebase.failWith = 500;
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.spyOn(console, "log").mockImplementation(() => {});
    const report = (await syncLegacy(env, now))!;
    expect(report.stopped).toContain("firestore.googleapis.com answered 500");
    const logged = await env.DB.prepare("SELECT summary FROM legacy_runs WHERE kind = 'sync'").first<{ summary: string }>();
    expect(JSON.parse(logged!.summary).stopped).toBeTruthy();
  });

  it("runs in the nightly cron, after the sweep", async () => {
    await importRan();
    inFirestore("uidCron0001", { displayName: "Cr", eloScore: 1050 });
    google.firebase.signIns.push(firebaseSignIn("uidCron0001", { "apple.com": "a.cron" }));
    vi.spyOn(console, "log").mockImplementation(() => {});
    await worker.scheduled(createScheduledController({ cron: "17 4 * * *", scheduledTime: now }), env);
    expect(await row("uidCron0001")).toMatchObject({ name: "Cr", elo: 1050 });
  });
});
