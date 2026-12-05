// A 1.x player as Firebase holds them, and the rules that bring them over (CLOUDFLARE_PLAN.md §6.1,
// items 4 to 7). The launch-day import, the claim on first launch and the nightly sync all go
// through `legacyPlayer`, so a player comes over the same way whichever of the three brings them.
// Pure: it loads in Node (the scripts) and in the Worker.

import { cleanName, isPlayerID, type Identity, type Progress } from "../accounts/model";
import { avatarVersion, isJPEG, maxAvatarBytes } from "../avatar/avatar";
import type { FirestoreDocument } from "../google/firestore";
import type { FirebaseUser } from "../google/sign-ins";
import { START } from "../games/elo";

/** The fields of a `users` document that come over. Device tokens and the email stay in Firestore. */
export const userFields = ["displayName", "country", "eloScore", "profileImageURL", "avatar", "gameCenterPhotoBase64", "achievements", "achievementProgress"];

/** What a Firebase sign-in says of a player. */
export interface LegacySignIn {
  /** Each way in: `apple.com`, `google.com`, `password`, `gc.apple.com`. None for a guest. */
  providers: string[];
  /** When they joined, in milliseconds; null if not known (the claim's token doesn't say). */
  created: number | null;
  email: string | null;
  /** Apple's `sub`: the same for every app of the team, and what 2.0's Sign in with Apple proves. */
  apple: string | null;
  /** Google's `sub`. */
  google: string | null;
  /** The Game Center id Firebase holds, if any: only test accounts have one (§3.1). */
  gameCenter: string | null;
}

/** What a `users` document holds, read but not yet judged. */
export interface LegacyDocument {
  name: string;
  country: string;
  /** `eloScore`, or null if the document has none. */
  rating: number | null;
  achievements: Record<string, boolean>;
  progress: Progress;
  /** 1.x's Google photo: a link. */
  photoURL: string | null;
  /** A JPEG in base64: 2.0's `avatar`, else 1.x's `gameCenterPhotoBase64`. */
  photo: string | null;
  /** When the document was made, in milliseconds. */
  created: number | null;
}

/** One uid's sign-in and document, either of which may be missing: one line of the export. */
export interface LegacyEntry {
  uid: string;
  signIn: LegacySignIn | null;
  document: LegacyDocument | null;
}

/** What a document puts on a player's profile: what the claim and the sync refresh. */
export interface LegacyProfile {
  uid: string;
  name: string;
  country: string;
  /** The rating to bring over: the document's, or 1,000 if it has none. */
  elo: number;
  /** Whether the document had a rating of its own. */
  rated: boolean;
  achievements: Record<string, boolean>;
  progress: Progress;
  photoURL: string | null;
  /** A JPEG fit for the bucket, with its version; null if there's none or it isn't fit. */
  photo: { base64: string; version: string } | null;
  /** The document had a photo, but not a JPEG of at most 64 KB: it stays behind. */
  photoLeftOut: boolean;
}

/** A player the import, the claim or the sync brings over. */
export interface LegacyPlayer extends LegacyProfile {
  /** When they joined 1.x: their account's age, which decides which of two accounts is kept. */
  joined: number;
  /** An email-and-password player's email (§6.1, item 6); null for everyone else. */
  email: string | null;
  /** The ways back into the account: the Firebase uid always, then Apple, Google and Game Center. */
  identities: Identity[];
}

/** Why an entry is not brought over. */
export type Skip =
  /** An anonymous sign-in: a guest keeps nothing (§6.1, item 5). */
  | "guest"
  /** A sign-in with no document: nothing to bring. */
  | "noDocument"
  /** A document whose sign-in is gone: the account was deleted, and stays deleted. */
  | "noSignIn"
  /** A uid that can't be a player's id. Firebase never makes one. */
  | "badID";

export type Judged = { player: LegacyPlayer } | { skip: Skip };

/** §6.1's items 4 to 7: every player keeps their uid; guests, and sign-ins with nothing to bring,
 *  are left; an email player comes with their email but no password; a Game Center id only if it
 *  is a `teamPlayerID`. */
export async function legacyPlayer(entry: LegacyEntry, now: number): Promise<Judged> {
  if (!isPlayerID(entry.uid)) return { skip: "badID" };
  const signIn = entry.signIn;
  if (!signIn) return { skip: "noSignIn" };
  if (!signIn.providers.length) return { skip: "guest" };
  if (!entry.document) return { skip: "noDocument" };

  const profile = await legacyProfile(entry.uid, entry.document);
  const identities: Identity[] = [{ kind: "firebase", subject: entry.uid }];
  if (signIn.apple) identities.push({ kind: "apple", subject: signIn.apple });
  if (signIn.google) identities.push({ kind: "google", subject: signIn.google });
  if (signIn.gameCenter?.startsWith("T:")) identities.push({ kind: "gamecenter", subject: signIn.gameCenter });
  return {
    player: {
      ...profile,
      joined: signIn.created ?? entry.document.created ?? now,
      email: signIn.providers.includes("password") && signIn.email ? signIn.email : null,
      identities,
    },
  };
}

