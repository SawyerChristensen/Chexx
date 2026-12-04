// Two kinds of test (docs/CLOUDFLARE_PLAN.md §9.1):
// - `unit`, in Node: the rules port, Elo, every proof check, the referee. Pure logic, clock passed in.
// - `worker`, in the Workers runtime through @cloudflare/vitest-plugin: the Worker itself, with real
//   Durable Objects, a local D1 with the migrations applied, and R2. Nothing leaves the Mac: every
//   outside address (Apple's and Google's keys) is answered by the test.

import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync } from "node:fs";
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
            const v1Games = JSON.parse(readFileSync(new URL("../../Tests/Support/Fixtures/v1-games.json", import.meta.url), "utf8")) as { hexPgn: number[]; status: string }[];
            return {
              wrangler: { configPath: "./wrangler.toml" },
              miniflare: {
                bindings: {
                  SESSION_SECRET: "test-session-secret",
                  DEV_AUTH: "true",
                  TEST_MIGRATIONS: await readD1Migrations("./migrations"),
                  TEST_GC_CERT: gc.cert,
                  TEST_GC_KEY: gc.key,
                  TEST_V1_GAMES: v1Games.map((game) => ({ hexPgn: game.hexPgn, status: game.status })),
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
