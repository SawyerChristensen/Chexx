// The export (CLOUDFLARE_PLAN.md §6.1, item 2): with the service account, reads every Firebase sign-in
// (Identity Toolkit's `accounts:batchGet`) and every `users` document (Firestore), and writes them to
// one file for scripts/import.ts. The file holds names, emails and photos: it goes in `import/`, which
// git ignores, and is never committed. Read-only: nothing in Firebase changes.
//
//   npm run export -- ~/Downloads/hexchess-2ca93-<key id>.json
//   npm run export -- <key.json> --out import/<name>.json
//
// Sawyer runs it; Claude never does (it reaches the real project).

import { chmodSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { pathToFileURL } from "node:url";
import { GoogleUnavailable, readServiceKey } from "../src/google/service-account";
import type { LegacyFirebase } from "../src/legacy/firebase";
import { legacyFirebase } from "../src/legacy/firebase";
import { documentFrom, signInFrom, userFields, type LegacyDocument, type LegacyEntry, type LegacySignIn } from "../src/legacy/players";

export interface ExportFile {
  format: 1;
  project: string;
  /** When it was read, as an ISO date. */
  exported: string;
  counts: {
    signIns: number;
    /** Anonymous sign-ins: 1.x's guests. */
    guests: number;
    documents: number;
    /** Sign-ins, not guests, with no `users` document. */
    signInsWithoutDocument: number;
    /** Documents whose sign-in is gone. */
    documentsWithoutSignIn: number;
  };
  /** Every uid with a sign-in or a document, in uid order. */
  players: LegacyEntry[];
}

/** Reads all of it. `say` hears how far it has got. */
export async function exportFirebase(firebase: LegacyFirebase, project: string, now: Date, say: (line: string) => void = () => {}): Promise<ExportFile> {
  const signIns = new Map<string, LegacySignIn>();
  let page: string | null = null;
  do {
    const listed = await firebase.signIns.page(page);
    for (const user of listed.users) signIns.set(user.localId, signInFrom(user));
    say(`  sign-ins: ${signIns.size}`);
    page = listed.next;
  } while (page);

  const documents = new Map<string, LegacyDocument>();
  page = null;
  do {
    const listed = await firebase.firestore.list("users", userFields, page);
    for (const document of listed.documents) documents.set(document.id, documentFrom(document));
    say(`  users documents: ${documents.size}`);
    page = listed.next;
  } while (page);

  const uids = [...new Set([...signIns.keys(), ...documents.keys()])].sort();
  const players = uids.map((uid) => ({ uid, signIn: signIns.get(uid) ?? null, document: documents.get(uid) ?? null }));
  return {
    format: 1,
    project,
    exported: now.toISOString(),
    counts: {
      signIns: signIns.size,
      guests: [...signIns.values()].filter((s) => !s.providers.length).length,
      documents: documents.size,
      signInsWithoutDocument: players.filter((p) => p.signIn?.providers.length && !p.document).length,
      documentsWithoutSignIn: players.filter((p) => p.document && !p.signIn).length,
    },
    players,
  };
}

/** The project wrangler.toml names: the only one this reads. */
export function firebaseProject(): string {
  const toml = readFileSync(new URL("../wrangler.toml", import.meta.url), "utf8");
  return /^FIREBASE_PROJECT = "([^"]+)"/m.exec(toml)?.[1] ?? "hexchess-2ca93";
}

async function main(args: string[]): Promise<number> {
  const outIndex = args.indexOf("--out");
  const out = outIndex >= 0 ? args[outIndex + 1] : join("import", `firebase-export-${new Date().toISOString().slice(0, 10)}.json`);
  const keyPath = args.find((arg, i) => !arg.startsWith("--") && (outIndex < 0 || i !== outIndex + 1));
  const json = keyPath ? readFileSync(keyPath, "utf8") : process.env.GOOGLE_SERVICE_KEY;
  if (!json) {
    console.error("Usage: npm run export -- <the service account's JSON key> [--out <file>]");
    return 2;
  }
  const project = firebaseProject();
  const key = readServiceKey(json);
  if (key.project_id && key.project_id !== project) {
    console.error(`That key is for the project ${key.project_id}, not ${project}.`);
    return 2;
  }
  const firebase = legacyFirebase({ GOOGLE_SERVICE_KEY: json, FIREBASE_PROJECT: project })!;
  console.log(`Reading ${project} as ${key.client_email}…`);
  const file = await exportFirebase(firebase, project, new Date(), (line) => console.log(line));

  mkdirSync(dirname(out), { recursive: true });
  writeFileSync(out, `${JSON.stringify(file, null, 1)}\n`, { mode: 0o600 });
  chmodSync(out, 0o600);
  const c = file.counts;
  console.log(`\nWrote ${out}: never commit it, it holds players' names, emails and photos.`);
  console.log(`  ${c.signIns} sign-ins, ${c.guests} of them guests (compare with Firebase console ▸ Authentication ▸ Users)`);
  console.log(`  ${c.documents} users documents (compare with Firestore ▸ users)`);
  console.log(`  ${c.signInsWithoutDocument} sign-ins with no document, ${c.documentsWithoutSignIn} documents whose sign-in is gone`);
  console.log(`Next: npm run import -- ${out} --dry-run`);
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  main(process.argv.slice(2)).then(
    (code) => process.exit(code),
    (e) => {
      console.error(e instanceof GoogleUnavailable ? `Google said no: ${e.message}` : e);
      process.exit(1);
    },
  );
}
