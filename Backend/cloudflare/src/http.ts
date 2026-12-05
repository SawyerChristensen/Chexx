// Small things every route uses: JSON in and out, the address a request came from, rate limits, and
// the app's version (CLOUDFLARE_PLAN.md §4.3).

export function json(value: unknown, status = 200, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(value), { status, headers: { "Content-Type": "application/json", ...headers } });
}

export const notFound = () => json({ error: "notFound" }, 404);
export const signInFirst = () => json({ error: "signIn" }, 401);

export async function readBody(request: Request): Promise<Record<string, unknown> | null> {
  try {
    const value: unknown = await request.json();
    return typeof value === "object" && value !== null && !Array.isArray(value) ? (value as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

/** The address a request came from, as Cloudflare saw it. */
export function address(request: Request): string {
  return request.headers.get("CF-Connecting-IP") ?? "unknown";
}

/** Whether `key` is over `limiter`'s limit. No limiter (the tests), or one that fails, limits nothing. */
export async function limited(limiter: RateLimit | undefined, key: string): Promise<boolean> {
  if (!limiter) return false;
  try {
    return !(await limiter.limit({ key })).success;
  } catch {
    return false;
  }
}

export function slowDown(): Response {
  return json({ error: "slowDown" }, 429, { "Retry-After": "60" });
}

/** The version in `X-HexChess-Client: <platform>/<version> (<build>)`, as numbers; null without one. */
export function clientVersion(request: Request): number[] | null {
  const match = /^[A-Za-z]+\/(\d+(?:\.\d+)*)/.exec(request.headers.get("X-HexChess-Client") ?? "");
  return match ? match[1].split(".").map(Number) : null;
}

/** Whether an app of `version` is older than `minimum`, both as "2.0.1". */
export function isOlder(version: number[], minimum: string): boolean {
  const floor = minimum.split(".").map(Number);
  for (let i = 0; i < Math.max(version.length, floor.length); i++) {
    const a = version[i] ?? 0;
    const b = floor[i] ?? 0;
    if (a !== b) return a < b;
  }
  return false;
}
