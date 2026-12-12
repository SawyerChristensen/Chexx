#!/bin/bash
# Renders a Compose @Preview to a PNG with no phone or emulator, to look at.
#   tools/preview.sh <FileKt.PreviewFunction> <out.png> [max-pixels]
# The preview is looked for in package com.owlorchard.hexchess. `max-pixels` shrinks the PNG's longer side.
set -euo pipefail
cd "$(dirname "$0")/.." && source tools/env.sh
name="${1:?usage: tools/preview.sh <FileKt.Preview> <out.png> [max-pixels]}"
out="${2:?}"
dir="$(mktemp -d)"
android --no-metrics preview render --fqn="com.owlorchard.hexchess.$name" -o "$dir" "?:app" 2>&1 | grep -E 'error|e: |FAILED|Exception' | head -30 || true
png="$(find "$dir" -name '*.png' | head -1)"
[ -n "$png" ] || { echo "no picture rendered for $name"; exit 1; }
mkdir -p "$(dirname "$out")" && cp "$png" "$out"
[ -n "${3:-}" ] && sips -Z "$3" "$out" >/dev/null 2>&1
rm -rf "$dir"
echo "$out"
