// The D1 statements that bring a 1.x player over, shared by the three ways one comes (CLOUDFLARE_PLAN.md
// §6): the launch-day import writes them to a .sql file for `wrangler d1 execute`, and the claim and
// the nightly sync run them through the Worker's binding. Each carries its own guards, so running it
// twice, or after a claim got there first, changes nothing it shouldn't. Pure, like players.ts.

import type { Progress } from "../accounts/model";
import { START } from "../games/elo";
import type { LegacyPlayer, LegacyProfile } from "./players";

export type SQLValue = string | number | null;

export interface Statement {
  sql: string;
  params: SQLValue[];
}

/** A rating that rose more than this since 2.0 last took one is held back (§6.3): a win is worth at
 *  most 32, so 200 is seven straight wins against stronger players, rare for a real player and easy
 *  for a faked one, since 1.x apps write their own ratings. */
export const holdAbove = 200;

/** How a rating from Firestore is taken: the launch-day import takes it as it is, the claim and the
 *  sync hold back a rise of more than `holdAbove`. */
export interface Rules {
  hold: boolean;
}

/** A rating held back, for the log. */
export interface Held {
  player: string;
  name: string;
  from: number;
  to: number;
}

/** Every player a 1.x sign-in leads to, by uid: what a refresh compares against. Add
 *  `AND i.subject IN (…)` to narrow it. */
export const importedRowsQuery =
  "SELECT i.subject AS uid, p.id, p.name, p.country, p.elo, p.held_elo, p.photo_url, p.avatar, p.achievements, p.progress, p.claimed FROM identities AS i JOIN players AS p ON p.id = i.player WHERE i.kind = 'firebase'";

/** A row of `importedRowsQuery`. */
export interface ImportedRow {
  uid: string;
  /** The account the uid leads to: the uid itself, unless two accounts became one. */
  id: string;
  name: string;
  country: string;
  elo: number | null;
  heldElo: number | null;
  photoURL: string | null;
  avatar: string | null;
  achievements: Record<string, boolean>;
  progress: Progress;
  claimed: boolean;
}

export function readImportedRow(raw: Record<string, unknown>): ImportedRow {
  const number = (value: unknown) => (typeof value === "number" ? value : null);
  const text = (value: unknown) => (typeof value === "string" ? value : null);
  return {
    uid: String(raw.uid),
    id: String(raw.id),
    name: text(raw.name) ?? "",
    country: text(raw.country) ?? "",
    elo: number(raw.elo),
    heldElo: number(raw.held_elo),
    photoURL: text(raw.photo_url),
    avatar: text(raw.avatar),
    achievements: parseObject(raw.achievements) as Record<string, boolean>,
    progress: parseObject(raw.progress) as Progress,
    claimed: raw.claimed === 1 || raw.claimed === true,
  };
}

/** What to do with a document, given the row its uid leads to (or none). */
export type Plan = "insert" | "refresh" | "claimed";

export function planFor(row: ImportedRow | undefined): Plan {
  if (!row) return "insert";
  return row.claimed ? "claimed" : "refresh";
}

// MARK: A player 2.0 doesn't have yet

/** The statements that add `player`, every one of them doing nothing if the uid already leads to an
 *  account. The Firebase uid goes in last, since the others check it isn't there yet. An Apple,
 *  Google or Game Center id another account already holds stays with that account. */
export function insertPlayer(player: LegacyPlayer, now: number, rules: Rules): { statements: Statement[]; held: Held | null } {
  const { elo, held } = judge(START, player.elo, rules);
  const notYet = "NOT EXISTS (SELECT 1 FROM identities WHERE kind = 'firebase' AND subject = ?)";
  const statements: Statement[] = [
    {
      sql: `INSERT INTO players (id, name, country, elo, held_elo, photo_url, avatar, achievements, progress, email, created, seen) SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ? WHERE ${notYet} ON CONFLICT (id) DO NOTHING`,
      params: [
        player.uid,
        player.name,
        player.country,
        elo,
        held,
        player.photoURL,
        player.photo?.version ?? null,
        JSON.stringify(player.achievements),
        JSON.stringify(player.progress),
        player.email,
        player.joined,
        now,
        player.uid,
      ],
    },
  ];
  for (const identity of player.identities.filter((i) => i.kind !== "firebase")) {
    statements.push({
      sql: `INSERT INTO identities (kind, subject, player, added) SELECT ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM players WHERE id = ?) AND ${notYet} ON CONFLICT (kind, subject) DO NOTHING`,
      params: [identity.kind, identity.subject, player.uid, now, player.uid, player.uid],
    });
  }
  statements.push({
    sql: "INSERT INTO identities (kind, subject, player, added) SELECT 'firebase', ?, ?, ? WHERE EXISTS (SELECT 1 FROM players WHERE id = ?) ON CONFLICT (kind, subject) DO NOTHING",
    params: [player.uid, player.uid, now, player.uid],
  });
  return { statements, held: held === null ? null : { player: player.uid, name: player.name, from: START, to: held } };
}

// MARK: A player 2.0 has, not claimed yet

