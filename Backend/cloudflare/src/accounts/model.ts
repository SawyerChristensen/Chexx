// Accounts, and the rules for two accounts that turn out to be one person's: the rules the
// uncommitted Firebase code in `HexChess/Services/Account+GameCenter.swift` follows
// (`keepsTheirs`, `earnings`), moved to the server (CLOUDFLARE_PLAN.md §3.4, §3.6).

export type IdentityKind = "gamecenter" | "playgames" | "google" | "apple" | "device" | "firebase" | "dev";

/** Ways in that are a person to a game platform: an account holds at most one of each kind, and a
 *  device proving a different one is someone else's (§3.4's third row). `dev` stands in for Game
 *  Center under `wrangler dev`. */
export const platformKinds: IdentityKind[] = ["gamecenter", "playgames", "dev"];

/** Ways in that make an account rated: each tied to a real person's account somewhere (§10.3). */
export const ratedKinds: IdentityKind[] = ["gamecenter", "playgames", "dev", "google", "apple", "firebase"];

export interface Identity {
  kind: IdentityKind;
  subject: string;
}

export interface Progress {
  /** Every win: those in `tallies`, and those from before there were any (or from 2.0, which sends
   *  none), of which only the larger of two devices' counts is known. */
  totalWins?: number;
  winningOpenings?: string[];
  /** The wins each device has reported as its own since 2.1, by the tally's id. */
  tallies?: Record<string, number>;
}

/** The games won on one device, by the player signed in on it now. The id is made up by the device,
 *  and a new one whenever it starts counting again: after a reinstall, or for another player. */
export interface Tally {
  id: string;
  wins: number;
}

/** An account's tallies past this are not kept apart: their wins count as 2.0's do. */
export const mostTallies = 100;

export interface Account {
  id: string;
  name: string;
  country: string;
  /** Null for a guest. */
  elo: number | null;
  photoURL: string | null;
  avatar: string | null;
  achievements: Record<string, boolean>;
  progress: Progress;
  created: number;
  seen: number;
  claimed: boolean;
  identities: Identity[];
}

/** What a sign-in or a link did, for the app to show (§3.4). */
export type Happened = "signedIn" | "new" | "linked" | "switched" | "merged";

/** A guest is an account whose only way in is a device: it has no rating and nothing to keep. */
export function isGuest(account: Account): boolean {
  return account.elo === null;
}

export function holds(account: Account, identity: Identity): boolean {
  return account.identities.some((i) => i.kind === identity.kind && i.subject === identity.subject);
}

/** Of two accounts of one player's, the older is kept: it is the one with the history. The one
 *  signed in here, unless the other is surely older and has a profile to keep. An account with no
 *  profile (a guest) never counts as the older. */
export function keepsTheirs(held: Account, current: Account): boolean {
  return !isGuest(held) && held.created < current.created;
}

export function isTally(value: unknown): value is Tally {
  if (typeof value !== "object" || value === null) return false;
  const { id, wins } = value as Record<string, unknown>;
  return typeof id === "string" && /^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$/.test(id) && typeof wins === "number" && Number.isSafeInteger(wins) && wins > 0;
}

/** `kept` after a device's report: the wins it has not told of before are added to the other
 *  devices'. A tally is all the device has won, not what is new, so one sent twice, or never
 *  answered, changes nothing. `total` is every win the device knows of, all that 2.0 sends: the
 *  larger count, as ever, since it may hold wins that are in no tally. */
export function countingWins(kept: Progress, total: number, tally?: Tally): Progress {
  const progress: Progress = { ...kept };
  if (tally) {
    const tallies = { ...kept.tallies };
    const before = tallies[tally.id];
    if (tally.wins > (before ?? 0) && (before !== undefined || Object.keys(tallies).length < mostTallies)) {
      progress.totalWins = (kept.totalWins ?? 0) + tally.wins - (before ?? 0);
      tallies[tally.id] = tally.wins;
      progress.tallies = tallies;
    }
  }
  if (total > (progress.totalWins ?? 0)) progress.totalWins = total;
  return progress;
}

const sum = (tallies: Record<string, number> = {}) => Object.values(tallies).reduce((all, wins) => all + wins, 0);

/** The wins of one player's two accounts: every device's added up. Of the wins in no tally the
 *  larger count, since the two may be the same games. */
function winsOfBoth(theirs: Progress, kept: Progress): Pick<Progress, "totalWins" | "tallies"> {
  const tallies = { ...kept.tallies };
  for (const [id, wins] of Object.entries(theirs.tallies ?? {})) tallies[id] = Math.max(wins, tallies[id] ?? 0);
  const apart = Math.max(...[theirs, kept].map((p) => (p.totalWins ?? 0) - sum(p.tallies)));
  const totalWins = apart + sum(tallies);
  return { ...(totalWins > 0 ? { totalWins } : {}), ...(Object.keys(tallies).length ? { tallies } : {}) };
}

/** What `kept` holds once `theirs` is added to it: every achievement either has, the wins of both
 *  (`winsOfBoth`), both sets of winning openings, and their flag if the kept account has none. Not
 *  the rating: the kept account's stands. */
export function earnings(theirs: Account, kept: Account): Pick<Account, "achievements" | "progress" | "country"> {
  const achievements = { ...kept.achievements };
  for (const [id, unlocked] of Object.entries(theirs.achievements)) if (unlocked === true) achievements[id] = true;

  const progress: Progress = { ...kept.progress, ...winsOfBoth(theirs.progress, kept.progress) };
  const ours = kept.progress.winningOpenings ?? [];
  const openings = new Set([...ours, ...(theirs.progress.winningOpenings ?? [])]);
  if (openings.size !== new Set(ours).size) progress.winningOpenings = [...openings].sort();

  const country = kept.country || theirs.country;
  return { achievements, progress, country };
}

/** A new player's id, of the same shape as a Firebase uid (C13): 28 letters and digits. */
export function newPlayerID(): string {
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
  const bytes = crypto.getRandomValues(new Uint8Array(28));
  return Array.from(bytes, (b) => alphabet[b % alphabet.length]).join("");
}

/** A player id as it may appear in an address. Firebase uids are up to 128 characters. */
export function isPlayerID(value: string): boolean {
  return /^[A-Za-z0-9]{1,128}$/.test(value);
}

/** A display name as it'll be shown to strangers: printable, trimmed, not too long. A name that is
 *  an email address, as 1.x named an email-and-password player, keeps only the part before the @
 *  (Sawyer, 2026-12-05). */
export function cleanName(value: unknown): string {
  if (typeof value !== "string") return "";
  const name = value.replace(/[\p{C}]/gu, "").trim();
  const isAddress = /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(name);
  return (isAddress ? name.slice(0, name.indexOf("@")) : name).slice(0, 24);
}

/** A flag: two capital letters (an ISO country code, as `Account.country` keeps it; "ZZ" from a
 *  player who chose none), or empty. */
export function isCountry(value: unknown): value is string {
  return typeof value === "string" && /^([A-Z]{2})?$/.test(value);
}
