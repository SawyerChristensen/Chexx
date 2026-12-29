// Two kinds of test (docs/CLOUDFLARE_PLAN.md §9.1):
// - `unit`, in Node: the rules port, Elo, every proof check, the referee. Pure logic, clock passed in.
// - `worker`, in the Workers runtime through @cloudflare/vitest-plugin: the Worker itself, with real
//   Durable Objects, a local D1 with the migrations applied, and R2. Nothing leaves the Mac: every
//   outside address (Apple's and Google's keys, and Google's token, Firestore and Identity Toolkit
//   for the 1.x claim and sync) is answered by the test.

import { execFileSync } from "node:child_process";
import { generateKeyPairSync } from "node:crypto";
import { mkdtempSync, readdirSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

/** A certificate and key made here, standing in for Apple's Game Center certificate. */
function gameCenterCertificate(): { cert: string; key: string } {
  const dir = mkdtempSync(join(tmpdir(), "hexchess-gc-"));
  const keyPath = join(dir, "key.pem");
  const certPath = join(dir, "cert.der");
  execFileSync("openssl", ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", keyPath, "-outform", "DER", "-out", certPath, "-days", "30", "-subj", "/CN=Test Game Center"], { stdio: "ignore" });
  return { cert: readFileSync(certPath).toString("base64"), key: readFileSync(keyPath, "utf8") };
}

/** A service account's key made here, standing in for the one Sawyer makes in Google Cloud (plan
 *  §9.4), and its public half, with which test/fake-google.ts checks what the Worker signs. */
function googleServiceKey(): { json: string; publicKey: string } {
  const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048, publicKeyEncoding: { type: "spki", format: "pem" }, privateKeyEncoding: { type: "pkcs8", format: "pem" } });
  const json = JSON.stringify({
    type: "service_account",
    project_id: "hexchess-2ca93",
    private_key_id: "test-key-id",
    private_key: privateKey,
    client_email: "hexchess-worker@hexchess-2ca93.iam.gserviceaccount.com",
    token_uri: "https://oauth2.googleapis.com/token",
  });
  return { json, publicKey };
}

/** `Tests/Support/Wire`: an example of each request and answer, which the app's tests read too. By
 *  file name, without `.json`. */
function wireExamples(): Record<string, unknown> {
  const folder = new URL("../../Tests/Support/Wire/", import.meta.url);
  const names = readdirSync(folder).filter((name) => name.endsWith(".json"));
  return Object.fromEntries(names.map((name) => [name.slice(0, -5), JSON.parse(readFileSync(new URL(name, folder), "utf8"))]));
}

export default defineConfig({
  test: {
    projects: [
      {
        test: {
          name: "unit",
          include: ["test/unit/**/*.test.ts"],
          environment: "node",
        },
      },
      {
        plugins: [
          cloudflareTest(async () => {
            const gc = gameCenterCertificate();
            const google = googleServiceKey();
            const v1Games = JSON.parse(readFileSync(new URL("../../Tests/Support/Fixtures/v1-games.json", import.meta.url), "utf8")) as { hexPgn: number[]; status: string }[];
            return {
              wrangler: { configPath: "./wrangler.toml" },
              miniflare: {
                // Stand in for production's, which staging's leaderboard reads (LIVE_DB, LIVE_AVATARS).
                d1Databases: { TEST_LIVE_DB: "test-live-db" },
                r2Buckets: { TEST_LIVE_AVATARS: "test-live-avatars" },
                bindings: {
                  SESSION_SECRET: "test-session-secret",
                  DEV_AUTH: "true",
                  TEST_MIGRATIONS: await readD1Migrations("./migrations"),
                  TEST_GC_CERT: gc.cert,
                  TEST_GC_KEY: gc.key,
                  GOOGLE_SERVICE_KEY: google.json,
                  TEST_GOOGLE_PUBLIC_KEY: google.publicKey,
                  TEST_V1_GAMES: v1Games.map((game) => ({ hexPgn: game.hexPgn, status: game.status })),
                  TEST_WIRE: wireExamples(),
                },
              },
            };
          }),
        ],
        test: {
          name: "worker",
          include: ["test/worker/**/*.test.ts"],
          setupFiles: ["test/worker/setup.ts"],
          testTimeout: 30_000,
        },
      },
    ],
  },
});
