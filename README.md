# PreGrant

Prepare permissions, troubleshoot access, uninstall an app or reinstall a fresh copy from one Mac utility. PreGrant looks for features that might ask for access and shows where to try them while you still have time to restart the app.

**1.0 is in development for macOS 15, 26 and 27.** Source is available under the MIT License. A signed, notarized download has yet to ship.

![Zoom screen sharing checklist in PreGrant](docs/Zoom.png)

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

A clue can belong to an optional feature or shared library. A scan cannot predict every request or verify another app's current grants. PreGrant uses offline signature checks for guide matching. It does not assess the app's safety, collect telemetry, edit privacy databases, install profiles or require disabling SIP.

### Reset one permission

Select the permission, open the **…** menu and choose **Reset**. Confirm only if you want macOS to forget the prior choice. PreGrant uses the system's tccutil with one supported service and one bundle ID. It declines ambiguous installations and unverified identities. Other copies sharing the identifier could be affected. A reset can let the app ask again and may require reopening it. There is no reset-all option.

## Uninstall or reinstall

Open **…** on the checklist or overview. If an app is too damaged to scan, choose **Reinstall App** on the error screen.

- **Reinstall App → Standard** starts with a replacement install. Use this first to keep settings where possible.
- **Reinstall App → Clean** shows removal options alongside the installation source. Back up local data first. Review any related files before confirming in a cleaner.
- **Uninstall App** suggests a method for this copy. **Other Options** shows alternatives. **Move App Only to Trash** requires confirmation and leaves related files alone.

![Clean reinstall of OBS Studio](docs/Recovery.png)

PreGrant recognizes Zoom's built-in uninstaller and checks for a same-developer companion named “Uninstall AppName.app” or “AppName Uninstaller.app” beside the target. It can also open a related-files review in an installed, recognized copy of [AppCleaner](https://freemacsoft.net/appcleaner/) 3.7 or [Pearcleaner](https://github.com/alienator88/Pearcleaner/blob/5.4.3/Pearcleaner/Logic/DeepLink.swift) 5.4.3. The cleaner receives the selected app's path and handles any related file removal. Check its selected files carefully. Both cleaners are optional.

PreGrant only offers direct removal for verified third-party apps directly inside /Applications or ~/Applications. Quit the app first. If multiple registered copies could share data, PreGrant withholds cleaner actions. For unverified, nested or damaged copies, use Finder and the developer’s removal instructions. System apps under /System and PreGrant itself are excluded.

Use the official link for a recognized build of Zoom, OBS Studio or Raycast. PreGrant checks for an App Store receipt for other apps. Otherwise use the original trusted installer. You complete the installation yourself. Keep the recovery window open and choose **Check Permissions** when the replacement is in place, or **Choose Installed App** if its location changed. PreGrant never treats removal as a permission reset.

## Build locally

Use a Mac with full Xcode and Swift 6. No third-party packages are required.

```sh
git clone https://github.com/alimbaydoun/PreGrant.git
cd PreGrant
make test
make app
open dist/PreGrant.app
```

Use `make dmg` for a local test image. Local builds are ad hoc signed. See the [distribution and test checklist](docs/RELEASE.md) for Developer ID signing and notarization.

## Contribute

[Design notes](docs/DESIGN.md) explain the setup flow. For each macOS release, recheck Settings labels, links and individual resets using disposable test accounts. For a new guide, include the vendor's instructions, signing team, bundle ID and tested version range in [Guides.swift](Sources/PreGrantCore/Guides.swift). Add tests for both matching and unfamiliar versions and keep optional features optional.

[MIT License](LICENSE)
