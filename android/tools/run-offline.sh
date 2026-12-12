#!/bin/bash
# run-offline.sh [-s <serial>] [more `am start` arguments…]
#
# Starts the debug app on an emulator OFFLINE (`--ez uiTesting true`: in-memory server, no Play
# Games, no push), and proves it before handing back. Use this, never a bare `am start`.
#
# Why (11 December 2026): after `adb install -r` of an app that is on screen, Android starts its
# window again by itself, with no arguments, a moment before `am start` delivers `uiTesting`. That
# run was on staging, a real server, and nothing said so until real players showed on the
# leaderboard. Three guards, any one of which would have stopped it:
#   1. The emulator is put in airplane mode: nothing leaves it. A server on this Mac is still
#      reached, through `adb reverse tcp:<port> tcp:<port>` and `--es serverURL http://127.0.0.1:<port>/v1`.
#   2. The app is sent home and stopped before it is started, so Android has no window to restart.
#   3. The app logs which server it chose (`HexChess: launch: …`); anything but "offline" and the
#      app is stopped at once and this fails.
#
#   tools/run-offline.sh --ez uiTestingSeedLeaderboard true --ez uiTestingOnlineOpponent true
#   tools/run-offline.sh --es serverURL http://127.0.0.1:8787/v1 --es devPlayer alice
set -uo pipefail
source "$(dirname "$0")/env.sh"

serial=""
if [ "${1:-}" = "-s" ]; then serial="$2"; shift 2; fi
adb_() { if [ -n "$serial" ]; then adb -s "$serial" "$@"; else adb "$@"; fi; }
package=com.owlorchard.hexchess

adb_ shell cmd connectivity airplane-mode enable >/dev/null 2>&1
if [ "$(adb_ shell settings get global airplane_mode_on | tr -d '\r')" != "1" ]; then
  echo "run-offline: airplane mode did not turn on; not starting the app" >&2
  exit 1
fi

adb_ shell input keyevent KEYCODE_HOME
sleep 1
adb_ shell am force-stop "$package"
sleep 1
adb_ logcat -c >/dev/null 2>&1
adb_ shell am start -n "$package/.MainActivity" --ez uiTesting true "$@" >/dev/null

line=""
for _ in $(seq 1 40); do
  line="$(adb_ logcat -d -s HexChess:I 2>/dev/null | grep 'launch: ' | grep -v 'starting over' | tail -1)"
  [ -n "$line" ] && break
  sleep 0.5
done
case "$line" in
  *"launch: offline"*) echo "run-offline: ${line##*launch: }" ;;
  *)
    adb_ shell am force-stop "$package"
    echo "run-offline: NOT offline (${line:-the app logged no launch line}); the app was stopped" >&2
    exit 1 ;;
esac
