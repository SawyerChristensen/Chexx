// Bringing 1.x players over, in Node (CLOUDFLARE_PLAN.md §6.1): the service account's token, Firestore's
// values, the import's rules, the export against a made-up Firebase (test/made-up-firebase.ts), and
// the import's statements run into a real SQLite with the migrations applied, as `wrangler d1
// execute` runs them, twice. The Worker's side (the claim, the sync) is test/worker/legacy.test.ts.

import { readFileSync, readdirSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { beforeEach, describe, expect, it } from "vitest";
import { plain } from "../../src/google/firestore";
import { forgetGoogleTokens, GoogleAuth, GoogleUnavailable, readServiceKey, type GoogleFetch } from "../../src/google/service-account";
import { legacyFirebase, readUser } from "../../src/legacy/firebase";
import { legacyPlayer, legacyProfile, signInFromToken, type LegacyPlayer } from "../../src/legacy/players";
import { importedRowsQuery, insertPlayer, literal, readImportedRow, refreshPlayer, renderSQL, type ImportedRow } from "../../src/legacy/rows";
import { exportFirebase, type ExportFile } from "../../scripts/export";
import { checkImport, countsQuery, planImport, readExport, type CountRow } from "../../scripts/import";
import { answerGoogle, testServiceKey, type FakeFirebase } from "../fake-google";
import { exportedAt, madeUpFirebase } from "../made-up-firebase";

const project = "hexchess-2ca93";
const fixture = readExport(readFileSync(new URL("../fixtures/legacy-export.json", import.meta.url), "utf8"));

let key: Awaited<ReturnType<typeof testServiceKey>>;
let firebase: FakeFirebase;
/** Google, as the made-up Firebase answers it; any other address fails the test. */
const fetcher: GoogleFetch = async (url, init) => {
  const answer = await answerGoogle(firebase, key.publicKey, project, url, init);
  if (!answer) throw new Error(`the test reached ${url}`);
  return answer;
};

beforeEach(async () => {
  key ??= await testServiceKey();
  firebase = madeUpFirebase();
  forgetGoogleTokens();
});

describe("the service account", () => {
  it("signs a JWT Google takes for an hour's token, and mints one an hour, not one a request", async () => {
    let clock = 1_800_000_000_000;
    const auth = new GoogleAuth(readServiceKey(key.json), undefined, fetcher, () => clock);
    expect(await auth.token()).toBe("test-access-token");
    clock += 50 * 60 * 1000;
    await auth.token();
    expect(firebase.tokensMinted).toBe(1);
    clock += 6 * 60 * 1000;
    await auth.token();
    expect(firebase.tokensMinted).toBe(2);
  });

  it("is refused when the key isn't the one Google knows", async () => {
    const other = await testServiceKey();
    const auth = new GoogleAuth(readServiceKey(other.json), undefined, fetcher);
    await expect(auth.token()).rejects.toThrow(GoogleUnavailable);
  });

  it("reads only a real key", () => {
    expect(() => readServiceKey(undefined)).toThrow("GOOGLE_SERVICE_KEY isn't set");
    expect(() => readServiceKey("{")).toThrow("isn't JSON");
    expect(() => readServiceKey(JSON.stringify({ client_email: "x" }))).toThrow("isn't a service account's key");
    expect(legacyFirebase({ FIREBASE_PROJECT: project })).toBeNull();
  });
});

describe("Firestore", () => {
  it("reads its typed values as plain JSON", () => {
    expect(plain({ integerValue: "1712" })).toBe(1712);
    expect(plain({ doubleValue: 1650.5 })).toBe(1650.5);
    expect(plain({ mapValue: { fields: { hex_machina: { booleanValue: true } } } })).toEqual({ hex_machina: true });
    expect(plain({ arrayValue: {} })).toEqual([]);
    expect(plain({ arrayValue: { values: [{ stringValue: "e4" }] } })).toEqual(["e4"]);
    expect(plain({ nullValue: null })).toBeNull();
    expect(plain({ timestampValue: "2024-03-01T12:00:00Z" })).toBe(Date.parse("2024-03-01T12:00:00Z"));
  });

  it("answers a missing document with null, and a failing one with GoogleUnavailable", async () => {
    const reader = legacyFirebase({ GOOGLE_SERVICE_KEY: key.json, FIREBASE_PROJECT: project }, fetcher)!;
    expect(await readUser(reader, "nobody")).toBeNull();
    expect((await readUser(reader, "anaApple0001"))?.rating).toBe(1712);
    firebase.failWith = 503;
    await expect(readUser(reader, "anaApple0001")).rejects.toThrow(GoogleUnavailable);
  });
});

describe("the export", () => {
  it("is the made-up Firebase, every sign-in and every document, a page at a time: the fixture", async () => {
    firebase.signInPage = 7;
    firebase.firestorePage = 11;
    const reader = legacyFirebase({ GOOGLE_SERVICE_KEY: key.json, FIREBASE_PROJECT: project }, fetcher)!;
    const file = await exportFirebase(reader, project, exportedAt);
    expect(file).toEqual(fixture);
    expect(file.counts).toEqual({ signIns: 133, guests: 5, documents: 129, signInsWithoutDocument: 1, documentsWithoutSignIn: 1 });
    // Pages turned: 133 sign-ins by 7, 129 documents by 11, and nothing but reads.
    expect(firebase.requests.filter((r) => r.includes("accounts:batchGet")).length).toBe(Math.ceil(133 / 7) + 1);
    expect(firebase.requests.filter((r) => r.includes("documents/users")).length).toBe(Math.ceil(129 / 11));
    expect(firebase.requests.every((r) => r.startsWith("GET "))).toBe(true);
    // Firestore's mask: no device token or email in the file.
    expect(JSON.stringify(file)).not.toContain("device token");
  });
});

describe("the import's rules (§6.1, items 4 to 7)", () => {
  async function judged(uid: string) {
    return legacyPlayer(fixture.players.find((p) => p.uid === uid)!, 0);
  }
  async function player(uid: string): Promise<LegacyPlayer> {
    const result = await judged(uid);
    if ("skip" in result) throw new Error(result.skip);
    return result.player;
  }

  it("keeps the Firebase uid as the player's id, with Apple, Google and the joining date", async () => {
    const ana = await player("anaApple0001");
    expect(ana).toMatchObject({ uid: "anaApple0001", name: "Ana", country: "PL", elo: 1712, rated: true, joined: 1690000000000, email: null });
    expect(ana.identities).toEqual([
      { kind: "firebase", subject: "anaApple0001" },
      { kind: "apple", subject: "001234.apple.ana" },
    ]);
    expect(ana.achievements).toEqual({ hex_machina: true, hexathon: true });
    expect(ana.progress).toEqual({ totalWins: 41, winningOpenings: ["e4", "f5"] });
    expect(ana.photo?.version).toMatch(/^[0-9a-f]{16}$/);
    expect((await player("cyGoogle0002")).identities[1]).toEqual({ kind: "google", subject: "109876543210" });
    expect((await player("cyGoogle0002")).country).toBe("NL");
    expect((await player("cyGoogle0002")).photoURL).toBe("https://lh3.googleusercontent.com/a/cy=s200");
  });

  it("leaves guests, sign-ins with nothing to bring, and deleted accounts' documents (item 5)", async () => {
    expect(await judged("guest0000001")).toEqual({ skip: "guest" });
    expect(await judged("guest0000002")).toEqual({ skip: "guest" });
    expect(await judged("hal0NoDoc008")).toEqual({ skip: "noDocument" });
    expect(await judged("ivyDeleted09")).toEqual({ skip: "noSignIn" });
  });

  it("brings an email player's email, but no password (item 6)", async () => {
    expect(await player("boEmail00003")).toMatchObject({ email: "bo@example.com", identities: [{ kind: "firebase", subject: "boEmail00003" }] });
  });

  it("brings a Game Center id only if it is a teamPlayerID (item 7)", async () => {
    expect((await player("deeTeamGC004")).identities).toContainEqual({ kind: "gamecenter", subject: "T:_dee0123456789" });
    expect((await player("eveGamePl005")).identities.map((i) => i.kind)).toEqual(["firebase", "google"]);
  });

  it("starts a document with no rating at 1000, and leaves 1.x's placeholders and a photo that isn't a JPEG", async () => {
    expect(await player("fayNoElo0006")).toMatchObject({ elo: 1000, rated: false });
    expect(await player("gusPlaceh007")).toMatchObject({ name: "", country: "", photo: null, photoLeftOut: true });
    const big = await legacyProfile("x", { name: "X", country: "", rating: 1000, achievements: {}, progress: {}, photoURL: "http://not-https", photo: btoa("\xff\xd8\xff" + "x".repeat(70 * 1024)), created: null });
    expect(big).toMatchObject({ photo: null, photoLeftOut: true, photoURL: null });
  });

  it("names a player 1.x named after their email address by the part before the @", async () => {
    const named = async (name: string) =>
      (await legacyProfile("x", { name, country: "", rating: 1000, achievements: {}, progress: {}, photoURL: null, photo: null, created: null })).name;
    expect(await named("someone.else@example.com")).toBe("someone.else");
    expect(await named(" bo@mail.example.co.uk ")).toBe("bo");
    expect(await named("a.very.long.local.part.indeed@example.com")).toBe("a.very.long.local.part.indeed".slice(0, 24));
    expect(await named("Bo @ home")).toBe("Bo @ home");
    expect(await named("@bo")).toBe("@bo");
    expect(await named("bo@home")).toBe("bo@home");
  });

  it("reads the claim's Firebase token as the import reads a sign-in", () => {
    expect(signInFromToken({ sign_in_provider: "password", identities: { email: ["bo@example.com"] } }, "bo@example.com")).toEqual({ providers: ["password"], created: null, email: "bo@example.com", apple: null, google: null, gameCenter: null });
    expect(signInFromToken({ sign_in_provider: "apple.com", identities: { "apple.com": ["a.1"], "gc.apple.com": ["T:1"], email: ["x@y"] } }, null)).toMatchObject({ providers: ["apple.com", "gc.apple.com"], apple: "a.1", gameCenter: "T:1" });
  });
});

describe("holding a rating back (§6.3)", () => {
  const row = (fields: Partial<ImportedRow> = {}): ImportedRow => ({ uid: "u1", id: "u1", name: "U", country: "", elo: 1300, heldElo: null, photoURL: null, avatar: null, achievements: {}, progress: {}, claimed: false, ...fields });
  const profile = async (rating: number) => legacyProfile("u1", { name: "U", country: "", rating, achievements: {}, progress: {}, photoURL: null, photo: null, created: null });

  it("takes a rise of 200, holds 201, and takes any fall", async () => {
    expect(refreshPlayer(row(), await profile(1500), { hold: true })?.statement.params.slice(2, 4)).toEqual([1500, null]);
    expect(refreshPlayer(row(), await profile(1501), { hold: true })).toMatchObject({ held: { from: 1300, to: 1501 }, statement: { params: ["U", "", 1300, 1501, null, null, "{}", "{}", "u1"] } });
    expect(refreshPlayer(row({ heldElo: 1600 }), await profile(1200), { hold: true })?.statement.params.slice(2, 4)).toEqual([1200, null]);
  });

  it("holds nothing back on launch day, and clears what was held", async () => {
    expect(refreshPlayer(row({ heldElo: 1600 }), await profile(1650), { hold: false })?.statement.params.slice(2, 4)).toEqual([1650, null]);
  });

  it("never touches the rating of an account another one became (§3.4: ratings are never merged)", async () => {
    expect(refreshPlayer(row({ id: "kept" }), await profile(1100), { hold: true })).toBeNull();
  });

  it("starts someone new to 2.0 from 1000", async () => {
    const judged = await legacyPlayer({ uid: "u2", signIn: { providers: ["apple.com"], created: 1, email: null, apple: null, google: null, gameCenter: null }, document: { name: "", country: "", rating: 1201, achievements: {}, progress: {}, photoURL: null, photo: null, created: 1 } }, 0);
    if ("skip" in judged) throw new Error();
    expect(insertPlayer(judged.player, 0, { hold: true }).held).toEqual({ player: "u2", name: "", from: 1000, to: 1201 });
    expect(insertPlayer(judged.player, 0, { hold: false }).held).toBeNull();
  });
});

describe("the import, rehearsed into SQLite as `wrangler d1 execute` runs it", () => {
  function database(): DatabaseSync {
    const db = new DatabaseSync(":memory:");
    const migrations = new URL("../../migrations/", import.meta.url);
    for (const name of readdirSync(migrations).sort()) db.exec(readFileSync(new URL(name, migrations), "utf8"));
    return db;
  }
  const rows = (db: DatabaseSync) => new Map(db.prepare(importedRowsQuery).all().map((raw) => [String(raw.uid), readImportedRow(raw as Record<string, unknown>)]));
  const counts = (db: DatabaseSync) => db.prepare(countsQuery).all() as unknown as CountRow[];
  const count = (db: DatabaseSync, sql: string) => Number((db.prepare(sql).get() as { n: number }).n);

  async function importInto(db: DatabaseSync, file: ExportFile, at: number) {
    const plan = await planImport(file, rows(db), at);
    db.exec(renderSQL(plan.statements));
    return plan;
  }

  it("brings every player over by the rules, checks out against the export, and changes nothing the second time", async () => {
    const db = database();
    const first = await importInto(db, fixture, 1_800_000_000_000);
    expect(first).toMatchObject({ inserts: 127, refreshes: 0, unchanged: 0, claimed: 0, photosLeftOut: 1, skipped: { guest: 5, noDocument: 1, noSignIn: 1, badID: 0 } });
    expect(first.photos.map((p) => p.player)).toEqual(["anaApple0001", "deeTeamGC004"]);
    expect(checkImport(first.players, counts(db))).toEqual({
      ok: true,
      lines: ["Players brought over: 127 (the export: 127) ✓", "Rated players: 127 (the export: 127) ✓", "Ratings as Firestore has them: 127 of 127 ✓", "The top 100, by rating: the same as the export's ✓"],
    });
    expect(db.prepare("SELECT name, email FROM players WHERE id = 'boEmail00003'").get()).toEqual({ name: "Bo O'Brien; --", email: "bo@example.com" });
    expect(count(db, "SELECT COUNT(*) AS n FROM identities WHERE kind = 'gamecenter'")).toBe(1);
    expect(count(db, "SELECT COUNT(*) AS n FROM legacy_runs WHERE kind = 'import'")).toBe(1);

    const before = JSON.stringify(db.prepare("SELECT * FROM players ORDER BY id").all());
    const second = await importInto(db, fixture, 1_800_000_100_000);
    expect(second).toMatchObject({ inserts: 0, refreshes: 0, unchanged: 127, photos: [] });
    expect(JSON.stringify(db.prepare("SELECT * FROM players ORDER BY id").all())).toBe(before);
    expect(count(db, "SELECT COUNT(*) AS n FROM identities")).toBe(127 + 127);
  });

  it("brings an unclaimed player up to date from a newer export, rating and all, and leaves a claimed one alone", async () => {
    const db = database();
    await importInto(db, fixture, 1_800_000_000_000);
    db.exec("UPDATE players SET claimed = 1, elo = 1234 WHERE id = 'cyGoogle0002'");
    db.exec("DELETE FROM identities WHERE kind = 'apple' AND player = 'deeTeamGC004'");
    const newer = structuredClone(fixture);
    for (const entry of newer.players) {
      if (entry.uid === "anaApple0001") entry.document!.rating = 2100;
      if (entry.uid === "cyGoogle0002") entry.document!.rating = 1900;
    }
    const plan = await importInto(db, newer, 1_800_000_100_000);
    expect(plan).toMatchObject({ refreshes: 1, claimed: 1 });
    expect(db.prepare("SELECT elo, held_elo FROM players WHERE id = 'anaApple0001'").get()).toEqual({ elo: 2100, held_elo: null });
    expect(db.prepare("SELECT elo FROM players WHERE id = 'cyGoogle0002'").get()).toEqual({ elo: 1234 });
    // A way in 2.0 took off an account (Game Center does Apple's work) doesn't come back.
    expect(count(db, "SELECT COUNT(*) AS n FROM identities WHERE kind = 'apple' AND player = 'deeTeamGC004'")).toBe(0);
    expect(checkImport(plan.players, counts(db)).lines[2]).toBe("Ratings as Firestore has them: 126 of 126 (and 1 2.0 owns already) ✓");
  });

  it("says when the database differs from the export", async () => {
    const db = database();
    const plan = await importInto(db, fixture, 1_800_000_000_000);
    db.exec("UPDATE players SET elo = 999 WHERE id = 'anaApple0001'");
    const check = checkImport(plan.players, counts(db));
    expect(check.ok).toBe(false);
    expect(check.lines).toContain("Ratings as Firestore has them: 126 of 127 ✗ DIFFERENT");
    expect(check.lines).toContain("The top 100, by rating: differs from place 1 ✗ DIFFERENT");
  });

  it("writes values as SQL literals", () => {
    expect(literal("O'Brien; --")).toBe("'O''Brien; --'");
    expect(literal(null)).toBe("NULL");
    expect(literal(12)).toBe("12");
    expect(() => literal(Number.NaN)).toThrow();
    expect(renderSQL([{ sql: "SELECT ?, ?", params: [1, "a"] }])).toBe("SELECT 1, 'a';\n");
    expect(() => renderSQL([{ sql: "SELECT ?", params: [] }])).toThrow();
  });
});
