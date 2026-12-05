// A stand-in for the three Google addresses the claim, the sync and the export read (CLOUDFLARE_PLAN.md
// §9.1): the OAuth token endpoint, Firestore's REST API and Identity Toolkit's. It checks what a real
// one would (the service account's signed assertion, the bearer token, Firestore's field mask) and
// answers from a made-up Firebase the test fills. Both test projects use it: the unit tests hand it to
// the clients as their fetch, the Worker tests put it behind `fetch`. Nothing here reaches Google.

import type { Value } from "../src/google/firestore";
import type { FirebaseUser } from "../src/google/sign-ins";

export const accessToken = "test-access-token";

export interface FakeFirebase {
  /** `users/{uid}` documents, in plain JSON; `createTime` stands apart. */
  users: Map<string, { fields: Record<string, unknown>; createTime?: string }>;
  signIns: FirebaseUser[];
  /** How many a page each list answers: small, so the tests turn pages. */
  firestorePage: number;
  signInPage: number;
  /** Answer every Firestore or Identity Toolkit request with this status, as when Google is down. */
  failWith: number | null;
  /** What was asked of it. */
  tokensMinted: number;
  requests: string[];
}

export function fakeFirebase(): FakeFirebase {
  return { users: new Map(), signIns: [], firestorePage: 1000, signInPage: 1000, failWith: null, tokensMinted: 0, requests: [] };
}

