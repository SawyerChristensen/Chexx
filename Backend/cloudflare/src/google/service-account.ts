// Google's OAuth for a service account (CLOUDFLARE_PLAN.md §9.4, *Google Cloud*): a JWT signed with
// the account's own key (RS256, WebCrypto) is traded at Google's token endpoint for an access token
// that lasts an hour. The Worker uses it to read Firestore for the claim and the nightly sync (§6.2,
// §6.3); the export script uses it in Node to read the sign-ins too. Both runtimes have WebCrypto and
// `fetch`, so this file imports nothing from either.

import { base64url } from "../auth/session";

/** A fetch that tests can stand in for. */
export type GoogleFetch = (url: string, init?: RequestInit) => Promise<Response>;

/** The fields of the JSON key Google Cloud's console downloads that this needs. */
export interface ServiceKey {
  client_email: string;
  private_key: string;
  private_key_id?: string;
  token_uri?: string;
  project_id?: string;
}

/** Reads every Google API the claim, the sync and the export use. What the account may actually do
 *  is set by its roles: Cloud Datastore Viewer and Firebase Authentication Viewer, both read-only. */
export const cloudPlatform = "https://www.googleapis.com/auth/cloud-platform";
export const tokenEndpoint = "https://oauth2.googleapis.com/token";

/** Something went wrong talking to Google: no key, a refused token, a failed request. The claim
 *  answers "later" and the sync stops for the night; neither is the player's fault. */
export class GoogleUnavailable extends Error {}

/** The key from its JSON, as `GOOGLE_SERVICE_KEY` holds it. */
export function readServiceKey(json: string | undefined): ServiceKey {
  if (!json) throw new GoogleUnavailable("GOOGLE_SERVICE_KEY isn't set");
  let key: Partial<ServiceKey>;
  try {
    key = JSON.parse(json) as Partial<ServiceKey>;
  } catch {
    throw new GoogleUnavailable("GOOGLE_SERVICE_KEY isn't JSON");
  }
  if (typeof key.client_email !== "string" || typeof key.private_key !== "string" || !key.private_key.includes("PRIVATE KEY")) {
    throw new GoogleUnavailable("GOOGLE_SERVICE_KEY isn't a service account's key");
  }
  return key as ServiceKey;
}

/** Access tokens, kept per account and scope until five minutes before they run out: an isolate
 *  mints one an hour, not one a request. */
const tokens = new Map<string, { token: string; expires: number }>();
const signingKeys = new Map<string, Promise<CryptoKey>>();

/** Forgets every token and key: for tests that use keys of their own. */
export function forgetGoogleTokens(): void {
  tokens.clear();
  signingKeys.clear();
}

export class GoogleAuth {
  constructor(
    readonly key: ServiceKey,
    readonly scope: string = cloudPlatform,
    readonly fetcher: GoogleFetch = (url, init) => fetch(url, init),
    readonly clock: () => number = () => Date.now(),
  ) {}

  /** An access token for `Authorization: Bearer …`. */
  async token(): Promise<string> {
    const cacheKey = `${this.key.client_email} ${this.key.private_key_id ?? ""} ${this.scope}`;
    const now = this.clock();
    const kept = tokens.get(cacheKey);
    if (kept && kept.expires - 5 * 60 * 1000 > now) return kept.token;

    const audience = this.key.token_uri ?? tokenEndpoint;
    const seconds = Math.floor(now / 1000);
    const assertion = await this.sign({ iss: this.key.client_email, scope: this.scope, aud: audience, iat: seconds, exp: seconds + 3600 });
    const response = await this.fetcher(audience, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }).toString(),
    });
    if (!response.ok) throw new GoogleUnavailable(`Google refused the service account (${response.status}): ${(await response.text()).slice(0, 200)}`);
    const body = (await response.json()) as { access_token?: unknown; expires_in?: unknown };
    if (typeof body.access_token !== "string") throw new GoogleUnavailable("Google's token answer had no token");
    const life = typeof body.expires_in === "number" ? body.expires_in : 3600;
    tokens.set(cacheKey, { token: body.access_token, expires: now + life * 1000 });
    return body.access_token;
  }

  /** A GET or POST to a Google API with the token. A 404 is the caller's to read; any other failure
   *  throws `GoogleUnavailable`. */
  async request(url: string, init: { method?: string; body?: unknown } = {}): Promise<Response> {
    const token = await this.token();
    let response: Response;
    try {
      response = await this.fetcher(url, {
        method: init.method ?? "GET",
        headers: { Authorization: `Bearer ${token}`, ...(init.body === undefined ? {} : { "Content-Type": "application/json" }) },
        body: init.body === undefined ? undefined : JSON.stringify(init.body),
      });
    } catch (e) {
      throw new GoogleUnavailable(`couldn't reach Google: ${e}`);
    }
    if (!response.ok && response.status !== 404) {
      throw new GoogleUnavailable(`${new URL(url).host} answered ${response.status}: ${(await response.text()).slice(0, 300)}`);
    }
    return response;
  }

  private async sign(claims: Record<string, unknown>): Promise<string> {
    const encode = (value: unknown) => base64url(new TextEncoder().encode(JSON.stringify(value)));
    const head = encode({ alg: "RS256", typ: "JWT", ...(this.key.private_key_id ? { kid: this.key.private_key_id } : {}) });
    const body = encode(claims);
    const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await this.signingKey(), new TextEncoder().encode(`${head}.${body}`));
    return `${head}.${body}.${base64url(new Uint8Array(signature))}`;
  }

  private signingKey(): Promise<CryptoKey> {
    const pem = this.key.private_key;
    let key = signingKeys.get(pem);
    if (!key) {
      const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));
      key = crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
      // A key that won't import is forgotten, so a corrected secret is tried afresh.
      key.catch(() => signingKeys.delete(pem));
      signingKeys.set(pem, key);
    }
    return key.catch((e) => {
      throw new GoogleUnavailable(`the service account's private key won't import: ${e}`);
    });
  }
}
