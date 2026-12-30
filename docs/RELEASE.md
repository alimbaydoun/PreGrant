# PreGrant 1.0 release checklist

## Build locally

Use macOS with full Xcode selected, Swift 6 and a macOS SDK supporting a 15.0 deployment target. Run from the repository root.

| Command | Result |
| --- | --- |
| `make test` | Runs the Swift package tests on the host |
| `make app` | Builds and ad hoc signs `dist/PreGrant.app` |
| `make dmg` | Rebuilds the local app and creates `dist/PreGrant-local.dmg` with an Applications shortcut |

Both local builds are for private testing. Each replaces the corresponding generated output. Packaging checks the plist, arm64 and x86_64 slices, each slice's minimum macOS version and the app signature. CI runs tests and builds the local app with read-only repository permissions. Keep checkout pinned to a reviewed commit and credential persistence disabled. CI has no release step or signing secrets.

## Produce a distribution candidate

Use a clean checkout of the intended commit. Confirm the version, build number, bundle ID and icon. The release Mac needs an existing valid Developer ID Application identity with its private key, a configured notarytool Keychain profile for the same team and network access to Apple. Keep signing material and credentials out of the repository.

```sh
make test
DEVELOPER_ID='Developer ID Application: Your Name (TEAMID)' \
NOTARY_PROFILE='your-existing-profile' make release
```

The release command checks the identity and profile, signs the universal app with the hardened runtime and secure timestamp, then submits a ZIP of the app to Apple. It staples and validates the app ticket before building the DMG. It signs, submits, staples and validates the DMG separately. It checks signatures, Gatekeeper assessments and disk image integrity before moving the candidate to `dist/PreGrant-1.0.dmg` and printing its SHA-256 digest. No tag, upload to GitHub or publication is performed.

A failed run can leave an older candidate in place. Require a successful exit and record the digest from that run with the commit and toolchain versions. If notarization fails, inspect the submission with `xcrun notarytool log SUBMISSION_ID --keychain-profile PROFILE`. Fix the issue and rebuild. Never substitute the local app or local DMG.

## Test the candidate before publishing

Record each result against the exact candidate digest, OS build, hardware architecture and target app version. These checks are pending. Repeat on fresh test accounts with SIP enabled and include native Intel coverage where supported.

| macOS | Gatekeeper | Finder | Guides and Settings | Individual resets |
| --- | --- | --- | --- | --- |
| 15 | Pending | Pending | Pending | Pending |
| 26 | Pending | Pending | Pending | Pending |
| 27 | Pending | Pending | Pending | Pending |

1. Download the signed DMG through a browser from a controlled test location. Verify its digest and that the download retains quarantine. Open it in Finder, drag the app into Applications, eject the image and launch normally. Check publisher and icon. Repeat offline on a fresh system after downloading to test stapling. Treat any need to bypass Gatekeeper as a failure.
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
