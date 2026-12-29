import type { GameObject } from "./durable/game-object";
import type { MatchmakingObject } from "./durable/matchmaking-object";

export interface Env {
  DB: D1Database;
  AVATARS: R2Bucket;
  /** Staging alone: production's database and photos, for its leaderboard to be the live one (plan
   *  §9.2). Only `accounts/routes.ts` names them, and it only reads: nothing here may write to them. */
  LIVE_DB?: D1Database;
  LIVE_AVATARS?: R2Bucket;
  GAME: DurableObjectNamespace<GameObject>;
  QUEUE: DurableObjectNamespace<MatchmakingObject>;
  /** Signs session tokens. A secret: `wrangler secret put SESSION_SECRET`, or `.dev.vars` locally. */
  SESSION_SECRET: string;
  /** The app Game Center and Sign in with Apple sign in for, and the APNs topic. */
  BUNDLE_ID: string;
  TEAM_ID: string;
  /** Comma-separated OAuth client ids a Google ID token may be for: the iOS app's (`GIDClientID`),
   *  and Android's when it comes. */
  GOOGLE_CLIENT_IDS: string;
  /** The 1.x Firebase project, whose sign-ins the claim on first launch checks. */
  FIREBASE_PROJECT: string;
  /** The Google Cloud service account's JSON key (CLOUDFLARE_PLAN.md §9.4), a secret: the claim and
   *  the nightly sync read 1.x's Firestore with it. Without it neither reads anything. */
  GOOGLE_SERVICE_KEY?: string;
  /** "true" while the nightly sync brings 1.x players who haven't updated up to date (§6.3), from the
   *  launch-day import until D6 ends. Staging, which imports nobody, never sets it. */
  LEGACY_SYNC?: string;
  /** The oldest app version served, as "2.0"; older ones are told to update (HTTP 426). */
  MINIMUM_CLIENT: string;
  /** Shown by `GET /v1/status` when set. */
  STATUS_MESSAGE?: string;
  /** "true" for the first weeks (CLOUDFLARE_PLAN.md §5): the server checks every move and records
   *  each disagreement, but plays the move anyway, and leaves such a game unrated. */
  SHADOW_MODE?: string;
  /** The APNs key's ID; the key itself is the secret APNS_KEY. Without both nothing is sent, and the
   *  pushes are kept for `GET /v1/dev/pushes` instead. */
  APNS_KEY_ID?: string;
  APNS_KEY?: string;
  /** Play Games' OAuth client for the game server (Android, later). */
  PLAY_GAMES_CLIENT_ID?: string;
  PLAY_GAMES_CLIENT_SECRET?: string;
  /** "true" only in `.dev.vars`: lets anyone sign in as anyone (`{kind: "dev", name}`), and opens
   *  `/v1/dev/…`. A test checks wrangler.toml never sets it. */
  DEV_AUTH?: string;
  /** Rate limits (wrangler.toml `ratelimits`). Absent in the tests, where nothing is limited. */
  LIMIT_SIGN_IN?: RateLimit;
  LIMIT_OPEN?: RateLimit;
  LIMIT_PLAYER?: RateLimit;
  LIMIT_GAMES?: RateLimit;
}
