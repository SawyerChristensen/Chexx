// The three ID tokens a 1.x player brings back (CLOUDFLARE_PLAN.md §3.1): Sign in with Apple's,
// Google's (also *Link Google Account*), and the old Firebase sign-in's, for the claim on first
// launch (§6.2). Each names a person by its `sub`: an Apple `sub` is what Firebase stored as the
// `apple.com` id, a Google `sub` its `google.com` id, and a Firebase `sub` the 1.x player's uid.

import { SignInError } from "./errors";
import { verifyIdToken, type Fetcher } from "./jwt";

export interface IdTokenConfig {
  BUNDLE_ID: string;
  /** Comma-separated: the iOS client id (`GIDClientID`), and Android's later. */
  GOOGLE_CLIENT_IDS: string;
  FIREBASE_PROJECT: string;
}

export interface Person {
  sub: string;
  name?: string;
  email?: string;
  picture?: string;
  /** A Firebase token's own claims: the ways in its account has (`identities`), and the one it was
   *  signed in with. The claim brings a player over by them (legacy/players.ts, `signInFromToken`). */
  firebase?: { identities?: Record<string, unknown>; sign_in_provider?: unknown };
}

export const appleKeys = "https://appleid.apple.com/auth/keys";
export const googleKeys = "https://www.googleapis.com/oauth2/v3/certs";
export const firebaseKeys = "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";

/** Sign in with Apple: the identity token, and the raw nonce whose SHA-256 (hex, as `Account` makes
 *  it) the app put in the request. */
export async function verifyApple(token: unknown, rawNonce: unknown, config: IdTokenConfig, now = Date.now(), fetcher?: Fetcher): Promise<Person> {
  if (typeof rawNonce !== "string" || !rawNonce) throw new SignInError("missing nonce");
  const claims = await verifyIdToken(token, { jwks: appleKeys, issuers: ["https://appleid.apple.com"], audiences: [config.BUNDLE_ID] }, now, fetcher);
  if (claims.nonce !== (await sha256Hex(rawNonce))) throw new SignInError("wrong nonce");
  return { sub: claims.sub as string, email: text(claims.email) };
}

export async function verifyGoogle(token: unknown, config: IdTokenConfig, now = Date.now(), fetcher?: Fetcher): Promise<Person> {
  const audiences = config.GOOGLE_CLIENT_IDS.split(",").map((id) => id.trim()).filter(Boolean);
  const claims = await verifyIdToken(token, { jwks: googleKeys, issuers: ["accounts.google.com", "https://accounts.google.com"], audiences }, now, fetcher);
  return { sub: claims.sub as string, name: text(claims.name), email: text(claims.email), picture: text(claims.picture) };
}

/** A 1.x player's Firebase sign-in. A guest's (anonymous) proves nothing worth keeping. */
export async function verifyFirebase(token: unknown, config: IdTokenConfig, now = Date.now(), fetcher?: Fetcher): Promise<Person> {
  const project = config.FIREBASE_PROJECT;
  const claims = await verifyIdToken(token, { jwks: firebaseKeys, issuers: [`https://securetoken.google.com/${project}`], audiences: [project] }, now, fetcher);
  if (typeof claims.auth_time === "number" && claims.auth_time - 300 > now / 1000) throw new SignInError("signed in in the future");
  const firebase = typeof claims.firebase === "object" && claims.firebase !== null ? (claims.firebase as NonNullable<Person["firebase"]>) : {};
  if (firebase.sign_in_provider === "anonymous") throw new SignInError("a guest's sign-in");
  return { sub: claims.sub as string, name: text(claims.name), email: text(claims.email), picture: text(claims.picture), firebase };
}

export async function sha256Hex(value: string): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  return Array.from(digest, (b) => b.toString(16).padStart(2, "0")).join("");
}

function text(value: unknown): string | undefined {
  return typeof value === "string" && value ? value : undefined;
}
