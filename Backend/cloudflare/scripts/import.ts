// The import (CLOUDFLARE_PLAN.md §6.1, items 3 to 7): turns scripts/export.ts's file into D1 rows and
// R2 photos, by the same rules and the same statements the claim and the nightly sync use
// (src/legacy/). Safe to run twice: a player already brought over is brought up to date, one already
// claimed by 2.0 is left alone, and nothing is ever deleted but a photo replaced by a newer one.
//
//   npm run import -- import/<export>.json --dry-run           # what it would do, against the local D1
//   npm run import -- import/<export>.json                     # into the local D1 (`npm run dev`'s)
//   npm run import -- import/<export>.json --remote --dry-run  # production: what it would do
//   npm run import -- import/<export>.json --remote            # production: asks before writing
//
// `--env staging` picks staging's database and bucket, though staging imports nobody (§9.2). It writes
// through `wrangler d1 execute` and `wrangler r2 object put`, then reads the database back and prints
// the counts to check: players, rated players, every rating, and the top 100, against the export.

import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createInterface } from "node:readline/promises";
import { pathToFileURL } from "node:url";
import { avatarKey } from "../src/avatar/avatar";
import { legacyPlayer, type LegacyPlayer, type Skip } from "../src/legacy/players";
import { importedRowsQuery, insertPlayer, logRun, planFor, readImportedRow, refreshPlayer, renderSQL, type ImportedRow, type Statement } from "../src/legacy/rows";
import type { ExportFile } from "./export";

/** The launch-day import takes each rating as Firestore has it; Sawyer checks the top ten. */
const rules = { hold: false };

export interface ImportPlan {
  at: number;
  /** Everyone the rules bring over. */
  players: LegacyPlayer[];
  skipped: Record<Skip, number>;
  photosLeftOut: number;
  inserts: number;
  refreshes: number;
  unchanged: number;
  /** Already claimed by 2.0: left alone. */
  claimed: number;
  /** Ends with the line in `legacy_runs` that lets the nightly sync start. */
  statements: Statement[];
  photos: { player: string; version: string; base64: string }[];
  oldPhotos: { player: string; version: string }[];
}

export function readExport(text: string): ExportFile {
  const file = JSON.parse(text) as ExportFile;
  if (file.format !== 1 || !Array.isArray(file.players)) throw new Error("not an export made by `npm run export`");
  return file;
}

/** What the import will do, given the rows the database already has, by uid. */
export async function planImport(file: ExportFile, rows: Map<string, ImportedRow>, at: number): Promise<ImportPlan> {
  const plan: ImportPlan = {
    at,
    players: [],
    skipped: { guest: 0, noDocument: 0, noSignIn: 0, badID: 0 },
    photosLeftOut: 0,
    inserts: 0,
    refreshes: 0,
    unchanged: 0,
    claimed: 0,
    statements: [],
    photos: [],
    oldPhotos: [],
  };
  for (const entry of file.players) {
    const judged = await legacyPlayer(entry, at);
    if ("skip" in judged) {
      plan.skipped[judged.skip]++;
      continue;
    }
    const player = judged.player;
    plan.players.push(player);
    if (player.photoLeftOut) plan.photosLeftOut++;
    const row = rows.get(player.uid);
    switch (planFor(row)) {
      case "insert":
        plan.inserts++;
        plan.statements.push(...insertPlayer(player, at, rules).statements);
        if (player.photo) plan.photos.push({ player: player.uid, ...player.photo });
        break;
      case "refresh": {
        const change = refreshPlayer(row!, player, rules);
        if (!change) {
          plan.unchanged++;
          break;
        }
        plan.refreshes++;
        plan.statements.push(change.statement);
        if (change.photo) plan.photos.push({ player: row!.id, ...change.photo });
        if (change.oldAvatar) plan.oldPhotos.push({ player: row!.id, version: change.oldAvatar });
        break;
      }
      case "claimed":
        plan.claimed++;
        break;
    }
  }
  const summary = { exported: file.exported, players: plan.players.length, inserted: plan.inserts, refreshed: plan.refreshes, unchanged: plan.unchanged, claimed: plan.claimed, skipped: plan.skipped };
  plan.statements.push(logRun("import", at, summary));
  return plan;
}

function count(n: number, thing: string, things = `${thing}s`): string {
  return `${n} ${n === 1 ? thing : things}`;
}

export function describePlan(file: ExportFile, plan: ImportPlan): string[] {
  const c = file.counts;
  const s = plan.skipped;
  const ownRating = plan.players.filter((p) => p.rated).length;
  return [
    `The export, read ${file.exported}: ${count(c.signIns, "sign-in")} (${count(c.guests, "guest")}), ${count(c.documents, "users document")}.`,
    `To bring over: ${count(plan.players.length, "player")}, ${ownRating} with a rating of their own (the rest start at 1000).`,
    `Left out: ${count(s.guest, "guest")}, ${count(s.noDocument, "sign-in")} with no document, ${count(s.noSignIn, "document")} whose sign-in is gone (deleted accounts)${s.badID ? `, ${s.badID} with an id no player can have` : ""}.`,
    `Photos: ${plan.photos.length} to put in the bucket, ${plan.photosLeftOut} left out (not a JPEG of at most 64 KB).`,
    `In the database: ${plan.inserts} new, ${plan.refreshes} to bring up to date, ${plan.unchanged} already up to date, ${plan.claimed} claimed by 2.0 already (left alone).`,
  ];
}

