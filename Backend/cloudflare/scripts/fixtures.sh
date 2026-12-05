#!/bin/sh
# Writes the fixtures the server is checked against, from the Swift that ships:
#   test/fixtures/glinski-legal.jsonl  random games with every position's legal moves, from
#                                      `hexchess legal` (HexChessKit/CommandLine/Legal.swift)
#   test/fixtures/elo-random.json      10,000 rating changes from HexChess/Features/Online/Elo.swift
# Run again after a change to the rules or the ratings, and commit what changed.
set -eu
cd "$(dirname "$0")/.."
root=$(cd ../.. && pwd)
(cd "$root" && swift build -c release --product hexchess)
"$root/.build/release/hexchess" legal --games 200 --plies 300 --seed 1 > test/fixtures/glinski-legal.jsonl
mkdir -p .wrangler
swiftc -O "$root/HexChess/Features/Online/Elo.swift" scripts/elo-cases/main.swift -o .wrangler/elo-cases
.wrangler/elo-cases > test/fixtures/elo-random.json
wc -l test/fixtures/glinski-legal.jsonl test/fixtures/elo-random.json
