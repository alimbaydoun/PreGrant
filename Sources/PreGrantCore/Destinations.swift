import Foundation

/// No external string is parsed to decide what to open.
public enum WebDestination: String, CaseIterable, Sendable {
    case project = "https://github.com/alimbaydoun/PreGrant"
    case purchases = "https://support.apple.com/en-us/102417"
    case zoom = "https://zoom.us/download"
    case obs = "https://obsproject.com/download"
    case raycast = "https://www.raycast.com/"

    public var url: URL { URL(string: rawValue)! }
    public var host: String { url.host! }
}

public enum SettingsDestination {
    public static let privacy = URL(string: "x-apple.systempreferences:com.apple.preference.security")!
    public static let application = URL(fileURLWithPath: "/System/Applications/System Settings.app")

    private static let anchors: Set<String> = [
        "FilesAndFolders", "ScreenCapture", "AudioCapture", "Accessibility", "ListenEvent", "AllFiles",
        "Camera", "Microphone", "Automation", "Contacts", "Calendars", "Reminders", "Photos",
        "LocationServices", "Bluetooth", "SpeechRecognition", "Media", "Focus", "HomeKit", "Motion"
    ]

    public static func pane(_ anchor: String) -> URL? {
        guard anchors.contains(anchor) else { return nil }
        return URL(string: privacy.absoluteString + "?Privacy_" + anchor)
    }

    public static func accepts(_ url: URL) -> Bool {
        url.absoluteString == privacy.absoluteString || anchors.contains { pane($0)?.absoluteString == url.absoluteString }
    }
}

public enum UpdateDestination {
    public static let feed = "https://github.com/alimbaydoun/PreGrant/releases/latest/download/appcast.xml"

    public static func accepts(_ url: URL?, version: String) -> Bool {
        guard version.utf8.count <= 30,
              version.range(of: #"\A[0-9]+\.[0-9]+(?:\.[0-9]+)?\z"#, options: .regularExpression) != nil
        else { return false }
        return url?.absoluteString == "https://github.com/alimbaydoun/PreGrant/releases/download/v\(version)/PreGrant-\(version).dmg"
    }
}
