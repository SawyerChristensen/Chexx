// What the Worker tests share: requests to the Worker as the app makes them, proofs signed with keys
// made for the test, a stand-in for every outside address, and sockets.

import { env, exports } from "cloudflare:workers";
import { vi } from "vitest";
import { appleKeys, firebaseKeys, googleKeys, sha256Hex } from "../../src/auth/idtokens";
import { base64url } from "../../src/auth/session";
import { forgetGoogleTokens } from "../../src/google/service-account";
import { answerGoogle, fakeFirebase, importPublicKey, type FakeFirebase } from "../fake-google";

export const origin = "https://hexchess.test";

export interface Call {
  method?: string;
  body?: unknown;
  token?: string;
  headers?: Record<string, string>;
}

/** A request to the Worker, from an app of version 2.0 at an address of its own (so the sign-in
 *  limit, counted by address, never trips across a whole file). */
export function call(path: string, { method = "GET", body, token, headers = {} }: Call = {}): Promise<Response> {
  const init: RequestInit = {
    method,
    headers: {
      "X-HexChess-Client": "iOS/2.0 (1)",
      "CF-Connecting-IP": `10.0.${Math.floor(Math.random() * 255)}.${Math.floor(Math.random() * 255)}`,
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(body !== undefined && !(body instanceof Uint8Array) ? { "Content-Type": "application/json" } : {}),
      ...headers,
    },
    body: body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body),
  };
  return exports.default.fetch(new Request(origin + path, init));
}

export async function callJSON<T = Record<string, unknown>>(path: string, options: Call = {}): Promise<{ status: number; body: T }> {
  const response = await call(path, options);
  const text = await response.text();
  return { status: response.status, body: (text ? JSON.parse(text) : null) as T };
}

/** A phone: its secret, as the app keeps it in the keychain. */
export function newDevice(): string {
  return base64url(crypto.getRandomValues(new Uint8Array(32)));
}

export interface Session {
  status: number;
  token: string;
  player: { id: string; name: string; elo: number | null; guest: boolean; identities: string[]; country: string; achievements: Record<string, boolean>; progress: { totalWins?: number; winningOpenings?: string[] } };
  happened: string;
  legacy?: string;
  error?: string;
}

export async function signIn(device: string, proof: unknown = { kind: "device" }, legacy?: { firebaseIdToken: string }): Promise<Session> {
  const { status, body } = await callJSON<Session>("/v1/session", { method: "POST", body: { proof, device: { secret: device }, ...(legacy ? { legacy } : {}) } });
  return { ...body, status };
}

/** A made-up player, as `wrangler dev` allows: `{kind: "dev", name}`. Rated, like Game Center. */
export async function devPlayer(name: string, device = newDevice()): Promise<Session & { device: string }> {
  return { ...(await signIn(device, { kind: "dev", name })), device };
}

/** A guest: the device alone. */
export async function guest(device = newDevice()): Promise<Session & { device: string }> {
  return { ...(await signIn(device)), device };
}

// MARK: Outside addresses

let jwkSigner: { key: CryptoKey; jwk: JsonWebKey } | null = null;

async function signer() {
  if (!jwkSigner) {
    const pair = (await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
    const jwk = (await crypto.subtle.exportKey("jwk", pair.publicKey)) as JsonWebKey;
    jwkSigner = { key: pair.privateKey, jwk: { kty: "RSA", n: jwk.n, e: jwk.e, kid: "test-key", alg: "RS256" } as JsonWebKey };
  }
  return jwkSigner;
}

function decodeBase64(text: string): Uint8Array<ArrayBuffer> {
  return Uint8Array.from(atob(text), (c) => c.charCodeAt(0));
}

/** The made-up 1.x Firebase that the Worker's reads of Firestore and Identity Toolkit reach: empty
 *  at the start of each test, for the test to fill. */
export const google: { firebase: FakeFirebase } = { firebase: fakeFirebase() };
let googlePublicKey: Promise<CryptoKey> | null = null;

/** Answers what the Worker fetches from Apple and Google with the test's own keys, and Firebase from
 *  `google.firebase`; anything else fails the test, so nothing leaves the Mac. Returns the addresses
 *  fetched. */
export function standInForTheWorld(): string[] {
  const fetched: string[] = [];
  google.firebase = fakeFirebase();
  forgetGoogleTokens();
  googlePublicKey ??= importPublicKey(env.TEST_GOOGLE_PUBLIC_KEY);
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
    fetched.push(url);
    if ([appleKeys, googleKeys, firebaseKeys].includes(url)) return Response.json({ keys: [(await signer()).jwk] });
    if (/^https:\/\/static\.gc\.apple\.com\//.test(url)) return new Response(decodeBase64(env.TEST_GC_CERT));
    const answer = await answerGoogle(google.firebase, await googlePublicKey!, env.FIREBASE_PROJECT, url, init);
    if (answer) return answer;
    throw new Error(`the test reached ${url}`);
  });
  return fetched;
}

