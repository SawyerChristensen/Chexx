// The server's own session tokens, handed out once a player has proved who they are, as Pocket
// Poker's (`server/src/auth/session.ts`, copied): `base64url(claims).base64url(HMAC-SHA256(claims))`.
// Twelve hours, then the app signs in again with the device's secret, with no screen
// (CLOUDFLARE_PLAN.md §3.2). The server keeps no list.

export interface Claims {
  /** The player: a `players` row's id. */
  sub: string;
  /** Seconds since 1970. */
  exp: number;
}

export const tokenLifetime = 12 * 60 * 60;

const encoder = new TextEncoder();

export function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function fromBase64url(text: string): Uint8Array<ArrayBuffer> {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(text.length / 4) * 4, "=");
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

/** The secret's key, imported once an isolate rather than once a request. */
let imported: { secret: string; key: Promise<CryptoKey> } | null = null;

function key(secret: string): Promise<CryptoKey> {
  if (imported?.secret !== secret) {
    imported = { secret, key: crypto.subtle.importKey("raw", encoder.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]) };
  }
  return imported.key;
}

export async function issueToken(player: string, secret: string, now = Date.now()): Promise<{ token: string; expires: number }> {
  if (!secret) throw new Error("SESSION_SECRET isn't set");
  const exp = Math.floor(now / 1000) + tokenLifetime;
  const body = base64url(encoder.encode(JSON.stringify({ sub: player, exp } satisfies Claims)));
  const signature = new Uint8Array(await crypto.subtle.sign("HMAC", await key(secret), encoder.encode(body)));
  return { token: `${body}.${base64url(signature)}`, expires: exp * 1000 };
}

export async function verifyToken(token: string, secret: string, now = Date.now()): Promise<Claims | null> {
  if (!secret) return null;
  const [body, signature, extra] = token.split(".");
  if (!body || !signature || extra !== undefined) return null;
  let valid = false;
  try {
    valid = await crypto.subtle.verify("HMAC", await key(secret), fromBase64url(signature), encoder.encode(body));
  } catch {
    return null;
  }
  if (!valid) return null;
  try {
    const claims = JSON.parse(new TextDecoder().decode(fromBase64url(body))) as Claims;
    if (typeof claims.sub !== "string" || typeof claims.exp !== "number") return null;
    return claims.exp * 1000 > now ? claims : null;
  } catch {
    return null;
  }
}

/** The claims on a request's `Authorization: Bearer` token, or null. */
export async function authenticate(request: Request, secret: string): Promise<Claims | null> {
  const header = request.headers.get("Authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(header);
  return match ? verifyToken(match[1].trim(), secret) : null;
}
