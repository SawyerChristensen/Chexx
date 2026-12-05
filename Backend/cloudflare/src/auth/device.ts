// This device: a random 32-byte secret the app makes once and keeps in the keychain
// (CLOUDFLARE_PLAN.md §3.1, Pocket Poker's `guest.ts`). Every account signed in on a device holds
// the device as one of its identities, so the secret alone signs the app in again when a token runs
// out. The server stores only a hash: whoever holds the secret is that device.

import { SignInError } from "./errors";
import { base64url } from "./session";

/** 32 random bytes, base64url without padding: what the app makes. */
const secretPattern = /^[A-Za-z0-9_-]{43}$/;

export function readDeviceSecret(value: unknown): string {
  if (typeof value !== "string" || !secretPattern.test(value)) throw new SignInError("bad device secret");
  return value;
}

/** The device's identity: a hash of its secret. */
export async function deviceSubject(secret: string): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`device:${secret}`)));
  return base64url(digest);
}
