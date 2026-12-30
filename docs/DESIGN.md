# Permission setup on a Mac

The goal is to see the checklist immediately and start a relevant check in one click. Count macOS consent and actions inside the selected app separately.

## Choosing an app

[HubSpot's connected apps screen](https://mobbin.com/screens/037d85d0-3fd8-4611-b246-db8280519a49) places search beside a short list of recognizable app names and icons. [AppCleaner](https://freemacsoft.net/appcleaner/) accepts an app directly by drag and drop. PreGrant supports both paths in the same window. The toolbar holds search and the file picker. The whole window accepts a drop, so an empty drop target never takes space away from the list.

## Seeing the whole checklist

[Vanta's permission details](https://mobbin.com/screens/6dd83a18-ede6-44a5-adc5-2ebff239c7de) keep categories aligned in compact rows. HubSpot and Vanta are web references. The Mac implementation follows Apple's guidance on [lists](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables) and [toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars). A sidebar keeps other permissions visible while the user reads one feature's instructions. The selected app's icon identifies the target. The sidebar uses system selection colors and the bottom bar keeps the next action in place.

## Making a decision

[Apple's privacy guidance](https://developer.apple.com/design/human-interface-guidelines/privacy) emphasizes the connection between a request and a feature the user wants. [Apple's screen recording instructions](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac) also distinguish screen capture from audio-only access.

PreGrant separates preparation in Settings from trying a feature in the app. It can show an optional screen-sharing step before a Zoom call without treating remote control as necessary. Returning from Settings only records a visit. A checkmark means the user tested that feature. Settings remains the authority for actual access.

## Checks for future changes

- Search for Zoom Workplace, press Return and verify the first action opens the screen recording pane. Skip it and verify the camera test is next.
- Check that the Zoom example shows all nine rows in the default window at standard text size. Longer lists must scroll and keep the active step reachable.
- Try a generic app, an unsupported version and a tool with only optional permissions. No elevated permission should be automatically selected for approval.
- Verify the same workflow with keyboard navigation, VoiceOver, light and dark appearances, and a narrow window.
