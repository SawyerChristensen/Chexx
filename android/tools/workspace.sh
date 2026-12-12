#!/bin/bash
# A private copy of this folder to build in, for work going on beside other work: two builds in
# one folder wait on each other, and one's half-written file stops the other compiling.
#
#   tools/workspace.sh <directory>     make the copy, or bring an existing one up to date
#
# Sources only; the copy builds its own outputs and reads the iOS project's art and strings from
# the real repository. Write in the copy, build in the copy, and copy finished files back by hand.
#
# Run again on a copy that's in use, it only ever adds: files that have landed in the real folder
# since are brought in, and a file is replaced only where the real one is newer than the copy's.
# Nothing in the copy is deleted, so new files written there stay, and a file edited there after
# the real one last changed is kept. (A file edited in the copy and then changed in the real
# folder afterwards IS replaced: save it first if that could have happened.)
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
target="${1:?usage: tools/workspace.sh <directory>}"
mkdir -p "$target"
rsync -a --update --exclude build --exclude .gradle --exclude .kotlin --exclude .idea --exclude gradle.properties "$here/" "$target/"
grep -v '^appleRepo=' "$here/gradle.properties" > "$target/gradle.properties"
echo "appleRepo=$(cd "$here/.." && pwd)" >> "$target/gradle.properties"
echo "$target"