// MARK: The counts

/** Every imported player as the database has them after the import. */
export const countsQuery = "SELECT i.subject AS uid, p.id, p.name, p.country, p.elo, p.created, p.claimed, p.hidden FROM identities AS i JOIN players AS p ON p.id = i.player WHERE i.kind = 'firebase'";

export interface CountRow {
  uid: string;
  id: string;
  name: string;
  country: string;
  elo: number | null;
  created: number;
  claimed: number;
  hidden: number;
}

/** Compares the database with the export: every player there, every one rated, every rating as
 *  Firestore had it, and the same top 100. Players 2.0 already owns (claimed, or joined to another
 *  account) are counted, but their ratings are 2.0's. */
export function checkImport(players: LegacyPlayer[], after: CountRow[]): { ok: boolean; lines: string[] } {
  const byUid = new Map(after.map((row) => [row.uid, row]));
  const lines: string[] = [];
  let ok = true;
  const mark = (good: boolean) => {
    ok &&= good;
    return good ? "✓" : "✗ DIFFERENT";
  };

  const missing = players.filter((p) => !byUid.has(p.uid));
  lines.push(`Players brought over: ${players.length - missing.length} (the export: ${players.length}) ${mark(!missing.length)}`);
  if (missing.length) lines.push(`  missing: ${missing.slice(0, 5).map((p) => p.uid).join(", ")}${missing.length > 5 ? ", …" : ""}`);

  const rated = players.filter((p) => byUid.get(p.uid)?.elo != null);
  lines.push(`Rated players: ${rated.length} (the export: ${players.length}) ${mark(rated.length === players.length)}`);

  const owned = (p: LegacyPlayer) => {
    const row = byUid.get(p.uid);
    return !!row && (row.claimed === 1 || row.id !== p.uid);
  };
  const compared = players.filter((p) => byUid.has(p.uid) && !owned(p));
  const wrong = compared.filter((p) => byUid.get(p.uid)!.elo !== p.elo);
  const ownedCount = players.length - missing.length - compared.length;
  lines.push(`Ratings as Firestore has them: ${compared.length - wrong.length} of ${compared.length}${ownedCount ? ` (and ${ownedCount} 2.0 owns already)` : ""} ${mark(!wrong.length)}`);
  for (const p of wrong.slice(0, 5)) lines.push(`  ${p.uid}: ${byUid.get(p.uid)!.elo}, the export ${p.elo}`);

  const expected = players
    .filter((p) => !owned(p))
    .sort((a, b) => b.elo - a.elo || a.joined - b.joined || a.uid.localeCompare(b.uid))
    .slice(0, 100)
    .map((p) => p.uid);
  const exported = new Set(players.map((p) => p.uid));
  const actual = after
    .filter((row) => row.claimed !== 1 && row.id === row.uid && row.elo !== null && exported.has(row.uid))
    .sort((a, b) => b.elo! - a.elo! || a.created - b.created || a.uid.localeCompare(b.uid))
    .slice(0, 100)
    .map((row) => row.uid);
  const firstDifference = expected.findIndex((uid, i) => actual[i] !== uid);
  const same = firstDifference < 0 && expected.length === actual.length;
  lines.push(`The top ${expected.length}, by rating: ${same ? "the same as the export's" : `differs from place ${firstDifference + 1}`} ${mark(same)}`);
  return { ok, lines };
}

/** The ten best, as 1.x's leaderboard should show them, for Sawyer to compare by eye. */
export function topTen(rows: { name: string; country: string; elo: number | null }[]): string[] {
  return rows.slice(0, 10).map((row, i) => `  ${String(i + 1).padStart(2)}. ${row.elo}  ${row.name || "(no name)"}${row.country ? `  ${row.country}` : ""}`);
}

// MARK: Running it

interface Target {
  remote: boolean;
  env: string | null;
}

function wrangler(target: Target, args: string[], capture: boolean): string {
  const full = ["wrangler", ...args, target.remote ? "--remote" : "--local", ...(target.env ? ["--env", target.env] : [])];
  const result = spawnSync("npx", full, { encoding: "utf8", stdio: capture ? ["ignore", "pipe", "inherit"] : "inherit", maxBuffer: 1 << 30 });
  if (result.status !== 0) throw new Error(`\`npx ${full.join(" ")}\` failed`);
  return result.stdout ?? "";
}

