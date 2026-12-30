#!/bin/bash
# Run only on a maintainer Mac. CI has neither release keys nor publishing rights.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=${1:?Provide the folder containing a verified DMG and checksum}
plist=Resources/Info.plist
field() { plutil -extract "$1" raw -o - "$plist"; }
version=$(field CFBundleShortVersionString)
build=$(field CFBundleVersion)
account=$(field CFBundleIdentifier)
[[ $version =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ && $build =~ ^[1-9][0-9]*$ && $account == com.alimbaydoun.PreGrant ]]
name="PreGrant-$version.dmg"
dmg="$dir/$name"
[[ -f "$dmg" && ! -L "$dmg" && ! -L "$dir/appcast.xml" && ! -L "$dmg.sig" ]]
(cd "$dir" && shasum -a 256 "$name" | cmp - "$name.sha256")
./scripts/sparkle.sh
tools=.build/vendor/sparkle/bin
if [[ $("$tools/generate_keys" --account "$account" -p) != "$(field SUPublicEDKey)" ]]; then
    echo "Missing or incorrect PreGrant release key." >&2
    exit 1
fi
sign=("$tools/sign_update" --account "$account")
signature=$("${sign[@]}" -p "$dmg")
"${sign[@]}" --verify "$dmg" "$signature"
printf '%s\n' "$signature" >"$dmg.sig"
length=$(stat -f%z "$dmg")
cat >"$dir/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>PreGrant</title>
    <sparkle:bundleIdentifier>$account</sparkle:bundleIdentifier>
    <item>
      <title>PreGrant $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/alimbaydoun/PreGrant/releases/download/v$version/$name" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
"${sign[@]}" "$dir/appcast.xml"
"${sign[@]}" --verify "$dir/appcast.xml"
