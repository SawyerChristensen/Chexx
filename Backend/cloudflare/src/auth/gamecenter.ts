// Game Center sign-in, copied from Pocket Poker's Worker (`server/src/auth/gamecenter.ts`). The app
// asks Game Center for an identity-verification signature
// (`GKLocalPlayer.fetchItemsForIdentityVerificationSignature`) and posts it here; Apple signed it with
// the key in the certificate at `publicKeyURL`, over the player's team ID, the app's bundle ID, the
// timestamp and the salt. A certificate that isn't on an apple.com host proves nothing, so that's
// the first thing checked. CLOUDFLARE_PLAN.md §3.1. The one change: `displayName` is the player's
// Game Center alias, which a Game Center account is named after.

import { certificateBytes, parseCertificate } from "./der";
import { SignInError } from "./errors";

export interface GameCenterProof {
  publicKeyURL: string;
  /** Base64. */
  signature: string;
  /** Base64. */
  salt: string;
  timestamp: number;
  teamPlayerID: string;
  bundleID: string;
  displayName?: string;
}

export { SignInError };

type Fetcher = (url: string) => Promise<Response>;

const certificates = new Map<string, { key: CryptoKey; notBefore: number; notAfter: number; fetchedAt: number }>();
const certificateCacheLife = 6 * 60 * 60 * 1000;
/** How far a signature's timestamp may be from the server's clock. */
const allowedSkew = 10 * 60 * 1000;

export function readProof(value: unknown): GameCenterProof {
  const v = (value ?? {}) as Record<string, unknown>;
  const text = (key: string) => {
    if (typeof v[key] !== "string" || !(v[key] as string).length) throw new SignInError(`missing ${key}`);
    return v[key] as string;
  };
  if (typeof v.timestamp !== "number" || !Number.isSafeInteger(v.timestamp) || v.timestamp <= 0) throw new SignInError("missing timestamp");
  return {
    publicKeyURL: text("publicKeyURL"),
    signature: text("signature"),
    salt: text("salt"),
    timestamp: v.timestamp,
    teamPlayerID: text("teamPlayerID"),
    bundleID: text("bundleID"),
    displayName: typeof v.displayName === "string" ? v.displayName : undefined,
  };
}

/** Checks a proof, returning the player it's for. */
export async function verifyGameCenter(
  proof: GameCenterProof,
  bundleID: string,
  now = Date.now(),
  // Kept at the Cloudflare location for as long as an isolate keeps it, so a fresh isolate there
  // doesn't go to Apple for it again.
  fetcher: Fetcher = (url) => fetch(url, { cf: { cacheEverything: true, cacheTtl: certificateCacheLife / 1000 } } as RequestInit),
): Promise<{ teamPlayerID: string }> {
  let url: URL;
  try {
    url = new URL(proof.publicKeyURL);
  } catch {
    throw new SignInError("bad key URL");
  }
  if (url.protocol !== "https:" || !(url.hostname === "apple.com" || url.hostname.endsWith(".apple.com"))) {
    throw new SignInError("the key isn't Apple's");
  }
  if (proof.bundleID !== bundleID) throw new SignInError("wrong app");
  const signedAt = proof.timestamp < 1e12 ? proof.timestamp * 1000 : proof.timestamp;
  if (Math.abs(now - signedAt) > allowedSkew) throw new SignInError("the signature is stale");

  const key = await certificateKey(url.toString(), now, fetcher);
  const encoder = new TextEncoder();
  const timestamp = new Uint8Array(8);
  new DataView(timestamp.buffer).setBigUint64(0, BigInt(proof.timestamp));
  const payload = concat(encoder.encode(proof.teamPlayerID), encoder.encode(proof.bundleID), timestamp, decodeBase64(proof.salt));
  const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, decodeBase64(proof.signature), payload);
  if (!valid) throw new SignInError("the signature doesn't match");
  return { teamPlayerID: proof.teamPlayerID };
}

async function certificateKey(url: string, now: number, fetcher: Fetcher): Promise<CryptoKey> {
  const cached = certificates.get(url);
  if (cached && now - cached.fetchedAt < certificateCacheLife) {
    if (now < cached.notBefore || now > cached.notAfter) throw new SignInError("Apple's certificate has expired");
    return cached.key;
  }
  const response = await fetcher(url);
  if (!response.ok) throw new SignInError("couldn't fetch Apple's certificate");
  const der = certificateBytes(new Uint8Array(await response.arrayBuffer()));
  let info;
  try {
    info = parseCertificate(der);
  } catch {
    throw new SignInError("couldn't read Apple's certificate");
  }
  if (now < info.notBefore.getTime() || now > info.notAfter.getTime()) throw new SignInError("Apple's certificate has expired");
  const key = await crypto.subtle.importKey("spki", info.spki, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  certificates.set(url, { key, notBefore: info.notBefore.getTime(), notAfter: info.notAfter.getTime(), fetchedAt: now });
  return key;
}

function decodeBase64(text: string): Uint8Array<ArrayBuffer> {
  try {
    return Uint8Array.from(atob(text), (c) => c.charCodeAt(0));
  } catch {
    throw new SignInError("bad base64");
  }
}

function concat(...parts: Uint8Array[]): Uint8Array<ArrayBuffer> {
  const result = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let offset = 0;
  for (const part of parts) {
    result.set(part, offset);
    offset += part.length;
  }
  return result;
}
