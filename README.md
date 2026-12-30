# PreGrant

Check Mac app permissions before a call, recording or presentation. PreGrant shows which features might ask for access and how to test them while you still have time to quit and reopen the app.

[Website](https://alibaydoun.me/PreGrant/) · [Discussions](https://github.com/alimbaydoun/PreGrant/discussions) · [Report a bug or request a feature](https://github.com/alimbaydoun/PreGrant/issues/new/choose)

**Free for macOS 15, 26 and 27.** Apple silicon and Intel. MIT license.

## Install

[Download PreGrant 1.0](https://github.com/alimbaydoun/PreGrant/releases/download/v1.0/PreGrant-1.0.dmg). Open the DMG, drag PreGrant into Applications and open it there. [Release notes](https://github.com/alimbaydoun/PreGrant/releases/tag/v1.0)

**Updates** appear in the PreGrant menu. Sparkle checks GitHub for new releases automatically. You choose when to install. Turn off **Check Automatically** for manual checks only. The updater sends no app inventory or permission results. [Verify a download](docs/RELEASE.md#verify-a-download).

![PreGrant walks through Zoom screen recording, camera, microphone and the checklist overview](docs/PreGrant.gif)

[View a still screenshot](docs/Zoom.png) · [Troubleshoot a permission](#reset-one-permission) · [Uninstall or reinstall an app](#uninstall-or-reinstall)

## Check an app

1. Search for an installed app and press Return, drag one into the window, or press ⌘O. In Finder, select the app and use **Finder → Services → Check with PreGrant**. If the command is missing, see [Manage services on Mac](https://support.apple.com/guide/mac-help/use-services-in-apps-mchlp1012/mac).
2. Check **Before launch** first. Open Settings to review an item, or skip it. Access decisions stay in macOS. If a shortcut lands in the wrong place, follow the path shown in PreGrant.
3. Choose **Open** when you want to try a feature. For example, try the microphone test in Zoom before joining a call. Save your work if macOS asks you to quit and reopen the app.
4. Use **Mark Tested** after the feature works. Returning from Settings alone leaves access unverified. Select any row to revisit it or open **Overview** to see what remains. Progress lasts for the current check.

### Built-in guides

PreGrant uses the bundle ID, verified signing team and version to choose a guide. Other versions and apps get the general checklist.

| App | Guide versions | Examples |
| --- | --- | --- |
| [Zoom Workplace](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0062765) | 7.3.x | Screen sharing, camera preview, microphone playback |
| [OBS Studio](https://obsproject.com/kb/macos-permissions-guide) | 32.2.x | Screen capture, hotkeys, camera and microphone |
| [Raycast](https://manual.raycast.com/accessibility-permission) | 2.18.x | Window management, Dictation and App Context |

### Privacy and limits

PreGrant lists apps in common Applications folders. Only the app you choose gets scanned. It inspects local metadata, entitlements, selected binary strings and nested components without running the target. Large or unreadable components can leave gaps. Open **Scan details** for warnings and **Why this appears** for evidence.

A clue can belong to an optional feature or shared library. A scan cannot predict every request or verify another app's current grants. PreGrant checks signatures locally. A valid signature identifies a publisher and helps detect changes. It cannot tell you whether an app is safe. PreGrant collects no telemetry, edits no privacy databases and requires neither Full Disk Access nor changes to SIP.

### What happens when a check fails

PreGrant shows the filename and path and checks the selected installation again before launch, reset, removal or cleaner review. Direct actions require a verified copy immediately inside `/Applications` or `~/Applications`. Apple platform apps in `/System/Applications` have separate identity checks and no reset or removal actions.

If PreGrant can't verify a copy, **Scan only** shows the clues it could read. Use **Show in Finder** to inspect the file or **Reinstall Help** for recovery instructions when available. After replacing an app, scan it again. PreGrant never starts a replacement automatically.

Web buttons show the destination domain. Only [fixed HTTPS addresses](Sources/PreGrantCore/Destinations.swift) can open in the browser. PreGrant never takes links from an app's metadata or downloads installers. Settings shortcuts use a separate list of panes and target Apple's System Settings app.

### Reset one permission

Select the permission, open the **…** menu and choose **Reset**. Confirm only if you want macOS to forget the prior choice. PreGrant uses the system's tccutil with one supported service and one bundle ID. It declines ambiguous installations and unverified identities. Other copies sharing the identifier could be affected. A reset can let the app ask again and may require reopening it. There is no reset-all option.

## Uninstall or reinstall

Open **…** on the checklist or overview. For a damaged copy, look for **Reinstall Help** in the scan results.

- **Reinstall App → Standard** starts with a replacement install. Use this first to keep settings where possible.
- **Reinstall App → Clean** shows removal options alongside the installation source. Back up local data first. Review any related files before confirming in a cleaner.
- **Uninstall App** suggests a method for this copy. **Other Options** shows alternatives. **Move App Only to Trash** requires confirmation and leaves related files alone.

![Clean reinstall of OBS Studio](docs/Recovery.png)

For verified Zoom installations, PreGrant shows Zoom's own uninstall steps. For other apps, look for instructions from the developer. PreGrant never picks an uninstaller by filename.

For optional related-file review, PreGrant can pass the selected app's path to a single verified installation of [AppCleaner](https://freemacsoft.net/appcleaner/) 3.7.0 (build 4485). Review each selection before proceeding. The cleaner controls what it removes. Other builds and Pearcleaner remain disabled pending review and cancellation testing.

PreGrant only offers direct removal for verified third-party apps directly inside /Applications or ~/Applications. Quit the app first. If multiple registered copies could share data, PreGrant withholds cleaner actions. For unverified, nested or damaged copies, use Finder and the developer’s removal instructions. System apps under /System and PreGrant itself are excluded.

PreGrant defers to Finder for locked apps, copies you cannot delete and apps with a matching managed preferences file. This check cannot identify every organization-managed installation. Administrators can set the Boolean preference `DisableAppRemoval` to true in `com.alimbaydoun.PreGrant` to disable direct removal and cleaner handoff throughout PreGrant.

Use the official link for a recognized build of Zoom, OBS Studio or Raycast. An App Store receipt is only a hint to check your purchases. Otherwise use the original trusted installer. You complete the installation yourself. Keep the recovery window open and choose **Check Permissions** when the replacement is in place, or **Choose Installed App** if its location changed. PreGrant never treats removal as a permission reset.

## Build locally

Use a Mac with full Xcode and Swift 6. Packaging fetches the pinned Sparkle release. Creating a DMG also uses Python 3 with two build-only packages in a temporary environment.

```sh
git clone https://github.com/alimbaydoun/PreGrant.git
cd PreGrant
make test
make app
open dist/PreGrant.app
```

Use `make dmg` for a local test image. See the [distribution and test checklist](docs/RELEASE.md) for release signing and provenance.

## Contribute

[Read the contribution guide](CONTRIBUTING.md) to run a local build, improve an app guide or submit a change.

[Design notes](docs/DESIGN.md) explain the setup flow. For each macOS release, recheck Settings labels, links and individual resets using disposable test accounts. For a new guide, include the vendor's instructions, signing team, bundle ID and tested version range in [Guides.swift](Sources/PreGrantCore/Guides.swift). Add tests for both matching and unfamiliar versions and keep optional features optional.

[MIT License](LICENSE)
