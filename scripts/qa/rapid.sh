#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=${1:?signed app}
if pgrep -x DualClip >/dev/null; then exit 1; fi
root=$(mktemp -d /private/tmp/dcqa.XXXXXX)
swiftc global.swift -o "$root/global"
pid=
cleanup() {
  if [[ -n "$pid" ]]; then kill -TERM "$pid" || true; wait "$pid" || true; pid=; fi
  sed "s/dcqa.REPLACE/$(basename "$root")/g" close.applescript | osascript
}
trap cleanup EXIT
for extra in 0 1; do
  "$app/Contents/MacOS/DualClip" -extraSlots "$extra" -KeyboardShortcuts_copyD '"{\"carbonKeyCode\":8,\"carbonModifiers\":2304}"' >/dev/null 2>&1 &
  pid=$!
  sleep 2
  kill -0 "$pid"
  printf DC150-TextEdit > "$root/$extra.txt"
  open -a TextEdit "$root/$extra.txt"
  sleep 1
  echo "Duplicate B/D, extra slots=$extra"
  "$root/global" rapid
  cleanup
done
