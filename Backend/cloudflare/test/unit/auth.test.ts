// Every proof the server takes (CLOUDFLARE_PLAN.md §3.1, §3.2), checked against keys made here:
// session tokens, device secrets, Game Center's signature over a certificate made with openssl, and
// the RS256 ID tokens of Sign in with Apple, Google and 1.x's Firebase sign-in. Nothing is fetched:
// each test hands the check a fetcher that serves its own keys.

import { execFileSync } from "node:child_process";
import { createSign, randomBytes } from "node:crypto";
import { mkdtempSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { beforeAll, beforeEach, describe, expect, it } from "vitest";
import { deviceSubject, readDeviceSecret } from "../../src/auth/device";
import { SignInError } from "../../src/auth/errors";
import { verifyGameCenter, type GameCenterProof } from "../../src/auth/gamecenter";
import { appleKeys, firebaseKeys, googleKeys, sha256Hex, verifyApple, verifyFirebase, verifyGoogle } from "../../src/auth/idtokens";
import { forgetKeySets } from "../../src/auth/jwt";
import { checkProof } from "../../src/auth/proofs";
import { base64url, issueToken, verifyToken } from "../../src/auth/session";

const config = { BUNDLE_ID: "SawyerChristensen.Chexx", GOOGLE_CLIENT_IDS: "ios-client.apps.googleusercontent.com, android-client.apps.googleusercontent.com", FIREBASE_PROJECT: "hexchess-2ca93" };
const now = Date.UTC(2026, 11, 4, 12);
const seconds = Math.floor(now / 1000);

describe("session tokens", () => {
  it("round-trip, and stop working when they expire or are tampered with", async () => {
    const { token, expires } = await issueToken("player1", "secret", now);
    expect((await verifyToken(token, "secret", now))?.sub).toBe("player1");
    expect(expires).toBe(now + 12 * 60 * 60 * 1000);
    expect(await verifyToken(token, "secret", expires + 1000)).toBeNull();
    expect(await verifyToken(token, "another secret", now)).toBeNull();
    const [, signature] = token.split(".");
    const forged = base64url(new TextEncoder().encode(JSON.stringify({ sub: "player2", exp: expires })));
    expect(await verifyToken(`${forged}.${signature}`, "secret", now)).toBeNull();
    expect(await verifyToken("nonsense", "secret", now)).toBeNull();
  });
});

describe("a device's secret", () => {
  const secret = base64url(new Uint8Array(32).fill(7));

  it("is 32 bytes of base64url, and names the same device every time", async () => {
    expect(readDeviceSecret(secret)).toBe(secret);
    expect(await deviceSubject(secret)).toBe(await deviceSubject(secret));
    expect(await deviceSubject(secret)).not.toBe(await deviceSubject(base64url(new Uint8Array(32).fill(8))));
    // The secret itself is never what's stored.
    expect(await deviceSubject(secret)).not.toContain(secret);
  });

  it("refuses anything else", () => {
    for (const bad of [undefined, 42, "", "short", `${secret}x`, secret.replace(/.$/, "+")]) expect(() => readDeviceSecret(bad)).toThrow(SignInError);
  });
});

describe("Game Center", () => {
  let certificate: Uint8Array<ArrayBuffer>;
  let privateKey: string;

  beforeAll(() => {
    const dir = mkdtempSync(join(tmpdir(), "hexchess-gc-"));
    execFileSync("openssl", ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", join(dir, "key.pem"), "-outform", "DER", "-out", join(dir, "cert.der"), "-days", "30", "-subj", "/CN=Test Game Center"], { stdio: "ignore" });
    certificate = new Uint8Array(readFileSync(join(dir, "cert.der")));
    privateKey = readFileSync(join(dir, "key.pem"), "utf8");
  });

  function proof(overrides: Partial<GameCenterProof> = {}, signedFor: { teamPlayerID?: string } = {}): GameCenterProof {
    const base = { publicKeyURL: "https://static.gc.apple.com/public-key/gc-prod-test.cer", timestamp: Date.now(), teamPlayerID: "T:_hexie", bundleID: config.BUNDLE_ID, displayName: "Hexie", ...overrides };
    const salt = randomBytes(16);
    const timestamp = Buffer.alloc(8);
    timestamp.writeBigUInt64BE(BigInt(base.timestamp));
    const signer = createSign("RSA-SHA256");
    signer.update(Buffer.concat([Buffer.from(signedFor.teamPlayerID ?? base.teamPlayerID), Buffer.from(base.bundleID), timestamp, salt]));
    return { ...base, salt: salt.toString("base64"), signature: signer.sign(privateKey).toString("base64") };
  }

  const serve = async (url: string) => {
    expect(url).toContain("apple.com");
    return new Response(certificate);
  };

  it("takes Apple's signature over the player, the app, the time and the salt", async () => {
    expect((await verifyGameCenter(proof(), config.BUNDLE_ID, Date.now(), serve)).teamPlayerID).toBe("T:_hexie");
  });

  it("refuses a signature made for another player", async () => {
    await expect(verifyGameCenter(proof({}, { teamPlayerID: "T:_someone" }), config.BUNDLE_ID, Date.now(), serve)).rejects.toThrow(SignInError);
  });

  it("refuses a certificate that isn't on an apple.com host", async () => {
    await expect(verifyGameCenter(proof({ publicKeyURL: "https://example.com/apple.com.cer" }), config.BUNDLE_ID, Date.now(), serve)).rejects.toThrow(SignInError);
  });

  it("refuses another app's signature, and a stale one", async () => {
    await expect(verifyGameCenter(proof({ bundleID: "Sawyer.PocketPoker" }), config.BUNDLE_ID, Date.now(), serve)).rejects.toThrow(SignInError);
    await expect(verifyGameCenter(proof({ timestamp: Date.now() - 24 * 60 * 60 * 1000 }), config.BUNDLE_ID, Date.now(), serve)).rejects.toThrow(SignInError);
  });
});

describe("ID tokens", () => {
  interface Signer {
    kid: string;
    key: CryptoKey;
    jwk: JsonWebKey & { kid: string };
  }
  let signers: Signer[];
  let fetched: string[];

  async function signer(kid: string): Promise<Signer> {
    const pair = (await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
    const jwk = (await crypto.subtle.exportKey("jwk", pair.publicKey)) as JsonWebKey;
    return { kid, key: pair.privateKey, jwk: { kty: "RSA", n: jwk.n, e: jwk.e, kid, alg: "RS256", use: "sig" } };
  }

  async function token(claims: Record<string, unknown>, by: Signer = signers[0], header: Record<string, unknown> = {}): Promise<string> {
    const encode = (value: unknown) => base64url(new TextEncoder().encode(JSON.stringify(value)));
    const head = encode({ alg: "RS256", kid: by.kid, typ: "JWT", ...header });
    const body = encode({ iat: seconds - 10, exp: seconds + 3600, ...claims });
    const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", by.key, new TextEncoder().encode(`${head}.${body}`)));
    return `${head}.${body}.${base64url(signature)}`;
  }

  const fetcher = async (url: string) => {
    fetched.push(url);
    expect([appleKeys, googleKeys, firebaseKeys]).toContain(url);
    return Response.json({ keys: signers.map((s) => s.jwk) });
  };

  beforeAll(async () => {
    signers = [await signer("key-1"), await signer("key-2")];
  });

  beforeEach(() => {
    forgetKeySets();
    fetched = [];
  });

  const apple = { iss: "https://appleid.apple.com", aud: config.BUNDLE_ID, sub: "001234.apple" };

  it("Sign in with Apple: the app's bundle, and the nonce the app hashed", async () => {
    const nonce = "raw-nonce";
    const good = await token({ ...apple, nonce: await sha256Hex(nonce) });
    expect((await verifyApple(good, nonce, config, now, fetcher)).sub).toBe("001234.apple");
    await expect(verifyApple(good, "another nonce", config, now, fetcher)).rejects.toThrow("wrong nonce");
    await expect(verifyApple(good, undefined, config, now, fetcher)).rejects.toThrow("missing nonce");
    const otherApp = await token({ ...apple, aud: "Sawyer.PocketPoker", nonce: await sha256Hex(nonce) });
    await expect(verifyApple(otherApp, nonce, config, now, fetcher)).rejects.toThrow("wrong audience");
  });

  it("Google: any of the app's client ids, from either spelling of Google's issuer", async () => {
    for (const [iss, aud] of [
      ["accounts.google.com", "ios-client.apps.googleusercontent.com"],
      ["https://accounts.google.com", "android-client.apps.googleusercontent.com"],
    ]) {
      expect((await verifyGoogle(await token({ iss, aud, sub: "g-1", email: "a@example.com" }), config, now, fetcher)).sub).toBe("g-1");
    }
    await expect(verifyGoogle(await token({ iss: "accounts.google.com", aud: "someone-else", sub: "g-1" }), config, now, fetcher)).rejects.toThrow("wrong audience");
    await expect(verifyGoogle(await token({ iss: "https://appleid.apple.com", aud: "ios-client.apps.googleusercontent.com", sub: "g-1" }), config, now, fetcher)).rejects.toThrow("wrong issuer");
  });

  it("Firebase: 1.x's project, and never a guest's sign-in", async () => {
    const firebase = { iss: "https://securetoken.google.com/hexchess-2ca93", aud: "hexchess-2ca93", sub: "uid-1", auth_time: seconds - 100 };
    expect((await verifyFirebase(await token({ ...firebase, firebase: { sign_in_provider: "apple.com" } }), config, now, fetcher)).sub).toBe("uid-1");
    await expect(verifyFirebase(await token({ ...firebase, firebase: { sign_in_provider: "anonymous" } }), config, now, fetcher)).rejects.toThrow("a guest's sign-in");
    await expect(verifyFirebase(await token({ ...firebase, aud: "another-project", iss: "https://securetoken.google.com/another-project" }), config, now, fetcher)).rejects.toThrow(SignInError);
  });

  it("refuses an expired token, one from the future, a forged one, and one that names nobody", async () => {
    await expect(verifyGoogle(await token({ iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com", sub: "g", exp: seconds - 600 }), config, now, fetcher)).rejects.toThrow("expired");
    await expect(verifyGoogle(await token({ iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com", sub: "g", iat: seconds + 3600 }), config, now, fetcher)).rejects.toThrow("future");
    await expect(verifyGoogle(await token({ iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com" }), config, now, fetcher)).rejects.toThrow("names nobody");
    const good = await token({ iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com", sub: "g" });
    const [head, , signature] = good.split(".");
    const body = base64url(new TextEncoder().encode(JSON.stringify({ iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com", sub: "someone else", exp: seconds + 60 })));
    await expect(verifyGoogle(`${head}.${body}.${signature}`, config, now, fetcher)).rejects.toThrow("signature");
    // Signed by key-2 but claiming key-1.
    const swapped = await token({ iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com", sub: "g" }, signers[1], { kid: "key-1" });
    await expect(verifyGoogle(swapped, config, now, fetcher)).rejects.toThrow("signature");
    await expect(verifyGoogle(await token({ sub: "g" }, signers[0], { alg: "none" }), config, now, fetcher)).rejects.toThrow("algorithm");
    await expect(verifyGoogle("not.a-token", config, now, fetcher)).rejects.toThrow(SignInError);
  });

  it("keeps the keys an hour, and fetches again at once for a key it hasn't seen", async () => {
    const claims = { iss: "accounts.google.com", aud: "ios-client.apps.googleusercontent.com", sub: "g" };
    await verifyGoogle(await token(claims), config, now, fetcher);
    await verifyGoogle(await token(claims), config, now + 1000, fetcher);
    expect(fetched).toEqual([googleKeys]);
    const rotated = await signer("key-3");
    signers.push(rotated);
    await verifyGoogle(await token(claims, rotated), config, now + 2000, fetcher);
    expect(fetched).toEqual([googleKeys, googleKeys]);
    await verifyGoogle(await token(claims), config, now + 61 * 60 * 1000, fetcher);
    expect(fetched.length).toBe(3);
    signers.pop();
  });
});

describe("a proof", () => {
  it("of the device alone is no identity", async () => {
    expect(await checkProof({ kind: "device" }, config, now)).toEqual({ identity: null });
    expect(await checkProof(undefined, config, now)).toEqual({ identity: null });
  });

  it("made up for development works only where DEV_AUTH is on", async () => {
    expect(await checkProof({ kind: "dev", name: "alice" }, { ...config, DEV_AUTH: "true" }, now)).toEqual({ identity: { kind: "dev", subject: "alice" }, alias: "alice" });
    await expect(checkProof({ kind: "dev", name: "alice" }, config, now)).rejects.toThrow("development sign-in is off");
    await expect(checkProof({ kind: "dev", name: "" }, { ...config, DEV_AUTH: "true" }, now)).rejects.toThrow(SignInError);
  });

  it("of an unknown kind, or Play Games with no client set up, proves nothing", async () => {
    await expect(checkProof({ kind: "facebook" }, config, now)).rejects.toThrow("unknown proof");
    await expect(checkProof({ kind: "playgames", serverAuthCode: "x" }, config, now)).rejects.toThrow(SignInError);
  });
});
