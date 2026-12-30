# PreGrant releases

## Verify a download

The app uses an ad hoc macOS signature. PreGrant signs the disk image and update feed independently with Ed25519. Apple Developer ID and notarization are outside this distribution model.

From the download directory, check the SHA-256 file and GitHub provenance against the release workflow. The second command requires the GitHub CLI.

```sh
shasum -a 256 -c PreGrant-1.0.dmg.sha256
gh attestation verify PreGrant-1.0.dmg --repo alimbaydoun/PreGrant --signer-workflow alimbaydoun/PreGrant/.github/workflows/release.yml --source-ref refs/heads/main --deny-self-hosted-runners
```

The detached `.sig` is a base64 Ed25519 signature of the exact DMG. Use the key in [Info.plist](../Resources/Info.plist) from a trusted checkout with `swift Tools/Verify.swift /path/to/PreGrant-1.0.dmg` from the project root. Checksum, signature and provenance serve different purposes. Never accept an unexpected publisher, mismatch or failed check.

## Build and sign

Use full Xcode with Swift 6, Python 3 and a clean checkout. `make test` runs the core tests. `make app` creates a universal app. `make dmg` creates a local test image. `make release` creates the versioned DMG and checksum in dist. Building alone never signs the feed or publishes anything.

1. Update the version and increase CFBundleVersion for each release. Keep the Sparkle archive and Python wheel hashes pinned. Review changes to workflows, dependencies, the feed URL and public key before merging.
2. After CI passes on main, run `gh workflow run release.yml --ref main`. This builds and attests the DMG using standard hosted runners. The workflow has no release publishing permission and no private signing key.
3. On the signing Mac run `./scripts/candidate.sh RUN_ID` at the same main commit. It verifies the attestation and digest, signs the exact artifact and checks the signed feed with a disposable older client. Inspect the printed candidate directory. The feed points to the matching tag on GitHub Releases.
4. Test the candidate below. Publish the DMG, .sha256, .sig and appcast.xml together in the same stable GitHub release, tagged v followed by the exact version. Never replace published assets. Verify the latest feed and the public download against the candidate.

The Sparkle key lives in the local Keychain under account com.alimbaydoun.PreGrant. Back it up securely following [Sparkle’s signing documentation](https://sparkle-project.org/documentation/). Keep key backups outside the repository and CI. Losing this key would require a manual migration. Forks must replace the public key, identifiers and GitHub destinations.

## Test the candidate before publishing

Record each result against the exact candidate digest, OS build, hardware architecture and target app version. These checks are pending. Repeat on fresh test accounts with SIP enabled and include native Intel coverage where supported.

| macOS | Gatekeeper | Finder | Guides and Settings | Individual resets |
| --- | --- | --- | --- | --- |
| 15 | Pending | Pending | Pending | Pending |
| 26 | Pending | Pending | Pending | Pending |
| 27 | Pending | Pending | Pending | Pending |

1. Download the DMG from a controlled location with a browser, verify its provenance and digest, and preserve the quarantine attribute. Inspect the layout in light and dark appearance. Drag the app into Applications and test first launch with the system's normal policy. Record any block or additional approval. Never change system security policy in the build or installer. Check automatic and manual checks using a disposable older installation and confirm only the intended replacement is offered.
2. Select one app in Finder and invoke **Check with PreGrant** from Services. Test with PreGrant closed and already running. Verify that the correct app opens in the checklist without starting the target. Check a non-app and a multiple selection for safe handling.
3. Compare a guided app and an unfamiliar app. Follow Settings links and manual paths, exercise optional and skipped steps, and verify that opening Settings alone never marks access as tested. Trigger a real target prompt, deny it, then test recovery and relaunch. Recheck labels, links, permission grouping and target workflows after each macOS or guided app update. Revise affected guides and tests before claiming support.
4. Use disposable signed test apps. Give one app two test permissions and a second app one matching permission. Cancel a reset and verify all decisions remain. Confirm a reset for only the first app's microphone and trigger its prompt again. Verify its other permission and the second app's microphone decision remain intact. Check unsupported permissions, ambiguous copies and unsigned targets cannot cause a broad reset. Record errors and verify the manual Settings path.

## Recovery checks

Use disposable test accounts, fixtures and backed-up test data. Repeat on each supported macOS version.

- Start on the overview and on a permission detail. Confirm Standard is the default, Clean shows a backup warning, and switching modes never launches an uninstaller. Try a damaged app without readable metadata. Check that unverified copies offer no launch, reset, removal or cleaner action. Repeat with nested, remote and shared writable locations. Check the displayed filename and path with long names and invisible characters.
- Check verified download sources, App Store receipt handling, and an unknown developer. Compare each displayed host with the fixed destination and check the final page in the browser. Never infer an installer from an arbitrary Info.plist URL. Confirm Settings opens the intended Apple app or shows manual steps.
- Check Zoom's menu instructions. Nearby executables with uninstaller names must never appear as suggested actions. Test without a cleaner and with a single verified AppCleaner 3.7.0 build 4485. Confirm the correct target in review, then cancel and verify no file changes. Repeat with duplicate installations, a mismatched build and a changed receiver. Handoff must be unavailable or stop. Keep Pearcleaner and new builds disabled until a signed copy passes the same checks and the allowlist and tests are updated together.
- Quit a disposable signed app. Cancel Move App Only to Trash, verify the app remains, then repeat and confirm. Verify that only that copy reached Trash and its settings and privacy decisions remain. Test a running app, duplicate registrations, aliases, system apps, and replacement while the confirmation is open. Verify a locked fixture, matching managed preferences and the DisableAppRemoval policy each prevent Trash and cleaner handoff.
- Replace a disposable app in place, then install at a different location. Check both paths to a fresh checklist. Verify no automatic launch or reset.