function query<T>(target: Target, sql: string): T[] {
  const out = wrangler(target, ["d1", "execute", "DB", "--json", "--command", sql], true);
  const parsed = JSON.parse(out.slice(out.indexOf("["))) as { results: T[] }[];
  return parsed.flatMap((p) => p.results);
}

/** The bucket wrangler.toml names for production, or for an environment. */
function bucketName(env: string | null): string {
  const toml = readFileSync(new URL("../wrangler.toml", import.meta.url), "utf8");
  const section = env ? toml.slice(toml.indexOf(`[[env.${env}.r2_buckets]]`)) : toml;
  const name = /bucket_name = "([^"]+)"/.exec(section)?.[1];
  if (!name) throw new Error(`wrangler.toml names no bucket${env ? ` for ${env}` : ""}`);
  return name;
}

async function main(args: string[]): Promise<number> {
  const exportPath = args.find((arg, i) => !arg.startsWith("--") && args[i - 1] !== "--env");
  if (!exportPath) {
    console.error("Usage: npm run import -- <export.json> [--dry-run] [--remote] [--env staging] [--yes]");
    return 2;
  }
  const envIndex = args.indexOf("--env");
  const target: Target = { remote: args.includes("--remote"), env: envIndex >= 0 ? args[envIndex + 1] : null };
  const dryRun = args.includes("--dry-run");
  const where = `${target.remote ? "the LIVE" : "the local"} ${target.env ?? "production"} database${target.remote ? "" : " (.wrangler/state, as `npm run dev` uses)"}`;

  const file = readExport(readFileSync(exportPath, "utf8"));
  console.log(`Reading ${where}…`);
  const rows = new Map(query<Record<string, unknown>>(target, importedRowsQuery).map((raw) => [String(raw.uid), readImportedRow(raw)]));
  const plan = await planImport(file, rows, Date.now());
  for (const line of describePlan(file, plan)) console.log(line);

  if (dryRun) {
    const expected = [...plan.players].sort((a, b) => b.elo - a.elo || a.joined - b.joined);
    console.log("\nThe top ten in the export:");
    for (const line of topTen(expected)) console.log(line);
    console.log(`\nA dry run: nothing was written. Run it again without --dry-run to import into ${where}.`);
    return 0;
  }
  if (target.remote && !args.includes("--yes")) {
    const prompt = createInterface({ input: process.stdin, output: process.stdout });
    const answer = await prompt.question(`\nWrite this into ${where}? Type yes: `);
    prompt.close();
    if (answer.trim().toLowerCase() !== "yes") {
      console.log("Nothing was written.");
      return 1;
    }
  }

  const stamp = new Date(plan.at).toISOString().replace(/[:.]/g, "-");
  const folder = join("import", `import-${stamp}`);
  mkdirSync(folder, { recursive: true, mode: 0o700 });
  // Photos first: a row that names a photo should find it there.
  const bucket = bucketName(target.env);
  for (const [i, photo] of plan.photos.entries()) {
    const path = join(folder, `${photo.player}-${photo.version}.jpg`);
    writeFileSync(path, Buffer.from(photo.base64, "base64"));
    console.log(`Photo ${i + 1} of ${plan.photos.length}`);
    wrangler(target, ["r2", "object", "put", `${bucket}/${avatarKey(photo.player, photo.version)}`, "--file", path, "--content-type", "image/jpeg"], true);
    rmSync(path);
  }
  const sqlPath = join(folder, "import.sql");
  writeFileSync(sqlPath, renderSQL(plan.statements), { mode: 0o600 });
  chmodSync(sqlPath, 0o600);
  console.log(`Writing ${count(plan.statements.length, "statement")} (${sqlPath})…`);
  // wrangler prints each statement's result as JSON; its one line that counts says how many ran.
  const written = wrangler(target, ["d1", "execute", "DB", "--file", sqlPath, "--yes"], true);
  console.log(written.split("\n").find((line) => /executed successfully/.test(line))?.trim() ?? "Written.");
  for (const old of plan.oldPhotos) wrangler(target, ["r2", "object", "delete", `${bucket}/${avatarKey(old.player, old.version)}`], true);

  console.log("\nReading it back…");
  const after = query<CountRow>(target, countsQuery);
  const check = checkImport(plan.players, after);
  for (const line of check.lines) console.log(line);
  const leaderboard = query<{ name: string; country: string; elo: number }>(target, "SELECT name, country, elo FROM players WHERE elo IS NOT NULL AND hidden = 0 ORDER BY elo DESC, created ASC LIMIT 10");
  console.log("\nThe top ten on 2.0's leaderboard now. Compare them with 1.x's leaderboard:");
  for (const line of topTen(leaderboard)) console.log(line);
  console.log(check.ok ? "\nEverything matches." : "\nSomething differs: stop here, and tell Claude what it printed.");
  return check.ok ? 0 : 1;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  main(process.argv.slice(2)).then(
    (code) => process.exit(code),
    (e) => {
      console.error(e instanceof Error ? e.message : e);
      process.exit(1);
    },
  );
}
