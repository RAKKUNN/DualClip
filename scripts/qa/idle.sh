#!/bin/bash
set -euo pipefail
if pgrep -x DualClip >/dev/null; then exit 1; fi
"$1/Contents/MacOS/DualClip" >/dev/null 2>&1 &
pid=$!
trap 'kill -TERM "$pid" || true' EXIT
sleep 4
for i in {0..60}; do
  ps -p "$pid" -o time=,rss=
  if (( i < 60 )); then sleep 10; fi
done
