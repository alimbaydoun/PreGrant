#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=${1:?Provide a signed release directory}
version=$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist)
url="https://github.com/alimbaydoun/PreGrant/releases/download/v$version/PreGrant-$version.dmg"
work=$(mktemp -d "$PWD/.build/check.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/Probe.app"
mkdir -p "$app/Contents/"{MacOS,Frameworks}
cp Resources/Info.plist "$app/Contents/"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string 0 "$plist"
plutil -replace CFBundleShortVersionString -string 0.1 "$plist"
plutil -replace CFBundleExecutable -string Probe "$plist"
plutil -remove NSServices "$plist"
plutil -replace SUEnableAutomaticChecks -bool false "$plist"
vendor="$PWD/.build/vendor/sparkle"
ditto "$vendor/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
swiftc -swift-version 6 -F "$vendor" -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' Tools/CheckFeed.swift -o "$app/Contents/MacOS/Probe"
codesign --force --sign - "$app"
python3 - "$dir/appcast.xml" "$app/Contents/MacOS/Probe" "$url" <<'PY'
import http.server, pathlib, subprocess, sys, threading

body = pathlib.Path(sys.argv[1]).read_bytes()
class Feed(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/appcast.xml":
            return self.send_error(404)
        self.send_response(200)
        self.send_header("Content-Type", "application/rss+xml")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

with http.server.HTTPServer(("127.0.0.1", 0), Feed) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    args = [sys.argv[2], f"http://127.0.0.1:{server.server_port}/appcast.xml", sys.argv[3]]
    subprocess.run(args, check=True, timeout=20)
    body = body.replace(b"<title>PreGrant", b"<title>PreGrunt", 1)
    if subprocess.run(args, timeout=20).returncode != 3:
        sys.exit("Expected rejection of modified feed")
    server.shutdown()
PY
