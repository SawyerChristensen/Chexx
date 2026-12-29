// What the Worker tests see: the Worker's own bindings, and what vitest.config.ts adds for them.

import type { Env as WorkerEnv } from "../../src/env";

interface D1Migration {
  name: string;
  queries: string[];
}

declare global {
  namespace Cloudflare {
    interface Env extends WorkerEnv {
      TEST_MIGRATIONS: D1Migration[];
      /** Stand in for production's database and bucket, which staging reads. */
      TEST_LIVE_DB: D1Database;
      TEST_LIVE_AVATARS: R2Bucket;
      /** The stand-in Game Center certificate, DER in base64, and its private key, PEM. */
      TEST_GC_CERT: string;
      TEST_GC_KEY: string;
      /** The public half of the stand-in service account's key (GOOGLE_SERVICE_KEY), PEM. */
      TEST_GOOGLE_PUBLIC_KEY: string;
      /** `Tests/Support/Fixtures/v1-games.json`: each game's moves and how 1.x said it stood. */
      TEST_V1_GAMES: { hexPgn: number[]; status: string }[];
      /** `Tests/Support/Wire`, by file name: what the app sends and reads (`wire.test.ts`). */
      TEST_WIRE: Record<string, unknown>;
    }
    interface GlobalProps {
      mainModule: typeof import("../../src/index");
      durableNamespaces: "GameObject" | "MatchmakingObject";
    }
  }
}

export {};
