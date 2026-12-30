import Foundation

public enum Guides {
    private struct Rule {
        let purpose: String
        let instructions: String
        let optional: Bool

        init(_ purpose: String, _ instructions: String, optional: Bool = true) {
            self.purpose = purpose
            self.instructions = instructions
            self.optional = optional
        }
    }

    public static func checklist(for app: AppInfo,
                                 os: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> Checklist {
        let control: Permission = os.majorVersion >= 27 ? .control : .accessibility
        let scoped = os.majorVersion > 27 || (os.majorVersion == 27 && os.minorVersion >= 3)
        let (name, rules) = guide(for: app, control: control, os: os, scoped: scoped)
        var evidence = app.evidence
        // Older systems share one pane. On 27, only fold known control workflows.
        let other: Permission = control == .control ? .accessibility : .control
        if os.majorVersion < 27 || rules[control] != nil, let additional = evidence.removeValue(forKey: other) {
            evidence[control, default: []] += additional
        }
        let steps = Permission.allCases.compactMap { permission -> Step? in
            let rule = rules[permission]
            guard rule != nil || evidence[permission] != nil else { return nil }
            let info = details(permission, os: os, scoped: scoped)
            // The guide supplies the exact in-app trigger instead of the generic one.
            let instructions: String
            if let rule, !info.beforeLaunch {
                instructions = rule.instructions + " Review any macOS request."
            } else {
                instructions = info.instructions
            }
            let url = info.anchor.flatMap {
                URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\($0)")
            }
            return Step(permission: permission, title: info.title, symbol: info.symbol,
                        purpose: rule?.purpose ?? info.purpose, instructions: instructions,
                        practice: info.beforeLaunch ? rule?.instructions : nil,
                        settingsPath: "System Settings → Privacy & Security → " + info.pane,
                        settingsURL: url, beforeLaunch: info.beforeLaunch, optional: rule?.optional ?? true,
                        guided: rule != nil, evidence: evidence[permission] ?? [])
        }
        return Checklist(steps: steps, guideName: name)
    }

    // Scanner supplies a verified team. Restrict each workflow to the reviewed release line.
    private static func guide(for app: AppInfo, control: Permission, os: OperatingSystemVersion,
                              scoped: Bool) -> (String?, [Permission: Rule]) {
        func matches(_ pattern: String) -> Bool {
            app.version.range(of: pattern, options: .regularExpression) != nil
        }
        switch (app.bundleID, app.teamID) {
        // https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0062765
        // https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0061836
        // https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0064868
        // https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0065790
        case ("us.zoom.xos", "BJ4HAAB9B3") where matches(#"\A7\.3\.[0-9]+(?: \([0-9]+\))?\z"#):
            var zoom: [Permission: Rule] = [
                .microphone: Rule("Speak in meetings and check your input volume.",
                                  "Sign in to Zoom. Click your profile picture → Settings → Audio → Test microphone. Zoom records your voice and plays it back.", optional: false),
                .camera: Rule("Preview your video before joining a meeting.",
                              "Sign in to Zoom. Click your profile picture → Settings → Video & effects. Select your camera and check the preview.", optional: false),
                .screen: Rule("Share a window or your desktop with meeting participants.",
                              "During a Zoom meeting, open Share to review available windows. Cancel before sharing."),
                control: Rule("Let a meeting participant control your keyboard and mouse. Skip this for ordinary screen sharing.",
                              "In the Zoom web portal, check Settings → Meeting → In Meeting (Basic) → Remote control. Leave it off unless needed.")
            ]
            // The vendor documents file access, but the specific locations vary by user.
            for folder in [Permission.desktop, .documents, .downloads, .networkVolumes, .removableVolumes]
                where app.evidence[folder] != nil {
                let title = details(folder, os: os, scoped: scoped).title
                zoom[folder] = Rule("Share a file in chat or save a local recording.",
                                    "Open the chat file picker or recording settings, then cancel. Under Files & Folders, expand Zoom and review only \(title).")
            }
            return ("Zoom Workplace", zoom)
        // https://obsproject.com/kb/macos-permissions-guide
        case ("com.obsproject.obs-studio", "2MMRE5MTB8") where matches(#"\A32\.2\.[0-9]+\z"#):
            let review = "In OBS Studio → Review App Permissions, choose "
            return ("OBS Studio", [
                .screen: Rule("Capture windows or your desktop in a scene.",
                              "You can also use OBS Studio → Review App Permissions → Screen Recording.", optional: false),
                .camera: Rule("Add a webcam or capture card to a scene.", review + "Camera."),
                .microphone: Rule("Record your voice or another audio input.", review + "Microphone.", optional: false),
                control: Rule("Use OBS hotkeys while another app is active. Broad control can expose keystrokes.",
                              "For background hotkeys, OBS Studio → Review App Permissions calls this Accessibility.")
            ])
        // https://manual.raycast.com/accessibility-permission
        // https://manual.raycast.com/window-management
        // https://manual.raycast.com/ai/dictation
        case ("com.raycast.macos", "SY64MV22J9") where matches(#"\A2\.18\.[0-9]+(?:\.[0-9]+)?\z"#):
            return ("Raycast", [
                control: Rule("Move windows and expand snippets. Broad control can expose keystrokes and private data.",
                              "Select Raycast itself. Focus a spare window, run Left Half in Raycast, then run Restore."),
                .microphone: Rule("Turn speech into text with Raycast Dictation.",
                                  "Run Get Started with Dictation in Raycast. Say a short phrase in the practice field and check the text."),
                .screen: Rule("App Context sends nearby text and the window title to the transcription model.",
                              "Skip this for basic Dictation. Test App Context with a blank document.")
            ])
        default:
            return (nil, [:])
        }
    }

    private struct Details {
        let title: String
        let symbol: String
        let anchor: String?
        let purpose: String
        let instructions: String
        let pane: String
        let beforeLaunch: Bool

        init(_ title: String, _ symbol: String, _ anchor: String?, _ purpose: String,
             _ instructions: String, pane: String? = nil, beforeLaunch: Bool = false) {
            self.title = title
            self.symbol = symbol
            self.anchor = anchor
            self.purpose = purpose
            self.instructions = instructions
            self.pane = pane ?? title
            self.beforeLaunch = beforeLaunch
        }
    }

    // https://support.apple.com/guide/mac-help/mchl211c911f/mac
    // https://support.apple.com/en-us/149699
    private static func details(_ permission: Permission, os: OperatingSystemVersion, scoped: Bool) -> Details {
        let capture = "Screen & System Audio Recording"
        let add = "If the app is missing, click + and choose it. Review its switch."
        let manual = "Click + and select the app under Recently Requested or choose it from disk."
        func files(_ title: String, _ symbol: String, _ location: String) -> Details {
            Details(title, symbol, "FilesAndFolders", "Read or save files \(location).",
                    "Try opening a file \(location). In Files & Folders, expand the app and review only \(title).",
                    pane: "Files & Folders")
        }
        switch permission {
        case .screen:
            return Details("Screen Recording", "rectangle.on.rectangle", "ScreenCapture",
                           "Capture windows or your display, which may include private information.",
                           "Find the app under Screen & System Audio Recording. " + add, pane: capture, beforeLaunch: true)
        case .systemAudio:
            return Details("System Audio Only", "speaker.wave.2", "AudioCapture",
                           "Record audio playing on your Mac without sharing the screen.",
                           "Find the app under System Audio Recording Only. " + add, pane: capture, beforeLaunch: true)
        case .accessibility, .control:
            let broad = permission == .control && os.majorVersion >= 27
            let title = broad ? (scoped ? "System & App Protection Override" : "Device Control and Data Access") : "Accessibility"
            let instructions = broad && scoped
                ? manual + " Prefer Choose Apps and Ask First. An override exposes all data and keystrokes."
                : "Only allow control for an app you trust. " + add
            return Details(title, "accessibility", broad ? nil : "Accessibility",
                           "Read and control other apps, potentially including sensitive text.", instructions, beforeLaunch: true)
        case .input:
            return Details("Input Monitoring", "keyboard", "ListenEvent",
                           "Observe keys and pointer activity even while you use other apps.",
                           "Only allow this for trusted input tools. " + add, beforeLaunch: true)
        case .fullDisk:
            return Details("Full Disk Access", "externaldrive", scoped ? nil : "AllFiles",
                           "Read or change protected files, including messages and backups.",
                           scoped ? manual + " Prefer Choose Folder if offered. Only allow the entire disk if you trust the app with all your data."
                                  : "Try selecting just the folder you need first. If all files are essential, review Full Disk Access. " + add,
                           beforeLaunch: true)
        case .camera:
            return Details("Camera", "video", "Camera", "Show or record video from your camera.",
                           "Open a camera preview and review any macOS request. Check Camera if the preview stays blank.")
        case .microphone:
            return Details("Microphone", "mic", "Microphone", "Capture your voice or audio from an input device.",
                           "Try a mic test or short recording. Review the request and check Microphone if input is silent.")
        case .automation:
            return Details("Automation", "gearshape.2", "Automation", "Send commands to another app.",
                           "Run the action that controls another app. Check the target named in the request and review each target under Automation.")
        case .contacts:
            return Details("Contacts", "person.2", "Contacts", "Look up people and their contact information.",
                           "Try choosing a person. Share only the contacts you need if offered.")
        case .calendars:
            return Details("Calendars", "calendar", "Calendars", "Add events or read your schedule.",
                           "Open the calendar feature. Choose add-only access if you only need to save events.")
        case .reminders:
            return Details("Reminders", "checklist", "Reminders", "Read or update tasks and reminder lists.",
                           "Open the reminders integration and review the request before syncing lists.")
        case .photos:
            return Details("Photos", "photo", "Photos", "Browse or save images in your photo library.",
                           "Open the photo feature. Choose selected photos or add-only access if available.")
        case .location:
            return Details("Location Services", "location", "LocationServices", "Use your Mac’s location for nearby results.",
                           "Try the current-location feature. Review the app’s entry in Location Services.")
        case .bluetooth:
            return Details("Bluetooth", "antenna.radiowaves.left.and.right", "Bluetooth", "Find nearby Bluetooth accessories.",
                           "Start a device scan in the app and review the Bluetooth request.")
        case .speech:
            return Details("Speech Recognition", "waveform", "SpeechRecognition", "Turn spoken words into text.",
                           "Try transcription. Review speech recognition and microphone requests separately.")
        case .localNetwork:
            return Details("Local Network", "network", nil, "Discover and connect to devices on your network.",
                           "Start device discovery on a trusted network. Review the app under Local Network.")
        case .desktop: return files("Desktop Folder", "desktopcomputer", "on your Desktop")
        case .documents: return files("Documents Folder", "doc", "in Documents")
        case .downloads: return files("Downloads Folder", "arrow.down.circle", "in Downloads")
        case .networkVolumes: return files("Network Volumes", "server.rack", "on a connected network share")
        case .removableVolumes: return files("Removable Volumes", "externaldrive", "on an external drive")
        case .music:
            return Details("Media & Apple Music", "music.note", "Media", "Access your media library and listening activity.",
                           "Open the music integration and review the library request before syncing.")
        case .focus:
            return Details("Focus", "moon", "Focus", "Share when you have notifications silenced.",
                           "Try sharing your Focus status and review the request in the app.")
        case .home:
            return Details(os.majorVersion >= 27 ? "Home" : "HomeKit", "house", "HomeKit", "Read home data or control accessories.",
                           "Open the home integration. Review which accessories the app could control before allowing access.")
        case .motion:
            return Details("Motion & Fitness", "figure.walk", "Motion", "Access motion and fitness activity.",
                           "Open the activity feature and review its request before importing data.")
        }
    }
}
