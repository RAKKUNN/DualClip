#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=${1:?absolute path to signed app}
if pgrep -x DualClip >/dev/null; then exit 1; fi
root=$(mktemp -d /private/tmp/dcqa.XXXXXX)
swiftc menu.swift -o "$root/menu"
"$app/Contents/MacOS/DualClip" -hasCompletedOnboarding YES >"$root/app.log" 2>&1 &
pid=$!
trap 'kill -TERM "$pid" || true' EXIT
sleep 2
"$root/menu" "$pid"
