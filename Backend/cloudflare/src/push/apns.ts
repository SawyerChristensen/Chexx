// Notifications to the app through the Apple Push Notification service, copied from Pocket Poker's
// Worker (`server/src/push/apns.ts`). Token-based: each request carries a JWT signed with the team's
// APNs key (a .p8 file from the developer account's Keys page), ES256, made once and used for 50
// minutes — Apple asks for one no more often than every 20 and refuses one older than 60.
//
// The key is a secret (`wrangler secret put APNS_KEY`, the .p8 file's text); its ID is a var. Without
// them nothing is sent: what would have been is kept for `GET /v1/dev/pushes` (push/push.ts).

export interface ApnsConfig {
  /** The .p8 file's text: "-----BEGIN PRIVATE KEY-----" … */
  key: string;
  keyId: string;
  teamId: string;
  /** The app's bundle ID. */
  topic: string;
}

/** Where a notification goes: a device's token, and whether it's a development build's (Xcode), which
 *  only the sandbox knows. */
export interface PushDevice {
  token: string;
  sandbox: boolean;
}

export interface PushMessage {
  /** A notification (the default), or a new state for a Live Activity (push/live.ts), which APNs
   *  takes on the app's topic with `.push-type.liveactivity` after it. */
  type?: "alert" | "liveactivity";
  /** The JSON body: `aps` and anything of the app's own beside it. */
  payload: Record<string, unknown>;
  /** A notification with the same ID replaces the one on the device. */
  collapseId?: string;
  /** How long APNs keeps trying a device that's off, in seconds. */
  lasts: number;
  /** 10: at once. 5: when it suits the device's battery. */
  priority: 5 | 10;
}

/** "gone": the token's no good any more — the app was deleted, or it's another app's — so stop
 *  sending to it. */
export type PushResult = "sent" | "gone" | "failed";

/** The config, if the Worker has a key. */
export function apnsConfig(env: { APNS_KEY?: string; APNS_KEY_ID?: string; TEAM_ID: string; BUNDLE_ID: string }): ApnsConfig | null {
  if (!env.APNS_KEY || !env.APNS_KEY_ID) return null;
  return { key: env.APNS_KEY, keyId: env.APNS_KEY_ID, teamId: env.TEAM_ID, topic: env.BUNDLE_ID };
}

/** A device token as the app sends it: hex, 32 bytes today, longer allowed. */
export function isDeviceToken(value: unknown): value is string {
  return typeof value === "string" && /^[0-9a-f]{64,200}$/.test(value);
}

/** How long a signed token is used. */
const tokenLife = 50 * 60_000;

/** The isolate's signed token, by key. */
let signed: { keyId: string; at: number; jwt: string } | null = null;

export async function sendPush(config: ApnsConfig, device: PushDevice, message: PushMessage, now = Date.now(), fetcher: typeof fetch = fetch): Promise<PushResult> {
  const host = device.sandbox ? "api.sandbox.push.apple.com" : "api.push.apple.com";
  const send = async (jwt: string) =>
    fetcher(`https://${host}/3/device/${device.token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${jwt}`,
        "apns-topic": message.type === "liveactivity" ? `${config.topic}.push-type.liveactivity` : config.topic,
        "apns-push-type": message.type ?? "alert",
        "apns-priority": String(message.priority),
        "apns-expiration": String(Math.floor(now / 1000) + message.lasts),
        ...(message.collapseId ? { "apns-collapse-id": message.collapseId.slice(0, 64) } : {}),
      },
      body: JSON.stringify(message.payload),
    });
  try {
    let response = await send(await providerToken(config, now));
    if (response.status === 403 && (await reason(response)) === "ExpiredProviderToken") {
      signed = null;
      response = await send(await providerToken(config, now));
    }
    if (response.ok) return "sent";
    const why = await reason(response);
    if (response.status === 410 || why === "BadDeviceToken" || why === "DeviceTokenNotForTopic" || why === "Unregistered") return "gone";
    console.warn(`APNs refused a notification: ${response.status} ${why}`);
    return "failed";
  } catch (e) {
    console.warn(`APNs couldn't be reached: ${e}`);
    return "failed";
  }
}

async function reason(response: Response): Promise<string> {
  try {
    const body = (await response.clone().json()) as { reason?: unknown };
    return typeof body.reason === "string" ? body.reason : "";
  } catch {
    return "";
  }
}

/** The JWT every request is signed with: `{alg: ES256, kid}.{iss: team, iat}`, signed with the key. */
export async function providerToken(config: ApnsConfig, now = Date.now()): Promise<string> {
  if (signed && signed.keyId === config.keyId && now - signed.at < tokenLife) return signed.jwt;
  const header = encode({ alg: "ES256", kid: config.keyId });
  const claims = encode({ iss: config.teamId, iat: Math.floor(now / 1000) });
  const key = await crypto.subtle.importKey("pkcs8", pkcs8(config.key), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  // WebCrypto signs as r‖s, 64 bytes: what JWS's ES256 wants, no DER to undo.
  const signature = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${header}.${claims}`)));
  const jwt = `${header}.${claims}.${base64url(signature)}`;
  signed = { keyId: config.keyId, at: now, jwt };
  return jwt;
}

/** The .p8 file's key, PEM armour and line breaks taken off. A secret pasted with literal "\n"s works too. */
function pkcs8(pem: string): ArrayBuffer {
  const body = pem.replace(/\\n/g, "\n").replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

function encode(value: unknown): string {
  return base64url(new TextEncoder().encode(JSON.stringify(value)));
}

function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
