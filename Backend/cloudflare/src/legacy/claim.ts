// The claim's reads of Firestore (CLOUDFLARE_PLAN.md §6.2, steps 3 to 5): a 1.x player the import
// hasn't brought over (they joined 1.x after it, or the server is staging, which imports nobody) is
// brought over from their `users` document there and then; one it has brought over is brought up to
// date first, so what they earned on 1.x since comes along. Then the account is marked claimed and
// Firestore is ignored for it from then on.
//
// signin.ts calls this for every sign-in that lands on an imported account not yet claimed, whichever
// way in it came by: the Firebase token, Apple, Google, or Game Center joining it. From then on 2.0
// owns the account, and the nightly sync must leave its rating alone.

import { avatarKey } from "../avatar/avatar";
import { putAvatar } from "../avatar/bucket";
import { GoogleUnavailable } from "../google/service-account";
import { legacyFirebase, readUser, type LegacyFirebase } from "./firebase";
import { legacyPlayer, legacyProfile, photoBytes, type LegacyDocument, type LegacySignIn } from "./players";
import { importedRowsQuery, insertPlayer, readImportedRow, refreshPlayer, type Held, type Statement } from "./rows";

export interface Legacy {
  /** Brings over a 1.x player 2.0 has no row for: "done", "none" if 1.x has nothing of theirs (no
   *  document), or "later" if Firestore can't be read just now. */
  bringIn(uid: string, signIn: LegacySignIn): Promise<"done" | "none" | "later">;
  /** Brings the imported account `uid` leads to up to date with 1.x, as far as Firestore can be read
   *  just now. Never throws: a claim goes ahead without it. */
  refresh(uid: string): Promise<void>;
}

/** No Firebase to read: nothing is brought over, and an imported account is claimed as it stands. */
export const noLegacy: Legacy = {
  bringIn: async () => "later",
  refresh: async () => {},
};

interface Storage {
  DB: D1Database;
  AVATARS: R2Bucket;
  GOOGLE_SERVICE_KEY?: string;
  FIREBASE_PROJECT: string;
}

export function legacyFor(env: Storage, now = Date.now()): Legacy {
  let firebase: LegacyFirebase | null;
  try {
    firebase = legacyFirebase(env);
  } catch (e) {
    console.error(`the claim can't read Firebase: ${e}`);
    firebase = null;
  }
  return firebase ? new LegacyClaim(env, firebase, now) : noLegacy;
}

class LegacyClaim implements Legacy {
  /** Each document is read once a sign-in: bringing a player in and then claiming them reads one. */
  private readonly documents = new Map<string, Promise<LegacyDocument | null>>();

  constructor(
    private readonly env: Storage,
    private readonly firebase: LegacyFirebase,
    private readonly now: number,
  ) {}

  private document(uid: string): Promise<LegacyDocument | null> {
    let document = this.documents.get(uid);
    if (!document) {
      document = readUser(this.firebase, uid);
      this.documents.set(uid, document);
    }
    return document;
  }

  async bringIn(uid: string, signIn: LegacySignIn): Promise<"done" | "none" | "later"> {
    let document: LegacyDocument | null;
    try {
      document = await this.document(uid);
    } catch (e) {
      console.warn(`the claim couldn't read users/${uid}: ${e}`);
      return "later";
    }
    const judged = await legacyPlayer({ uid, signIn, document }, this.now);
    if ("skip" in judged) return "none";
    const { statements, held } = insertPlayer(judged.player, this.now, { hold: true });
    if (judged.player.photo) await putAvatar(this.env.AVATARS, uid, judged.player.photo.version, photoBytes(judged.player.photo));
    await run(this.env.DB, statements);
    logHeld("the claim", held);
    return "done";
  }

  async refresh(uid: string): Promise<void> {
    try {
      const document = await this.document(uid);
      if (!document) return;
      const raw = await this.env.DB.prepare(`${importedRowsQuery} AND i.subject = ?`).bind(uid).first<Record<string, unknown>>();
      if (!raw) return;
      const row = readImportedRow(raw);
      const change = refreshPlayer(row, await legacyProfile(uid, document), { hold: true });
      if (!change) return;
      if (change.photo) await putAvatar(this.env.AVATARS, row.id, change.photo.version, photoBytes(change.photo));
      await run(this.env.DB, [change.statement]);
      if (change.oldAvatar) await this.env.AVATARS.delete(avatarKey(row.id, change.oldAvatar));
      logHeld("the claim", change.held);
    } catch (e) {
      // The account is claimed as it stands: at most a day of 1.x is lost, since the nightly sync
      // has kept it current, and the sync must not touch it once 2.0 owns it.
      if (e instanceof GoogleUnavailable) console.warn(`the claim couldn't bring ${uid} up to date: ${e.message}`);
      else console.error(e);
    }
  }
}

export async function run(db: D1Database, statements: Statement[]): Promise<void> {
  if (statements.length) await db.batch(statements.map((s) => db.prepare(s.sql).bind(...s.params)));
}

export function logHeld(by: string, held: Held | null): void {
  if (held) console.warn(`${by} held back a 1.x rating: ${held.player} (${held.name || "no name"}) ${held.from} → ${held.to}`);
}
