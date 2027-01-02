#!/bin/bash
# bash tools/docked.sh bash tools/mixed/mixed.sh <worktree of the newer version> <worktree of the older one> [seconds] [first seed]
# An update over the older version, and both versions side by side on one iCloud: nothing may get lost. Two minutes to build, then as
# many seconds of storms as told. Right is "0 things wrong". AGAIN=1 runs it again without building, ONLY=1 only the storms.
B=$(cd "$(dirname "$0")/../.." && pwd); export W=${W:-/tmp/mixed}
mkdir -p "$W"; [ -n "$AGAIN" ] || { bash "$B/tools/mixed/build.sh" new "$1" && bash "$B/tools/mixed/build.sh" old "$2"; } || exit 1
exec python3 "$B/tools/mixed/mixed.py" "${3:-60}" "${4:-1}"