/** A service account's key, as Google Cloud's console downloads it, and its public half. */
export async function testServiceKey(project = "hexchess-2ca93"): Promise<{ json: string; publicKey: CryptoKey }> {
  const pair = (await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const pkcs8 = new Uint8Array((await crypto.subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
  const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...pkcs8)).replace(/.{64}/g, "$&\n")}\n-----END PRIVATE KEY-----\n`;
  const json = JSON.stringify({
    type: "service_account",
    project_id: project,
    private_key_id: "test-key-id",
    private_key: pem,
    client_email: `hexchess-worker@${project}.iam.gserviceaccount.com`,
    token_uri: "https://oauth2.googleapis.com/token",
  });
  return { json, publicKey: pair.publicKey };
}

/** The public half of a PEM key made by vitest.config.ts, for the Worker tests. */
export async function importPublicKey(spkiPem: string): Promise<CryptoKey> {
  const der = Uint8Array.from(atob(spkiPem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey("spki", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
}

/** Answers a request to Google, or returns null for any other address. */
export async function answerGoogle(firebase: FakeFirebase, publicKey: CryptoKey, project: string, url: string, init: RequestInit = {}): Promise<Response | null> {
  const address = new URL(url);
  if (address.href === "https://oauth2.googleapis.com/token") return mintToken(firebase, publicKey, init);
  const firestore = `/v1/projects/${project}/databases/(default)/documents/users`;
  const toolkit = `/v1/projects/${project}/accounts:`;
  const isFirestore = address.host === "firestore.googleapis.com" && decodeURIComponent(address.pathname).startsWith(firestore);
  const isToolkit = address.host === "identitytoolkit.googleapis.com" && address.pathname.startsWith(toolkit);
  if (!isFirestore && !isToolkit) return null;

  firebase.requests.push(`${init.method ?? "GET"} ${address.host}${decodeURIComponent(address.pathname)}`);
  if (new Headers(init.headers).get("Authorization") !== `Bearer ${accessToken}`) return Response.json({ error: { code: 401 } }, { status: 401 });
  if (firebase.failWith) return Response.json({ error: { code: firebase.failWith } }, { status: firebase.failWith });

  if (isFirestore) {
    const mask = address.searchParams.getAll("mask.fieldPaths");
    const rest = decodeURIComponent(address.pathname).slice(firestore.length);
    if (rest.startsWith("/")) {
      const uid = rest.slice(1);
      const user = firebase.users.get(uid);
      return user ? Response.json(document(project, uid, user, mask)) : Response.json({ error: { code: 404 } }, { status: 404 });
    }
    const ids = [...firebase.users.keys()].sort();
    const start = Number(address.searchParams.get("pageToken") ?? 0);
    const size = Math.min(Number(address.searchParams.get("pageSize") ?? 20), firebase.firestorePage);
    const page = ids.slice(start, start + size);
    return Response.json({
      ...(page.length ? { documents: page.map((uid) => document(project, uid, firebase.users.get(uid)!, mask)) } : {}),
      ...(start + size < ids.length ? { nextPageToken: String(start + size) } : {}),
    });
  }

  const method = address.pathname.slice(toolkit.length);
  if (method === "batchGet" && (init.method ?? "GET") === "GET") {
    const start = Number(address.searchParams.get("nextPageToken") ?? 0);
    const size = Math.min(Number(address.searchParams.get("maxResults") ?? 20), firebase.signInPage);
    const page = firebase.signIns.slice(start, start + size);
    // Google repeats the token on the last, empty page.
    return Response.json({ ...(page.length ? { users: page } : {}), nextPageToken: String(Math.min(start + size, firebase.signIns.length)) });
  }
  if (method === "lookup" && init.method === "POST") {
    const asked = (JSON.parse(String(init.body)) as { localId?: string[] }).localId ?? [];
    if (asked.length > 100) return Response.json({ error: { code: 400 } }, { status: 400 });
    const users = firebase.signIns.filter((u) => asked.includes(u.localId));
    return Response.json(users.length ? { kind: "identitytoolkit#GetAccountInfoResponse", users } : { kind: "identitytoolkit#GetAccountInfoResponse" });
  }
  return Response.json({ error: { code: 404 } }, { status: 404 });
}

async function mintToken(firebase: FakeFirebase, publicKey: CryptoKey, init: RequestInit): Promise<Response> {
  const form = new URLSearchParams(String(init.body ?? ""));
  if (init.method !== "POST" || form.get("grant_type") !== "urn:ietf:params:oauth:grant-type:jwt-bearer") return Response.json({ error: "unsupported_grant_type" }, { status: 400 });
  const [head, body, signature] = (form.get("assertion") ?? "").split(".");
  const decode = (part: string) => Uint8Array.from(atob(part.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(part.length / 4) * 4, "=")), (c) => c.charCodeAt(0));
  const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", publicKey, decode(signature ?? ""), new TextEncoder().encode(`${head}.${body}`));
  const claims = JSON.parse(new TextDecoder().decode(decode(body ?? ""))) as Record<string, unknown>;
  const now = Date.now() / 1000;
  const good =
    valid &&
    typeof claims.iss === "string" &&
    claims.iss.endsWith(".iam.gserviceaccount.com") &&
    claims.aud === "https://oauth2.googleapis.com/token" &&
    claims.scope === "https://www.googleapis.com/auth/cloud-platform" &&
    typeof claims.exp === "number" &&
    claims.exp > now &&
    claims.exp - Number(claims.iat) <= 3600;
  if (!good) return Response.json({ error: "invalid_grant" }, { status: 400 });
  firebase.tokensMinted++;
  return Response.json({ access_token: accessToken, expires_in: 3599, token_type: "Bearer" });
}

function document(project: string, uid: string, user: { fields: Record<string, unknown>; createTime?: string }, mask: string[]) {
  const fields = Object.fromEntries(Object.entries(user.fields).filter(([key]) => !mask.length || mask.includes(key)).map(([key, value]) => [key, typed(value)]));
  const time = user.createTime ?? "2024-03-01T12:00:00.000000Z";
  return { name: `projects/${project}/databases/(default)/documents/users/${uid}`, fields, createTime: time, updateTime: time };
}

/** A plain value as Firestore's REST API writes it. */
export function typed(value: unknown): Value {
  if (value === null || value === undefined) return { nullValue: null };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number") return Number.isInteger(value) ? { integerValue: String(value) } : { doubleValue: value };
  if (typeof value === "string") return { stringValue: value };
  if (Array.isArray(value)) return { arrayValue: value.length ? { values: value.map(typed) } : {} };
  return { mapValue: { fields: Object.fromEntries(Object.entries(value as Record<string, unknown>).map(([k, v]) => [k, typed(v)])) } };
}

/** A 1.x sign-in, as Identity Toolkit lists it. */
export function signIn(uid: string, providers: Record<string, string> = {}, created = "1700000000000", email?: string): FirebaseUser {
  return {
    localId: uid,
    createdAt: created,
    ...(email ? { email } : {}),
    providerUserInfo: Object.entries(providers).map(([providerId, rawId]) => ({ providerId, rawId, federatedId: rawId })),
  };
}

/** A tiny JPEG: the marker bytes and some padding, which is all the checks look at. */
export function jpegBase64(seed: number, size = 600): string {
  const bytes = new Uint8Array(size);
  bytes.set([0xff, 0xd8, 0xff, 0xe0]);
  for (let i = 4; i < size; i++) bytes[i] = (i * 31 + seed * 7) & 0xff;
  return btoa(String.fromCharCode(...bytes));
}
