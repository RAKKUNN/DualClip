#!/bin/bash
set -euo pipefail
candidate=${1:?candidate ZIP}
expected=${2:?expected hash}
cask=${3:?previous Cask file}
tap=$(mktemp -d)
trap 'rm -rf "$tap"' EXIT
mkdir "$tap/Casks"
file="$tap/Casks/dualclip.rb"
cp "$cask" "$file"
test "$(shasum -a 256 "$candidate" | awk '{print $1}')" = "$expected"
# A tap with an unexpected URL must fail without overwriting the formula.
sed -i '' 's/universal.zip/invalid.zip/' "$file"
cp "$file" "$tap/invalid"
if scripts/update-cask.sh "$tap" 1.5.0 "$expected"; then exit 1; fi
cmp "$tap/invalid" "$file"
cp "$cask" "$file"
scripts/update-cask.sh "$tap" 1.5.0 "$expected"
grep -Fqx '  version "1.5.0"' "$file"
grep -Fqx "  sha256 \"$expected\"" "$file"
cp "$file" "$tap/updated"
scripts/update-cask.sh "$tap" 1.5.0 "$expected"
cmp "$tap/updated" "$file"
test "$(shasum -a 256 "$candidate" | awk '{print $1}')" = "$expected"
echo "PASS: failed safely, retried, duplicate was a no-op, archive intact"
