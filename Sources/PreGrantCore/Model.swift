import Foundation

public enum Permission: String, CaseIterable, Hashable, Identifiable, Sendable {
    case screen, systemAudio, accessibility, control, input, fullDisk, camera, microphone, automation
    case contacts, calendars, reminders, photos, location, bluetooth, speech, localNetwork
    case desktop, documents, downloads, networkVolumes, removableVolumes, music, focus, home, motion
    public var id: String { rawValue }
}

public struct AppInfo: Sendable {
    public let url: URL
    public internal(set) var verification: VerifiedCopy?
    public let name: String
    public var filename: String { DisplayText.plain(url.lastPathComponent, limit: 255) }
    public var displayPath: String { DisplayText.plain(url.path, limit: 1024) }
    public let bundleID: String?
    public let version: String
    public let teamID: String?
    public let evidence: [Permission: [String]]
    public let warnings: [String]
    public init(url: URL, name: String, bundleID: String?, version: String, teamID: String?,
                evidence: [Permission: [String]], warnings: [String]) {
        self.url = url
        self.name = DisplayText.plain(name, limit: 64)
        self.bundleID = bundleID
        self.version = DisplayText.plain(version, limit: 64)
        self.teamID = teamID
        self.evidence = evidence.mapValues { $0.map { DisplayText.plain($0) } }
        self.warnings = warnings.map { DisplayText.plain($0) }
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
