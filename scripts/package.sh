#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "PreGrant: $*" >&2; exit 1; }

mode=${1:-}
case "$mode" in
    app|dmg) ;;
    release)
        [[ ${DEVELOPER_ID:-} == "Developer ID Application: "?* ]] ||
            fail "Set DEVELOPER_ID to your full Developer ID Application identity."
        [[ -n ${NOTARY_PROFILE:-} ]] || fail "Set NOTARY_PROFILE to your notarytool Keychain profile."
        identities=$(security find-identity -v -p codesigning)
        grep -Fq "\"$DEVELOPER_ID\"" <<<"$identities" || fail "Valid signing identity unavailable."
        xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null
        ;;
    *) fail "Usage: $0 app|dmg|release" ;;
esac

plist=Resources/Info.plist
plutil -lint "$plist"
field() { plutil -extract "$1" raw -o - "$plist"; }
version=$(field CFBundleShortVersionString)
[[ $version == 1.0 ]] || fail "Expected version 1.0."
[[ $(field LSMinimumSystemVersion) == 15.0 ]] || fail "Expected macOS 15.0 minimum."
[[ $(field CFBundleExecutable) == PreGrant ]] || fail "Unexpected executable."
[[ $(field CFBundlePackageType) == APPL ]] || fail "Expected APPL bundle."
bundle_id=$(field CFBundleIdentifier)
[[ -n $bundle_id ]] || fail "Missing bundle ID."
build_number=$(field CFBundleVersion)
[[ -n $build_number ]] || fail "Missing build number."
case "$(field CFBundleIconFile)" in
    AppIcon|AppIcon.icns) ;;
    *) fail "Expected AppIcon.icns." ;;
esac

build=(swift build -c release --arch arm64 --arch x86_64 --product PreGrant)
"${build[@]}"
binary=$("${build[@]}" --show-bin-path)/PreGrant
archs=$(lipo -archs "$binary")
for arch in arm64 x86_64; do
    [[ " $archs " == *" $arch "* ]] || fail "Missing $arch slice."
    minimum=$(xcrun vtool -arch "$arch" -show-build "$binary" | awk '$1 == "minos" {print $2}')
    [[ $minimum == 15.0 ]] || fail "$arch deployment target is '$minimum', expected 15.0."
done

mkdir -p dist
work=$(mktemp -d "$PWD/dist/.package.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/image/PreGrant.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
install -m 755 "$binary" "$app/Contents/MacOS/PreGrant"
install -m 644 "$plist" "$app/Contents/Info.plist"
install -m 644 Resources/AppIcon.icns LICENSE "$app/Contents/Resources/"

notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$2"
    xcrun stapler validate "$2"
}

if [[ $mode == release ]]; then
    codesign --force --timestamp --options runtime --sign "$DEVELOPER_ID" "$app"
    ditto -c -k --keepParent "$app" "$work/PreGrant.zip"
    notarize "$work/PreGrant.zip" "$app"
    spctl --assess --type execute --verbose=2 "$app"
else
    codesign --force --sign - "$app"
fi
codesign --verify --strict --verbose=2 "$app"

if [[ $mode != app ]]; then
    ln -s /Applications "$work/image/Applications"
    dmg="$work/PreGrant-local.dmg"
    if [[ $mode == release ]]; then dmg="$work/PreGrant-$version.dmg"; fi
    hdiutil create -volname PreGrant -srcfolder "$work/image" -fs HFS+ -format UDZO "$dmg"
    if [[ $mode == release ]]; then
        codesign --timestamp --sign "$DEVELOPER_ID" "$dmg"
        notarize "$dmg" "$dmg"
        codesign --verify --strict --verbose=2 "$dmg"
        spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
    fi
    hdiutil verify "$dmg"
    mv -f "$dmg" dist/
    shasum -a 256 "dist/${dmg##*/}"
fi

if [[ $mode != release ]]; then
    if [[ -e dist/PreGrant.app ]]; then mv dist/PreGrant.app "$work/previous.app"; fi
    mv "$app" dist/
    echo "Built dist/PreGrant.app (ad hoc, for local testing only)"
fi
