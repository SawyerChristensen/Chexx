#!/bin/sh
# Fuzzes the rules port against Swift's rules with fresh random games, beyond the committed fixture:
#   npm run fuzz -- 2000 7      (games, seed)
# Builds the `hexchess` tool, has it play the games and list every position's legal moves, and
# checks the TypeScript port lists the same (test/unit/fuzz.test.ts, reading FUZZ_FILE).
set -eu
cd "$(dirname "$0")/.."
root=$(cd ../.. && pwd)
games=${1:-1000}
seed=${2:-$(date +%s)}
(cd "$root" && swift build -c release --product hexchess)
mkdir -p .wrangler
"$root/.build/release/hexchess" legal --games "$games" --seed "$seed" > .wrangler/fuzz.jsonl
echo "fuzzing $games games, seed $seed"
FUZZ_FILE=.wrangler/fuzz.jsonl npx vitest run --project unit test/unit/fuzz.test.ts
