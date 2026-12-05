// The nightly sync (CLOUDFLARE_PLAN.md §6.3): from the launch-day import until D6 ends, 1.x players who
// haven't updated stay current on 2.0's leaderboard. One more step in the nightly cron:
//
// 1. Read the `users` collection a page at a time, with the claim's own Firestore reader.
// 2. A player not yet claimed takes their rating, achievements, flag, name and photo from it, as the
//    claim would. A document with no row (someone who joined 1.x after the import) is brought over
//    the same way, by the import's rules, once its sign-in is looked up.
// 3. A claimed player is skipped: 2.0 owns their rating.
// 4. A rating that rose more than 200 since 2.0 last took it is held back and logged, for Sawyer to
//    let through (README, *The nightly sync*).
//
// It never writes to Firestore. `LEGACY_SYNC` turns it on; it waits for the first import's line in
// `legacy_runs`, so it never brings players over ahead of the launch-day import.

import { avatarKey } from "../avatar/avatar";
import { putAvatar } from "../avatar/bucket";
import type { Env } from "../env";
import type { FirestoreDocument } from "../google/firestore";
import { GoogleUnavailable } from "../google/service-account";
import { logHeld, run } from "./claim";
import { legacyFirebase, type LegacyFirebase } from "./firebase";
import { documentFrom, legacyPlayer, legacyProfile, photoBytes, signInFrom, userFields, type Skip } from "./players";
import { importedRowsQuery, insertPlayer, logRun, planFor, readImportedRow, refreshPlayer, type Held, type ImportedRow, type Statement } from "./rows";

export interface SyncReport {
  /** `users` documents read. */
  documents: number;
  /** Players brought up to date, and players already up to date. */
  refreshed: number;
  unchanged: number;
  /** Documents with no row, brought over. */
  imported: number;
  /** Claimed players, left alone. */
  claimed: number;
  /** Documents not brought over, by why. */
  skipped: Partial<Record<Skip, number>>;
  /** Ratings held back tonight. */
  held: Held[];
  /** Photos put in the bucket. */
  photos: number;
  /** Set if Google stopped answering part way: the pages before it are written. */
  stopped?: string;
}

/** Runs the sync if it's on and the import has run; null if it didn't run, and why is logged. */
export async function syncLegacy(env: Env, now: number, firebase?: LegacyFirebase | null): Promise<SyncReport | null> {
  if (env.LEGACY_SYNC !== "true") return null;
  const reader = firebase === undefined ? legacyFirebase(env) : firebase;
  if (!reader) {
    console.warn("the 1.x sync is on, but GOOGLE_SERVICE_KEY isn't set");
    return null;
  }
  if (!(await env.DB.prepare("SELECT 1 FROM legacy_runs WHERE kind = 'import' LIMIT 1").first())) {
    console.log("the 1.x sync waits for the launch-day import");
    return null;
  }

  const report: SyncReport = { documents: 0, refreshed: 0, unchanged: 0, imported: 0, claimed: 0, skipped: {}, held: [], photos: 0 };
  let page: string | null = null;
  try {
    do {
      const listed = await reader.firestore.list("users", userFields, page);
      await syncPage(env, reader, listed.documents, now, report);
      page = listed.next;
    } while (page);
  } catch (e) {
    if (!(e instanceof GoogleUnavailable)) throw e;
    report.stopped = e.message;
    console.error(`the 1.x sync stopped: ${e.message}`);
  }

  await run(env.DB, [logRun("sync", now, report)]);
  const stillHeld = await env.DB.prepare("SELECT COUNT(*) AS n FROM players WHERE held_elo IS NOT NULL").first<{ n: number }>();
  console.log(
    `the 1.x sync: ${report.documents} documents, ${report.refreshed} brought up to date, ${report.imported} brought over, ${report.claimed} claimed and left alone, ${stillHeld?.n ?? 0} ratings held back`,
  );
  return report;
}

async function syncPage(env: Env, firebase: LegacyFirebase, documents: FirestoreDocument[], now: number, report: SyncReport): Promise<void> {
  report.documents += documents.length;
  const rows = await importedRows(env.DB, documents.map((d) => d.id));
  const unseen = documents.filter((d) => !rows.has(d.id)).map((d) => d.id);
  const signIns = new Map((unseen.length ? await firebase.signIns.lookup(unseen) : []).map((user) => [user.localId, signInFrom(user)]));

  const statements: Statement[] = [];
  const oldPhotos: { player: string; version: string }[] = [];
  for (const raw of documents) {
    const document = documentFrom(raw);
    const row = rows.get(raw.id);
    const plan = planFor(row);
    if (plan === "claimed") {
      report.claimed++;
    } else if (plan === "refresh") {
      const change = refreshPlayer(row!, await legacyProfile(raw.id, document), { hold: true });
      if (!change) {
        report.unchanged++;
        continue;
      }
      if (change.photo) {
        await putAvatar(env.AVATARS, row!.id, change.photo.version, photoBytes(change.photo));
        report.photos++;
      }
      if (change.oldAvatar) oldPhotos.push({ player: row!.id, version: change.oldAvatar });
      statements.push(change.statement);
      report.refreshed++;
      if (change.held) held(report, change.held);
    } else {
      const judged = await legacyPlayer({ uid: raw.id, signIn: signIns.get(raw.id) ?? null, document }, now);
      if ("skip" in judged) {
        report.skipped[judged.skip] = (report.skipped[judged.skip] ?? 0) + 1;
        continue;
      }
      const inserted = insertPlayer(judged.player, now, { hold: true });
      if (judged.player.photo) {
        await putAvatar(env.AVATARS, raw.id, judged.player.photo.version, photoBytes(judged.player.photo));
        report.photos++;
      }
      statements.push(...inserted.statements);
      report.imported++;
      if (inserted.held) held(report, inserted.held);
    }
  }
  for (let i = 0; i < statements.length; i += 100) await run(env.DB, statements.slice(i, i + 100));
  for (const old of oldPhotos) await env.AVATARS.delete(avatarKey(old.player, old.version));
}

function held(report: SyncReport, rating: Held): void {
  report.held.push(rating);
  logHeld("the 1.x sync", rating);
}

/** The rows these uids lead to, by uid. */
async function importedRows(db: D1Database, uids: string[]): Promise<Map<string, ImportedRow>> {
  const rows = new Map<string, ImportedRow>();
  // D1 binds at most 100 values a statement.
  for (let i = 0; i < uids.length; i += 90) {
    const some = uids.slice(i, i + 90);
    const result = await db.prepare(`${importedRowsQuery} AND i.subject IN (${some.map(() => "?").join(", ")})`).bind(...some).all<Record<string, unknown>>();
    for (const raw of result.results) {
      const row = readImportedRow(raw);
      rows.set(row.uid, row);
    }
  }
  return rows;
}