/** The profile a document gives, checked as 2.0 checks what an app sends it. */
export async function legacyProfile(uid: string, document: LegacyDocument): Promise<LegacyProfile> {
  // 1.x wrote its placeholders into the document now and then ("none found on hard drive").
  const name = /^none found on /.test(document.name) ? "" : cleanName(withoutAddress(document.name));
  const country = /^[A-Za-z]{2}$/.test(document.country) ? document.country.toUpperCase() : "";
  const rated = document.rating !== null && Number.isFinite(document.rating);
  const achievements: Record<string, boolean> = {};
  for (const [id, unlocked] of Object.entries(document.achievements)) if (unlocked === true && isAchievementID(id)) achievements[id] = true;
  const progress: Progress = {};
  const wins = document.progress.totalWins;
  if (typeof wins === "number" && Number.isSafeInteger(wins) && wins > 0) progress.totalWins = wins;
  const openings = [...new Set((document.progress.winningOpenings ?? []).filter(isAchievementID))].sort().slice(0, 1000);
  if (openings.length) progress.winningOpenings = openings;
  const photoURL = document.photoURL && /^https:\/\/\S+$/.test(document.photoURL) && document.photoURL.length <= 2048 ? document.photoURL : null;
  const photo = document.photo ? await checkPhoto(document.photo) : null;
  return {
    uid,
    name,
    country,
    elo: rated ? Math.round(document.rating!) : START,
    rated,
    achievements,
    progress,
    photoURL,
    photo,
    photoLeftOut: document.photo !== null && photo === null,
  };
}

/** A base64 JPEG of at most 64 KB, as `PUT /v1/me/avatar` takes, with its version; else null. */
/** 1.x named an email-and-password player after their email address, and 2.0's leaderboard is for
 *  strangers: a name that is an address keeps only the part before the @ (Sawyer, 2026-12-05). */
function withoutAddress(name: string): string {
  const trimmed = name.trim();
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(trimmed) ? trimmed.slice(0, trimmed.indexOf("@")) : name;
}

async function checkPhoto(base64: string): Promise<{ base64: string; version: string } | null> {
  let bytes: Uint8Array<ArrayBuffer>;
  try {
    bytes = Uint8Array.from(atob(base64.replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  } catch {
    return null;
  }
  if (!isJPEG(bytes) || bytes.length > maxAvatarBytes) return null;
  return { base64: base64.replace(/\s+/g, ""), version: await avatarVersion(bytes) };
}

export function photoBytes(photo: { base64: string }): Uint8Array<ArrayBuffer> {
  return Uint8Array.from(atob(photo.base64), (c) => c.charCodeAt(0));
}

function isAchievementID(value: unknown): value is string {
  return typeof value === "string" && /^[A-Za-z0-9_.-]{1,64}$/.test(value);
}

// MARK: Reading what Google sends

/** A `users` document, read. Anything of the wrong type reads as missing. */
export function documentFrom(document: Pick<FirestoreDocument, "fields" | "created">): LegacyDocument {
  const f = document.fields;
  const text = (value: unknown) => (typeof value === "string" ? value : "");
  const map = (value: unknown) => (typeof value === "object" && value !== null && !Array.isArray(value) ? (value as Record<string, unknown>) : {});
  const achievements: Record<string, boolean> = {};
  for (const [id, unlocked] of Object.entries(map(f.achievements))) if (typeof unlocked === "boolean") achievements[id] = unlocked;
  const progress = map(f.achievementProgress);
  const avatar = text(f.avatar) || text(f.gameCenterPhotoBase64);
  return {
    name: text(f.displayName),
    country: text(f.country),
    rating: typeof f.eloScore === "number" && Number.isFinite(f.eloScore) ? f.eloScore : null,
    achievements,
    progress: {
      ...(typeof progress.totalWins === "number" ? { totalWins: progress.totalWins } : {}),
      ...(Array.isArray(progress.winningOpenings) ? { winningOpenings: progress.winningOpenings.filter((o): o is string => typeof o === "string") } : {}),
    },
    photoURL: text(f.profileImageURL) || null,
    photo: avatar || null,
    created: document.created,
  };
}

/** A sign-in, as Identity Toolkit lists it. */
export function signInFrom(user: FirebaseUser): LegacySignIn {
  const infos = user.providerUserInfo ?? [];
  const id = (provider: string) => {
    const info = infos.find((i) => i.providerId === provider);
    return info?.rawId || info?.federatedId || null;
  };
  const created = Number(user.createdAt);
  return {
    providers: [...new Set(infos.map((i) => i.providerId).filter((p): p is string => typeof p === "string" && p.length > 0))].sort(),
    created: Number.isFinite(created) && created > 0 ? created : null,
    email: user.email ?? null,
    apple: id("apple.com"),
    google: id("google.com"),
    gameCenter: id("gc.apple.com"),
  };
}

/** A sign-in, as the claim's Firebase ID token describes it: its `firebase.identities` and
 *  `sign_in_provider` claims (Firebase's *Verify ID Tokens*). The token doesn't say when the player
 *  joined, so the document's age stands in. */
export function signInFromToken(firebase: { identities?: Record<string, unknown>; sign_in_provider?: unknown }, email: string | null): LegacySignIn {
  const identities = firebase.identities ?? {};
  const first = (provider: string) => {
    const ids = identities[provider];
    return Array.isArray(ids) && typeof ids[0] === "string" ? ids[0] : null;
  };
  const providers = new Set(Object.keys(identities).filter((p) => p !== "email"));
  if (typeof firebase.sign_in_provider === "string" && firebase.sign_in_provider !== "anonymous" && firebase.sign_in_provider !== "custom") providers.add(firebase.sign_in_provider);
  return { providers: [...providers].sort(), created: null, email, apple: first("apple.com"), google: first("google.com"), gameCenter: first("gc.apple.com") };
}
