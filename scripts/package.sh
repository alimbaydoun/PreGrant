#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "PreGrant: $*" >&2; exit 1; }

mode=${1:-}
case "$mode" in
    app|dmg|release) ;;
    *) fail "Usage: $0 app|dmg|release" ;;
esac

plist=Resources/Info.plist
plutil -lint "$plist"
field() { plutil -extract "$1" raw -o - "$plist"; }
version=$(field CFBundleShortVersionString)
[[ $version =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail "Expected a numeric version."
[[ $(field LSMinimumSystemVersion) == 15.0 ]] || fail "Expected macOS 15.0 minimum."
[[ $(field CFBundleExecutable) == PreGrant ]] || fail "Unexpected executable."
[[ $(field CFBundlePackageType) == APPL ]] || fail "Expected APPL bundle."
bundle_id=$(field CFBundleIdentifier)
[[ $bundle_id == com.alimbaydoun.PreGrant ]] || fail "Missing bundle ID."
build_number=$(field CFBundleVersion)
[[ $build_number =~ ^[1-9][0-9]*$ ]] || fail "Missing build number."
case "$(field CFBundleIconFile)" in
    AppIcon|AppIcon.icns) ;;
    *) fail "Expected AppIcon.icns." ;;
esac

./scripts/sparkle.sh
vendor="$PWD/.build/vendor/sparkle"
build=(swift build -c release --arch arm64 --arch x86_64 --product PreGrant
       -Xswiftc -DPREGRANT_UPDATES -Xswiftc -F -Xswiftc "$vendor"
       -Xlinker -F -Xlinker "$vendor" -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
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
mount="$work/volume"
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$mount" || return 1; fi
    rm -rf "$work"
}
trap cleanup EXIT
app="$work/image/PreGrant.app"
mkdir -p "$app/Contents/"{MacOS,Resources,Frameworks}
install -m 755 "$binary" "$app/Contents/MacOS/PreGrant"
install -m 644 "$plist" "$app/Contents/Info.plist"
install -m 644 Resources/AppIcon.icns LICENSE "$app/Contents/Resources/"
install -m 644 "$vendor/LICENSE" "$app/Contents/Resources/Sparkle.LICENSE"
ditto "$vendor/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
otool -L "$binary" | grep -F '@rpath/Sparkle.framework/' >/dev/null || fail "Missing Sparkle linkage."
codesign --force --sign - "$app"
codesign --verify --deep --strict --verbose=1 "$app"

if [[ $mode != app ]]; then
    python3 -m venv "$work/env"
    "$work/env/bin/python" -m pip --disable-pip-version-check install -q --only-binary=:all: --require-hashes -r scripts/layout-requirements.txt
    ln -s /Applications "$work/image/Applications"
    mkdir "$work/image/.background" "$mount"
    swift Tools/Installer.swift "$work/image/.background/install.png"
    hdiutil create -volname PreGrant -srcfolder "$work/image" -fs HFS+ -format UDRW "$work/writable.dmg"
    hdiutil attach -nobrowse -noautoopen -mountpoint "$mount" "$work/writable.dmg" >/dev/null
    mounted=true
    "$work/env/bin/python" scripts/layout.py "$mount"
    hdiutil detach "$mount"
    mounted=false
    name=PreGrant-local.dmg
    if [[ $mode == release ]]; then name="PreGrant-$version.dmg"; fi
    hdiutil convert "$work/writable.dmg" -format UDZO -o "$work/$name"
    hdiutil verify "$work/$name"
    hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$work/$name" >/dev/null
    mounted=true
    codesign --verify --deep --strict "$mount/PreGrant.app"
    [[ $(readlink "$mount/Applications") == /Applications && -s "$mount/.DS_Store" && -s "$mount/.background/install.png" ]] || fail "Missing installer layout."
    hdiutil detach "$mount"
    mounted=false
    if [[ $mode == release ]]; then rm -f "dist/$name.sig" dist/appcast.xml; fi
    mv -f "$work/$name" dist/
    (cd dist && shasum -a 256 "$name" >"$name.sha256" && shasum -a 256 -c "$name.sha256")
    echo "Built dist/$name (ad hoc, not notarized)"
fi
if [[ -e dist/PreGrant.app ]]; then mv dist/PreGrant.app "$work/previous.app"; fi
mv "$app" dist/
echo "Built dist/PreGrant.app"
