#!/bin/bash
# Update only the checked out Cask. All validation precedes replacement.
set -euo pipefail
file="$1/Casks/dualclip.rb"
version=${2:?version}
digest=${3:?expected sha256}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ $digest =~ ^[0-9a-f]{64}$ ]]
test "$(grep -Ec '^  version "[0-9]+\.[0-9]+\.[0-9]+"$' "$file")" = 1
test "$(grep -Ec '^  sha256 "[a-f0-9]{64}"$' "$file")" = 1
grep -Fqx '  url "https://github.com/RAKKUNN/DualClip/releases/download/v#{version}/DualClip-#{version}-universal.zip"' "$file"
old=$(awk '/^  version /{gsub(/"/,"",$2);print $2}' "$file")
if [[ $old = "$version" ]]; then
  grep -Fqx "  sha256 \"$digest\"" "$file"
  exit
fi
test "$(printf '%s\n' "$old" "$version" | sort -V | tail -1)" = "$version"
temp=$(mktemp "$file.XXXXXX")
trap 'rm -f "$temp"' EXIT
sed -e "s/^  version .*/  version \"$version\"/" -e "s/^  sha256 .*/  sha256 \"$digest\"/" "$file" >"$temp"
ruby -c "$temp"
chmod 644 "$temp"
mv "$temp" "$file"