export interface Refresh {
  statement: Statement;
  held: Held | null;
  /** The photo to put in the bucket first, at its version, if it's new. */
  photo: { base64: string; version: string } | null;
  /** The photo it replaces, to take out of the bucket afterwards. */
  oldAvatar: string | null;
}

/** What 1.x's latest changes on a row it still owns, or null if nothing. The rating is Firestore's,
 *  but held back by `rules`; achievements and progress only grow; a name, flag or photo is taken
 *  if the document has one. Two accounts that became one keep the kept one's rating (§3.4). */
export function refreshPlayer(row: ImportedRow, profile: LegacyProfile, rules: Rules): Refresh | null {
  const name = profile.name || row.name;
  const country = profile.country || row.country;
  const achievements = { ...row.achievements };
  for (const id of Object.keys(profile.achievements)) achievements[id] = true;
  const progress: Progress = { ...row.progress };
  if ((profile.progress.totalWins ?? 0) > (progress.totalWins ?? 0)) progress.totalWins = profile.progress.totalWins;
  const openings = new Set([...(row.progress.winningOpenings ?? []), ...(profile.progress.winningOpenings ?? [])]);
  if (openings.size) progress.winningOpenings = [...openings].sort();
  const photoURL = profile.photoURL ?? row.photoURL;
  const newPhoto = profile.photo && profile.photo.version !== row.avatar ? profile.photo : null;
  const avatar = newPhoto ? newPhoto.version : row.avatar;

  let elo = row.elo;
  let heldElo = row.heldElo;
  if (row.id === profile.uid) ({ elo, held: heldElo } = judge(row.elo ?? START, profile.elo, rules));

  const unchanged =
    name === row.name &&
    country === row.country &&
    elo === row.elo &&
    heldElo === row.heldElo &&
    photoURL === row.photoURL &&
    avatar === row.avatar &&
    sameJSON(achievements, row.achievements) &&
    sameJSON(progress, row.progress);
  if (unchanged) return null;
  return {
    statement: {
      sql: "UPDATE players SET name = ?, country = ?, elo = ?, held_elo = ?, photo_url = ?, avatar = ?, achievements = ?, progress = ? WHERE id = ? AND claimed = 0",
      params: [name, country, elo, heldElo, photoURL, avatar, JSON.stringify(achievements), JSON.stringify(progress), row.id],
    },
    held: heldElo !== null && row.id === profile.uid ? { player: row.id, name, from: elo ?? START, to: heldElo } : null,
    photo: newPhoto,
    oldAvatar: newPhoto && row.avatar ? row.avatar : null,
  };
}

/** The rating to show, and the one held back if any. A rating held back stays held, at the latest
 *  value, until Sawyer lets it through (README, *The nightly sync*) or it falls back within reach. */
function judge(accepted: number, fresh: number, rules: Rules): { elo: number; held: number | null } {
  if (rules.hold && fresh - accepted > holdAbove) return { elo: accepted, held: fresh };
  return { elo: fresh, held: null };
}

// MARK: The log

/** One line in `legacy_runs`: an import or a night's sync, with its counts. The sync waits for the
 *  first import's line, so it never brings players over ahead of the launch-day import. */
export function logRun(kind: "import" | "sync", at: number, summary: unknown): Statement {
  return { sql: "INSERT INTO legacy_runs (kind, at, summary) VALUES (?, ?, ?)", params: [kind, at, JSON.stringify(summary)] };
}

// MARK: As a .sql file

/** The statements as SQL text for `wrangler d1 execute --file`, each value written as a literal. */
export function renderSQL(statements: Statement[]): string {
  return statements.map((s) => `${bindInline(s)};\n`).join("");
}

function bindInline({ sql, params }: Statement): string {
  let i = 0;
  const out = sql.replace(/\?/g, () => {
    if (i >= params.length) throw new Error(`too few values for: ${sql}`);
    return literal(params[i++]);
  });
  if (i !== params.length) throw new Error(`too many values for: ${sql}`);
  return out;
}

export function literal(value: SQLValue): string {
  if (value === null) return "NULL";
  if (typeof value === "number") {
    if (!Number.isFinite(value)) throw new Error(`not a number SQL can hold: ${value}`);
    return String(value);
  }
  if (value.includes("\0")) throw new Error("a value with a NUL in it");
  return `'${value.replace(/'/g, "''")}'`;
}

function parseObject(value: unknown): Record<string, unknown> {
  if (typeof value !== "string") return {};
  try {
    const parsed: unknown = JSON.parse(value);
    return typeof parsed === "object" && parsed !== null && !Array.isArray(parsed) ? (parsed as Record<string, unknown>) : {};
  } catch {
    return {};
  }
}

function sameJSON(a: unknown, b: unknown): boolean {
  return JSON.stringify(sortKeys(a)) === JSON.stringify(sortKeys(b));
}

function sortKeys(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(sortKeys);
  if (typeof value === "object" && value !== null) {
    return Object.fromEntries(Object.entries(value as Record<string, unknown>).sort(([a], [b]) => a.localeCompare(b)).map(([k, v]) => [k, sortKeys(v)]));
  }
  return value;
}
