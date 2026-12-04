// RS256 ID tokens checked against a published set of keys (a JWKS): Sign in with Apple's, Google's
// and the old Firebase sign-in's (CLOUDFLARE_PLAN.md §3.1). The keys are kept for an hour an
// isolate, and fetched again at once for a key id the set doesn't have, since each issuer turns its
// keys over now and then.

import { SignInError } from "./errors";
import { fromBase64url } from "./session";

export type Fetcher = (url: string) => Promise<Response>;

export interface IdTokenRules {
  jwks: string;
  /** Any of these. */
  issuers: string[];
  /** Any of these. */
  audiences: string[];
}

/** How far the token's times may be from the server's clock. */
const allowedSkew = 5 * 60;
const keySetLife = 60 * 60 * 1000;
const keySets = new Map<string, { keys: Map<string, CryptoKey>; fetchedAt: number }>();

/** The token's claims, once its signature, issuer, audience and times are good. */
export async function verifyIdToken(
  token: unknown,
  rules: IdTokenRules,
  now = Date.now(),
  fetcher: Fetcher = (url) => fetch(url),
): Promise<Record<string, unknown>> {
  if (typeof token !== "string") throw new SignInError("missing token");
  const parts = token.split(".");
  if (parts.length !== 3) throw new SignInError("not a token");
  const [head, body, signature] = parts;
  let header: Record<string, unknown>;
  let claims: Record<string, unknown>;
  try {
    header = JSON.parse(new TextDecoder().decode(fromBase64url(head)));
    claims = JSON.parse(new TextDecoder().decode(fromBase64url(body)));
  } catch {
    throw new SignInError("unreadable token");
  }
  if (header.alg !== "RS256" || typeof header.kid !== "string") throw new SignInError("unexpected token algorithm");

  const key = await keyFor(rules.jwks, header.kid, now, fetcher);
  let valid = false;
  try {
    valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, fromBase64url(signature), new TextEncoder().encode(`${head}.${body}`));
  } catch {
    valid = false;
  }
  if (!valid) throw new SignInError("the token's signature doesn't match");

  const seconds = Math.floor(now / 1000);
  if (typeof claims.iss !== "string" || !rules.issuers.includes(claims.iss)) throw new SignInError("wrong issuer");
  const audiences = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (!audiences.some((aud) => typeof aud === "string" && rules.audiences.includes(aud))) throw new SignInError("wrong audience");
  if (typeof claims.exp !== "number" || claims.exp + allowedSkew < seconds) throw new SignInError("the token has expired");
  if (typeof claims.iat === "number" && claims.iat - allowedSkew > seconds) throw new SignInError("the token is from the future");
  if (typeof claims.sub !== "string" || !claims.sub || claims.sub.length > 255) throw new SignInError("the token names nobody");
  return claims;
}

async function keyFor(url: string, kid: string, now: number, fetcher: Fetcher): Promise<CryptoKey> {
  const cached = keySets.get(url);
  if (cached && now - cached.fetchedAt < keySetLife && cached.keys.has(kid)) return cached.keys.get(kid)!;
  const response = await fetcher(url);
  if (!response.ok) throw new SignInError("couldn't fetch the signing keys");
  const body = (await response.json()) as { keys?: JsonWebKey[] };
  const keys = new Map<string, CryptoKey>();
  for (const jwk of body.keys ?? []) {
    const id = (jwk as { kid?: unknown }).kid;
    if (jwk.kty !== "RSA" || typeof id !== "string") continue;
    keys.set(id, await crypto.subtle.importKey("jwk", { kty: "RSA", n: jwk.n, e: jwk.e }, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]));
  }
  keySets.set(url, { keys, fetchedAt: now });
  const key = keys.get(kid);
  if (!key) throw new SignInError("unknown signing key");
  return key;
}

/** Forgets every key set fetched: for tests that sign with keys of their own. */
export function forgetKeySets(): void {
  keySets.clear();
}
