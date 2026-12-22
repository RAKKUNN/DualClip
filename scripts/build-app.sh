#!/bin/bash
# Run after swift package resolve. Build in isolation, leaving checkouts untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:?destination directory required}/DualClip.app"
test ! -e "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dep="${SWIFT_BUILD_DIR:-.build}/checkouts/KeyboardShortcuts"
revision=$(plutil -extract pins.0.state.revision raw Package.resolved)
test "$(git -C "$dep" rev-parse HEAD)" = "$revision"
mkdir "$work/KeyboardShortcuts"
git -C "$dep" archive "$revision" | tar -xf - -C "$work/KeyboardShortcuts"
cp -R Package.swift DualClip DualClipCore Tests "$work/"
# SwiftPM's generated bundle accessor looks in the .app root. Signed apps
# require resources under Contents/Resources. Adapt the single lookup before
# compilation so the compiler and linker run normally on both architectures.
test "$(grep -c '\.package(url: .*KeyboardShortcuts' "$work/Package.swift")" = 1
sed -i '' '/\.package(url: .*KeyboardShortcuts/c\
        .package(path: "KeyboardShortcuts")
' "$work/Package.swift"
utility="$work/KeyboardShortcuts/Sources/KeyboardShortcuts/Utilities.swift"
test "$(grep -Fc 'bundle: .module' "$utility")" = 1
sed -i '' 's/bundle: \.module/bundle: Bundle(url: Bundle.main.url(forResource: "KeyboardShortcuts_KeyboardShortcuts", withExtension: "bundle")!)!/' "$utility"
grep -Fq '.package(path: "KeyboardShortcuts")' "$work/Package.swift"
grep -Fq 'bundle: Bundle(url: Bundle.main.url' "$utility"
if grep -Fq 'bundle: .module' "$utility"; then exit 1; fi
app="$out/Contents"
res="$app/Resources"
mkdir -p "$res" "$app/MacOS"
cp DualClip/Info.plist "$app/"
cp -R Resources/*.lproj "$res/"
plutil -lint "$res"/*/*.strings
mkdir "$work/DualClip.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" icon.png --out "$work/DualClip.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" icon.png --out "$work/DualClip.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$work/DualClip.iconset" -o "$res/DualClip.icns"
for arch in arm64 x86_64; do
  args=(--package-path "$work" -c release --arch "$arch")
  swift build "${args[@]}"
  bin=$(swift build "${args[@]}" --show-bin-path)
  cp "$bin/DualClip" "$work/$arch"
  if [[ "$arch" = arm64 ]]; then
    cp -R "$bin/KeyboardShortcuts_KeyboardShortcuts.bundle" "$res/"
  fi
done
lipo -create "$work/arm64" "$work/x86_64" -output "$app/MacOS/DualClip"
lipo "$app/MacOS/DualClip" -verify_arch arm64 x86_64
