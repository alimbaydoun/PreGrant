import Foundation
import Darwin

/// A path can be reused by an installer while the recovery sheet is open.
public struct InstallationStamp: Equatable, Sendable {
    private let device: dev_t
    private let inode: ino_t
    private let modified: timespec
    private let metadata: timespec

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.device == rhs.device && lhs.inode == rhs.inode
            && lhs.modified.tv_sec == rhs.modified.tv_sec && lhs.modified.tv_nsec == rhs.modified.tv_nsec
            && lhs.metadata.tv_sec == rhs.metadata.tv_sec && lhs.metadata.tv_nsec == rhs.metadata.tv_nsec
    }

    public init?(_ url: URL) {
        guard url.isFileURL, url.pathExtension.lowercased() == "app" else { return nil }
        // Resolve the parent as the scanner does for /var and /tmp. Never follow a link
        // for the selected bundle. Direct removal separately requires a canonical location.
        guard let parent = realpath(url.deletingLastPathComponent().path, nil) else { return nil }
        defer { free(parent) }
        let path = String(cString: parent) + "/" + url.lastPathComponent
        let fd = open(path, O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var root = stat()
        guard fstat(fd, &root) == 0 else { return nil }
        device = root.st_dev
        inode = root.st_ino
        modified = root.st_ctimespec
        var info = stat()
        let plist = openat(fd, "Contents/Info.plist", O_NOFOLLOW_ANY | O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        if plist >= 0 {
            defer { close(plist) }
            metadata = fstat(plist, &info) == 0 ? info.st_ctimespec : timespec()
        } else {
            metadata = timespec()
        }
    }
}

public enum RecoverySource: Equatable, Sendable {
    case zoom, obs, raycast, appStore, original

    public init(app: AppInfo, hasReceipt: Bool) {
        switch (app.bundleID, app.teamID) {
        case ("us.zoom.xos", "BJ4HAAB9B3"): self = .zoom
        case ("com.obsproject.obs-studio", "2MMRE5MTB8"): self = .obs
        case ("com.raycast.macos", "SY64MV22J9"): self = .raycast
        default: self = hasReceipt ? .appStore : .original
        }
    }

    public var download: URL? {
        // Never navigate to an arbitrary URL embedded in the selected bundle.
        switch self {
        case .zoom: return URL(string: "https://zoom.us/download")
        case .obs: return URL(string: "https://obsproject.com/download")
        case .raycast: return URL(string: "https://www.raycast.com/")
        case .appStore: return URL(fileURLWithPath: "/System/Applications/App Store.app")
        case .original: return nil
        }
    }
}

public enum ReviewTool: String, CaseIterable, Sendable {
    case appCleaner = "AppCleaner"
    case pearcleaner = "Pearcleaner"

    public var bundleID: String {
        switch self {
        case .appCleaner: return "net.freemacsoft.AppCleaner"
        case .pearcleaner: return "com.alienator88.Pearcleaner"
        }
    }

    public func accepts(_ tool: AppInfo) -> Bool {
        guard tool.bundleID == bundleID else { return false }
        switch self {
        case .appCleaner:
            return tool.teamID == "X85ZX835W9" && ["3.7", "3.7.0"].contains(tool.version)
        case .pearcleaner:
            return tool.teamID == "BK8443AXLU" && tool.version == "5.4.3"
        }
    }
}

public struct RecoveryTarget: Sendable {
    public let app: AppInfo
    public let stamp: InstallationStamp
    public let source: RecoverySource
    public let canRemove: Bool

    public init(app: AppInfo, stamp: InstallationStamp) {
        self.app = app
        self.stamp = stamp
        source = RecoverySource(app: app, hasReceipt: FileManager.default.fileExists(
            atPath: app.url.appendingPathComponent("Contents/_MASReceipt/receipt").path))
        let roots = ["/Applications", FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications").path]
        let url = app.url.standardizedFileURL
        canRemove = roots.contains(url.deletingLastPathComponent().path)
            && url.path == app.url.path && url.resolvingSymlinksInPath().path == url.path
            && Self.isThirdParty(app) && url.path != Bundle.main.bundleURL.path
    }

    public static func isThirdParty(_ app: AppInfo) -> Bool {
        guard let id = app.bundleID?.lowercased(), !id.isEmpty, app.teamID != nil else { return false }
        return !id.hasPrefix("com.apple.") && id != "com.alimbaydoun.pregrant"
    }

    public enum Failure: LocalizedError {
        case changed, running, unavailable, duplicates
        public var errorDescription: String? {
            switch self {
            case .changed: return "This copy changed. Check the app again before continuing."
            case .running: return "Save your work and quit the app first."
            case .unavailable: return "Use Finder to review this copy manually."
            case .duplicates: return "Other copies may share settings. Use Finder to review this copy only."
            }
        }
    }

    public func validateRemoval(running: Bool, relatedFiles: Bool, copies: [URL]) throws {
        guard canRemove else { throw Failure.unavailable }
        guard !running else { throw Failure.running }
        if relatedFiles && Set(copies.map { $0.resolvingSymlinksInPath().path }) != [app.url.path] {
            throw Failure.duplicates
        }
        guard stamp == InstallationStamp(app.url), try Scanner.scan(app.url).matchesSelection(app),
              stamp == InstallationStamp(app.url) else { throw Failure.changed }
    }

    /// Only show a companion uninstaller with a matching developer signature and app-specific name.
    public func companion() -> URL? {
        guard canRemove, let team = app.teamID else { return nil }
        let base = app.url.deletingPathExtension().lastPathComponent
        let parent = app.url.deletingLastPathComponent()
        let names = ["Uninstall \(base).app", "\(base) Uninstaller.app"]
        for name in names {
            let url = parent.appendingPathComponent(name)
            guard let tool = try? Scanner.scan(url), tool.teamID == team,
                  tool.bundleID != nil, tool.bundleID != app.bundleID else { continue }
            return url
        }
        return nil
    }
}
