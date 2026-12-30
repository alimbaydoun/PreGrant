#!/bin/bash
# Fetch the upstream release as data. Authenticate every archive before extraction.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.2
hash=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
mkdir -p .build/vendor
cd .build/vendor
archive="Sparkle-$version.tar.xz"
if [[ ! -f "$archive" ]]; then
    temp=$(mktemp ./archive.XXXXXXXX)
    trap 'rm -f "$temp"' EXIT
    curl --fail --silent --show-error --location --retry 3 --proto '=https' \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/$archive" -o "$temp"
    echo "$hash  $temp" | shasum -a 256 -c -
    mv "$temp" "$archive"
fi
echo "$hash  $archive" | shasum -a 256 -c -
destination=$(mktemp -d ./unpack.XXXXXXXX)
tar -xf "$archive" -C "$destination"
codesign --verify --deep --strict "$destination/Sparkle.framework"
for tool in generate_keys sign_update generate_appcast; do
    codesign --verify --strict "$destination/bin/$tool"
done
rm -rf sparkle
mv "$destination" sparkle
