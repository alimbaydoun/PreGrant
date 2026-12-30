import Foundation

public enum Permission: String, CaseIterable, Hashable, Identifiable, Sendable {
    case screen, systemAudio, accessibility, control, input, fullDisk, camera, microphone, automation
    case contacts, calendars, reminders, photos, location, bluetooth, speech, localNetwork
    case desktop, documents, downloads, networkVolumes, removableVolumes, music, focus, home, motion
    public var id: String { rawValue }
}

public struct AppInfo: Sendable {
    public let url: URL
    public let name: String
    public let bundleID: String?
    public let version: String
    public let teamID: String?
    public let evidence: [Permission: [String]]
    public let warnings: [String]
    public init(url: URL, name: String, bundleID: String?, version: String, teamID: String?,
                evidence: [Permission: [String]], warnings: [String]) {
        self.url = url
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.teamID = teamID
        self.evidence = evidence
        self.warnings = warnings
    }
}

public struct Step: Identifiable, Hashable, Sendable {
    public let permission: Permission
    public var id: Permission { permission }
    public let title: String
    public let symbol: String
    public let purpose: String
    public let instructions: String
    public let practice: String?
    public let settingsPath: String
    public let settingsURL: URL?
    public let beforeLaunch: Bool
    public let optional: Bool
    public let guided: Bool
    public let evidence: [String]
}

public struct Checklist: Sendable {
    public let steps: [Step]
    public let guideName: String?
}
