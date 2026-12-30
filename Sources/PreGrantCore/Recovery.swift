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
        case .zoom: return WebDestination.zoom.url
        case .obs: return WebDestination.obs.url
        case .raycast: return WebDestination.raycast.url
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

    /// Only enable builds whose file review and cancellation have been checked.
    public func accepts(_ copy: VerifiedCopy) -> Bool {
        copy.bundleID == bundleID && copy.current
            && qualified(team: copy.team, version: copy.version, build: copy.build)
    }

    func qualified(team: String?, version: String, build: String) -> Bool {
        switch self {
        case .appCleaner:
            return team == "X85ZX835W9" && version == "3.7.0" && build == "4485"
        case .pearcleaner:
            return false
        }
    }

    public static let enabled: [ReviewTool] = [.appCleaner]
}

public struct RecoveryTarget: Sendable {
    public let app: AppInfo
    public let stamp: InstallationStamp
    public let source: RecoverySource
    public var canRemove: Bool {
        guard let proof = app.verification, proof.stamp == stamp, proof.current,
              Self.isThirdParty(app), app.url.path != Bundle.main.bundleURL.path else { return false }
        return Self.removalPermitted(app.url, id: proof.bundleID)
    }

    // Treat known management signals as a reason to defer to Finder. A missing
    // preference file alone cannot establish that the app is unmanaged.
    static func removalPermitted(_ url: URL, id: String,
                                 managedRoot: String = "/Library/Managed Preferences",
                                 disabled: Bool = UserDefaults.standard.bool(forKey: "DisableAppRemoval")) -> Bool {
        var info = stat()
        guard !disabled, lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE | UF_APPEND | SF_APPEND | SF_RESTRICTED) == 0,
              FileManager.default.isDeletableFile(atPath: url.path) else { return false }
        // Only check for a marker. Never read another app's preferences.
        for directory in [managedRoot, managedRoot + "/" + NSUserName()] {
            if lstat(directory + "/" + id + ".plist", &info) == 0 || errno != ENOENT { return false }
        }
        return true
    }

    public init(app: AppInfo, stamp: InstallationStamp) {
        self.app = app
        self.stamp = stamp
        source = RecoverySource(app: app, hasReceipt: FileManager.default.fileExists(
            atPath: app.url.appendingPathComponent("Contents/_MASReceipt/receipt").path))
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
        try Self.checkSelection(app: app, running: running, relatedFiles: relatedFiles, copies: copies)
        guard canRemove, let proof = app.verification, proof.stamp == stamp else { throw Failure.unavailable }
        try proof.revalidate()
    }

    public static func checkSelection(app: AppInfo, running: Bool, relatedFiles: Bool, copies: [URL]) throws {
        guard !running else { throw Failure.running }
        if relatedFiles && Set(copies.map { $0.resolvingSymlinksInPath().path }) != [app.url.path] {
            throw Failure.duplicates
        }
    }
}
