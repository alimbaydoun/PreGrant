#!/bin/bash
# Download a specific GitHub-hosted build and verify provenance BEFORE signing.
set -euo pipefail
cd "$(dirname "$0")/.."
run=${1:?Pass the release workflow run ID}
[[ "$run" =~ ^[0-9]+$ ]]
repo=alimbaydoun/PreGrant
head=$(git rev-parse HEAD)
[[ -z "$(git status --porcelain)" && $(git ls-remote origin refs/heads/main | cut -f1) == "$head" ]] ||
    { echo "Check out a clean copy of the main commit to sign." >&2; exit 1; }
[[ $(gh run view "$run" -R "$repo" --json headSha,conclusion --jq '.headSha+" "+.conclusion') == "$head success" ]]
version=$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist)
mkdir -p dist
dir=$(mktemp -d "$PWD/dist/candidate.XXXXXXXX")
echo "Preparing $dir"
gh run download "$run" -R "$repo" -n PreGrant -D "$dir"
file="$dir/PreGrant-$version.dmg"
gh attestation verify "$file" --repo "$repo" --source-digest "$head" --source-ref refs/heads/main \
    --signer-workflow "$repo/.github/workflows/release.yml" --deny-self-hosted-runners
hdiutil verify "$file"
./scripts/sign.sh "$dir"
swift Tools/Verify.swift "$file"
./scripts/check-feed.sh "$dir"
echo "Verified $version release files in $dir"
