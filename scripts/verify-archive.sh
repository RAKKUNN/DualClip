#!/bin/bash
set -euo pipefail
zip=${1:?path to archive}
version=${2:?version}
digest=${3:?expected sha256}
[[ $digest =~ ^[0-9a-f]{64}$ ]]
test "$(shasum -a 256 "$zip" | awk '{print $1}')" = "$digest"
unzip -tq "$zip"
dest=$(mktemp -d)
trap 'rm -rf "$dest"' EXIT
ditto -x -k "$zip" "$dest"
app="$dest/DualClip.app"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = com.dualclip.app
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
lipo "$app/Contents/MacOS/DualClip" -verify_arch arm64 x86_64
codesign --verify --strict --deep --verbose=2 "$app"
xcrun stapler validate "$app"
spctl -a -t exec -vv "$app"
for language in en ko ja zh-Hans; do
  cmp "Resources/$language.lproj/Localizable.strings" "$app/Contents/Resources/$language.lproj/Localizable.strings"
done
