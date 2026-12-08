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
  totalWins?: number;
  winningOpenings?: string[];
}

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

/** What `kept` holds once `theirs` is added to it: every achievement either has, the larger
 *  `totalWins`, both sets of winning openings, and their flag if the kept account has none. Not the
 *  rating: the kept account's stands. */
export function earnings(theirs: Account, kept: Account): Pick<Account, "achievements" | "progress" | "country"> {
  const achievements = { ...kept.achievements };
  for (const [id, unlocked] of Object.entries(theirs.achievements)) if (unlocked === true) achievements[id] = true;

  const progress: Progress = { ...kept.progress };
  const theirWins = theirs.progress.totalWins ?? 0;
  if (theirWins > (kept.progress.totalWins ?? 0)) progress.totalWins = theirWins;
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