export async function idToken(claims: Record<string, unknown>): Promise<string> {
  const { key } = await signer();
  const encode = (value: unknown) => base64url(new TextEncoder().encode(JSON.stringify(value)));
  const now = Math.floor(Date.now() / 1000);
  const head = encode({ alg: "RS256", kid: "test-key", typ: "JWT" });
  const body = encode({ iat: now - 5, exp: now + 3600, ...claims });
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${body}`)));
  return `${head}.${body}.${base64url(signature)}`;
}

export async function appleProof(sub: string) {
  const nonce = crypto.randomUUID();
  return { kind: "apple", nonce, identityToken: await idToken({ iss: "https://appleid.apple.com", aud: env.BUNDLE_ID, sub, nonce: await sha256Hex(nonce) }) };
}

export async function googleProof(sub: string, picture?: string) {
  return { kind: "google", idToken: await idToken({ iss: "https://accounts.google.com", aud: env.GOOGLE_CLIENT_IDS.split(",")[0], sub, ...(picture ? { picture } : {}) }) };
}

/** A 1.x player's Firebase ID token. `identities` is its `firebase.identities` claim: each way in
 *  the account has, as Firebase writes it (`{"apple.com": ["<sub>"]}`). */
export async function firebaseToken(uid: string, provider = "apple.com", identities: Record<string, string[]> = {}, email?: string) {
  return idToken({
    iss: `https://securetoken.google.com/${env.FIREBASE_PROJECT}`,
    aud: env.FIREBASE_PROJECT,
    sub: uid,
    auth_time: Math.floor(Date.now() / 1000) - 60,
    ...(email ? { email } : {}),
    firebase: { sign_in_provider: provider, identities },
  });
}

/** Game Center's proof for `teamPlayerID`, signed the way Apple signs it, with the test's
 *  certificate's key. */
export async function gameCenterProof(teamPlayerID: string, alias: string) {
  const pem = env.TEST_GC_KEY.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey("pkcs8", decodeBase64(pem), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const timestamp = Date.now();
  const time = new Uint8Array(8);
  new DataView(time.buffer).setBigUint64(0, BigInt(timestamp));
  const enc = new TextEncoder();
  const parts = [enc.encode(teamPlayerID), enc.encode(env.BUNDLE_ID), time, salt];
  const message = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let offset = 0;
  for (const part of parts) {
    message.set(part, offset);
    offset += part.length;
  }
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, message));
  return {
    kind: "gamecenter",
    publicKeyURL: "https://static.gc.apple.com/public-key/gc-prod-test.cer",
    signature: btoa(String.fromCharCode(...signature)),
    salt: btoa(String.fromCharCode(...salt)),
    timestamp,
    teamPlayerID,
    bundleID: env.BUNDLE_ID,
    displayName: alias,
  };
}

// MARK: Sockets

export interface Socket {
  ws: WebSocket;
  frames: Record<string, unknown>[];
  /** The next frame of type `t` not yet taken, waiting for it if need be. */
  next(t: string, timeout?: number): Promise<Record<string, unknown>>;
  send(frame: unknown): void;
  closed: Promise<{ code: number; reason: string }>;
}

export async function openSocket(path: string, token: string): Promise<Socket> {
  const response = await call(path, { token, headers: { Upgrade: "websocket" } });
  if (response.status !== 101 || !response.webSocket) throw new Error(`no socket: ${response.status} ${await response.text()}`);
  const ws = response.webSocket;
  ws.accept();
  const frames: Record<string, unknown>[] = [];
  const taken = new Set<Record<string, unknown>>();
  const waiters: (() => void)[] = [];
  ws.addEventListener("message", (event) => {
    frames.push(JSON.parse(event.data as string));
    for (const wake of waiters.splice(0)) wake();
  });
  const closed = new Promise<{ code: number; reason: string }>((resolve) => ws.addEventListener("close", (event) => resolve({ code: event.code, reason: event.reason })));
  return {
    ws,
    frames,
    closed,
    send: (frame) => ws.send(JSON.stringify(frame)),
    async next(t, timeout = 5000) {
      const deadline = Date.now() + timeout;
      for (;;) {
        const frame = frames.find((f) => f.t === t && !taken.has(f));
        if (frame) {
          taken.add(frame);
          return frame;
        }
        if (Date.now() > deadline) throw new Error(`no "${t}" frame; had ${JSON.stringify(frames)}`);
        await new Promise<void>((resolve) => {
          waiters.push(resolve);
          setTimeout(resolve, 50);
        });
      }
    },
  };
}
