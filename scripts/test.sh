#!/usr/bin/env bash
# Runs the Hex Chess test suites.
#
# Exists because the obvious xcodebuild invocation lies. A `-destination` whose
# name/OS pair doesn't exist (e.g. "iPhone 17 Pro,OS=latest" when that model only
# has older runtimes installed) makes xcodebuild print the device list and exit 0
# -- a broken command that looks like a passing run. So this resolves a concrete
# simulator UDID up front and fails if it can't, and it checks for the
# "** TEST SUCCEEDED **" line rather than trusting the exit status.
#
# Examples:
#   ./test.sh                                  # unit tests
#   ./test.sh --ui                             # UI tests
#   ./test.sh --kit                            # rules, formats, CPU and board; no simulator
#   ./test.sh --all                            # everything
#   ./test.sh --device "iPhone Air"            # pick the simulator model
#   ./test.sh -only-testing:HexChessTests/DrawRuleTests
#
# Any unrecognized argument is forwarded to xcodebuild, so -only-testing and
# friends work as usual.
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT="HexChess.xcodeproj"
SCHEME="HexChess"
UI_SCHEME="HexChessUITests"
DEVICE="iPhone 17"
RUN_UNIT=1
RUN_UI=0
RUN_KIT=0
PASSTHROUGH=()

while [ $# -gt 0 ]; do
    case "$1" in
        --ui)     RUN_UNIT=0; RUN_UI=1; shift ;;
        --kit)    RUN_UNIT=0; RUN_KIT=1; shift ;;
        --all)    RUN_UNIT=1; RUN_UI=1; RUN_KIT=1; shift ;;
        --device) DEVICE="$2"; shift 2 ;;
        -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)        PASSTHROUGH+=("$1"); shift ;;
    esac
done

# The package at the top of the repository: rules, formats, CPU and the shared SwiftUI.
# Built for release because the deepest move count takes half a minute otherwise.
# A source file over 400 lines is two subjects in one file.
run_kit() {
    echo "── HexChessKit ──────────────────────────────────────────"
    local long
    long="$(find HexChessKit -name '*.swift' -exec wc -l {} + | awk '$2 != "total" && $1 > 400')"
    if [ -n "$long" ]; then
        echo "Over 400 lines:" >&2
        echo "$long" >&2
        return 1
    fi
    local log=/tmp/hexchess-kit.log status=0
    swift test -c release >"$log" 2>&1 || status=$?
    grep -E "error:.* |recorded an issue|Test run with" "$log" || true
    # Each test target reports its own total, so one passing says nothing about the others.
    [ "$status" = 0 ] && grep -q "Test run with [1-9]" "$log" && ! grep -q "Test run with .* failed" "$log"
}

if [ "$RUN_KIT" = 1 ]; then
    run_kit || { echo "HexChessKit failed." >&2; exit 1; }
    [ "$RUN_UNIT$RUN_UI" = 00 ] && exit 0
fi

# Newest available runtime for the requested model. `simctl list --json` is the
# only source that reports availability, model and runtime together.
UDID="$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
want = sys.argv[1]
data = json.load(sys.stdin)

def version(runtime_id):
    nums = re.findall(r"\d+", runtime_id.rsplit(".", 1)[-1])
    return tuple(int(n) for n in nums) or (0,)

best = None
for runtime, devices in data["devices"].items():
    if "iOS" not in runtime:
        continue
    for device in devices:
        if device.get("name") != want or not device.get("isAvailable", False):
            continue
        key = version(runtime)
        if best is None or key > best[0]:
            best = (key, device["udid"])

print(best[1] if best else "")
' "$DEVICE")"

if [ -z "$UDID" ]; then
    echo "error: no available simulator named \"$DEVICE\"." >&2
    echo "Available iPhone/iPad simulators:" >&2
    xcrun simctl list devices available | grep -E "iPhone|iPad" >&2
    exit 1
fi
echo "Simulator: $DEVICE ($UDID)"

# Silent before anything plays: a simulator sounds through the Mac's speakers, and the game's sounds
# (`.ambient`) follow the ring switch. The switch is forgotten at shutdown, so set it every run.
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl spawn "$UDID" notifyutil -s com.apple.springboard.ringerstate 0 || true
xcrun simctl spawn "$UDID" notifyutil -p com.apple.springboard.ringerstate || true

RESULTS="${TMPDIR:-/tmp}/hexchess-tests-$$"
mkdir -p "$RESULTS"
trap 'rm -rf "$RESULTS"' EXIT

run_suite() {
    local scheme="$1"; shift
    local bundle="$RESULTS/$scheme.xcresult"
    local log="$RESULTS/$scheme.log"

    echo "── $scheme ──────────────────────────────────────────"
    set +e
    # HexChessCore builds with the package's own VariantCatalog plugin, which a Mac that has not
    # trusted it would otherwise stop at.
    xcodebuild test \
        -project "$PROJECT" \
        -scheme "$scheme" \
        -destination "id=$UDID" \
        -resultBundlePath "$bundle" \
        -skipPackagePluginValidation \
        "$@" > "$log" 2>&1
    set -e

    if grep -q "\*\* TEST SUCCEEDED \*\*" "$log"; then
        grep -E "^Test Suite '.*' (passed|failed)" "$log" | sed 's/^/  /' || true
        grep -E "Executed [0-9]+ test" "$log" | tail -1 | sed 's/^ */  /'
        return 0
    fi

    echo "FAILED. Relevant output:" >&2
    grep -E "error:|\*\* TEST FAILED \*\*|failed \(|Unable to find a device" "$log" \
        | sort -u | head -40 >&2
    echo "  full log: $log" >&2
    # Keep the log around for inspection when something failed.
    trap - EXIT
    return 1
}

STATUS=0
[ "$RUN_UNIT" = 1 ] && { run_suite "$SCHEME" "${PASSTHROUGH[@]+"${PASSTHROUGH[@]}"}" || STATUS=1; }
[ "$RUN_UI" = 1 ] && { run_suite "$UI_SCHEME" "${PASSTHROUGH[@]+"${PASSTHROUGH[@]}"}" || STATUS=1; }

[ "$STATUS" = 0 ] && echo "All requested suites passed."
exit "$STATUS"
