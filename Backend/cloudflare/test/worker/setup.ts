// Each test starts from an empty local D1 with the migrations applied, an empty bucket, and no game.

import { applyD1Migrations, reset } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { beforeEach } from "vitest";

beforeEach(async () => {
  await reset();
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  await applyD1Migrations(env.TEST_LIVE_DB, env.TEST_MIGRATIONS);
});
