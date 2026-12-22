#!/bin/bash
# Dedicated macOS desktop only. Do not use the keyboard or clipboard during the run.
set -euo pipefail
cd "$(dirname "$0")"
app=${1:?absolute path to signed DualClip.app}
if pgrep -x DualClip >/dev/null; then echo "Quit DualClip first"; exit 1; fi
root=$(mktemp -d /private/tmp/dcqa.XXXXXX)
echo "$root"
swiftc global.swift -o "$root/global"
pid=
cleanup() {
  if [[ -n "$pid" ]]; then kill -TERM "$pid" || true; wait "$pid" || true; pid=; fi
  sed "s/dcqa.REPLACE/$(basename "$root")/g" close.applescript | osascript
}
trap cleanup EXIT
start() {
  "$app/Contents/MacOS/DualClip" "$@" >"$root/app.log" 2>&1 &
  pid=$!
  sleep 2
  kill -0 "$pid"
}
start
if [[ ${2:-} != matrix ]]; then
printf 'DC150abc%.0s' {1..128} >"$root/Bench.txt"
open -a TextEdit "$root/Bench.txt"
sleep 1
"$root/global" bench
if [[ ${2:-} == bench ]]; then exit; fi
fi
for pair in BC DE; do
  if [[ $pair == DE ]]; then
    cleanup
    start -extraSlots 2 -KeyboardShortcuts_copyB NO -KeyboardShortcuts_pasteB NO \
      -KeyboardShortcuts_copyC NO -KeyboardShortcuts_pasteC NO \
      -KeyboardShortcuts_copyD '"{\"carbonKeyCode\":8,\"carbonModifiers\":2304}"' \
      -KeyboardShortcuts_pasteD '"{\"carbonKeyCode\":9,\"carbonModifiers\":2304}"' \
      -KeyboardShortcuts_copyE '"{\"carbonKeyCode\":8,\"carbonModifiers\":4352}"' \
      -KeyboardShortcuts_pasteE '"{\"carbonKeyCode\":9,\"carbonModifiers\":4352}"'
  fi
  echo "$pair"
  printf DC150-TextEdit >"$root/$pair.txt"
  open -a TextEdit "$root/$pair.txt"
  sleep 1
  "$root/global" text
  printf '<!doctype html><title>DC150-QA</title><textarea autofocus>DC150-Safari</textarea>' >"$root/$pair.html"
  open -a Safari "$root/$pair.html"
  sleep 2
  "$root/global" web
  printf '//DC150-Xcode' >"$root/$pair.swift"
  open -a Xcode "$root/$pair.swift"
  sleep 3
  "$root/global" code
  if [[ $pair == BC ]]; then
    mkdir "$root/Source"
    printf alpha >"$root/Source/Alpha.txt"
    printf beta >"$root/Source/Beta.txt"
    for i in {1..10}; do
      mkdir "$root/Target"
      "$root/global" finder "$root"
      for f in Alpha Beta; do cmp "$root/Source/$f.txt" "$root/Target/$f.txt"; done
      mv "$root/Target" "$root/Target$i"
      echo "Finder $i OK"
    done
  fi
done
