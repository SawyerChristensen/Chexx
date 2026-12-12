#!/bin/bash
# Compiles the app (and runs :core's tests with --test), printing only what went wrong.
#   tools/check.sh [--test]
cd "$(dirname "$0")/.." && source tools/env.sh
tasks=":core:compileKotlin :core:compileTestKotlin :app:compileDebugKotlin"
[ "${1:-}" = "--test" ] && tasks=":core:test :app:compileDebugKotlin"
./gradlew --console=plain -q $tasks 2>&1 | grep -E '^e: |^w: .*(deprecat|unused)?$|FAILED|BUILD|Test.*>|AssertionError|expected:' | grep -v '^w: ' | head -${LINES_SHOWN:-60}
status=${PIPESTATUS[0]}
[ "$status" = "0" ] && echo "OK"
exit "$status"
