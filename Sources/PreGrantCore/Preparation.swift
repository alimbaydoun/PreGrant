import Foundation

public struct Preparation {
    public enum Status: String {
        case skipped = "Skipped"
        case tested = "Tested by you"
        case opened = "Opened · Unverified"
    }

    public var current: Permission?
    public private(set) var status: [Permission: Status] = [:]
    private let recommended: [Permission]

    public init(order: [Permission], optional: Set<Permission>) {
        recommended = order.filter { !optional.contains($0) }
        current = recommended.first
    }

    public init(steps: [Step]) {
        self.init(order: steps.map(\.id), optional: Set(steps.filter(\.optional).map(\.id)))
        // Offer screen sharing before a guided launch. Reviewing it is still optional.
        if current != nil, steps.contains(where: { $0.guided && $0.id == .screen }) {
            current = .screen
        }
    }

    public mutating func advance(_ result: Status) {
        guard let current else { return }
        status[current] = result
        self.current = recommended.first { status[$0] == nil }
    }

    public mutating func clear(_ permission: Permission) {
        status.removeValue(forKey: permission)
        current = permission
    }
}

public extension AppInfo {
    func matchesSelection(_ selection: AppInfo) -> Bool {
        verification == selection.verification && url == selection.url && bundleID == selection.bundleID && teamID == selection.teamID
            && name == selection.name && version == selection.version
    }
}

/// A reset must identify exactly one supported service and one known installation.
/// Never use an application name, a shell, or a global fallback.
public struct ResetRequest {
    public let arguments: [String]

    public enum Failure: LocalizedError {
        case unsupported, uncertain
        public var errorDescription: String? {
            switch self {
            case .unsupported: return "Review this permission in System Settings. An individual reset is unavailable."
            case .uncertain: return "Couldn’t identify one signed copy of this app. Review its access in System Settings."
            }
        }
    }

    public init(app: AppInfo, permission: Permission, matches: [URL]) throws {
        guard let service = Self.services[permission] else { throw Failure.unsupported }
        guard let id = app.bundleID, app.teamID?.isEmpty == false,
              id.utf8.count <= 255,
              id.range(of: #"\A[A-Za-z0-9][A-Za-z0-9-]*(\.[A-Za-z0-9][A-Za-z0-9-]*)+\z"#,
                       options: .regularExpression) != nil,
              Set(matches.map { $0.resolvingSymlinksInPath().path }) == [app.url.resolvingSymlinksInPath().path]
        else { throw Failure.uncertain }
        arguments = ["reset", service, id]
    }

    // Automation can cover multiple receiving apps. Leave that to Settings.
    private static let services: [Permission: String] = [
        .camera:"Camera", .microphone:"Microphone", .screen:"ScreenCapture",
        .input:"ListenEvent", .accessibility:"Accessibility", .contacts:"AddressBook",
        .calendars:"Calendar", .reminders:"Reminders", .speech:"SpeechRecognition",
        .music:"MediaLibrary", .motion:"Motion", .desktop:"SystemPolicyDesktopFolder",
        .documents:"SystemPolicyDocumentsFolder", .downloads:"SystemPolicyDownloadsFolder",
        .networkVolumes:"SystemPolicyNetworkVolumes", .removableVolumes:"SystemPolicyRemovableVolumes"
    ]
}
