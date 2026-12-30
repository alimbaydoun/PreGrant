import Darwin
import Foundation
import Security

/// Render bundle-supplied strings as a single line. Never use this transformation for file operations.
public enum DisplayText {
    public static func plain(_ value: String, limit: Int = 160) -> String {
        let prefix = value.unicodeScalars.prefix(limit)
        let cleaned = prefix.map { scalar -> String in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: return "�"
            default: return String(scalar)
            }
        }.joined()
        return cleaned + (value.unicodeScalars.prefix(limit + 1).count > limit ? "…" : "")
    }
}

public enum LocalInstallation {
    static let system = "/System/Applications"
    static let user = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path

    public static func canonical(_ url: URL) -> Bool {
        guard url.isFileURL, url.host?.isEmpty != false, url.query == nil, url.fragment == nil,
              url.pathExtension == "app", url.path == url.standardizedFileURL.path,
              url.path == DisplayText.plain(url.path, limit: 512),
              url.lastPathComponent.utf8.count <= 160,
              [system, "/Applications", user].contains(url.deletingLastPathComponent().path)
        else { return false }
        return url.path == url.resolvingSymlinksInPath().path
    }

    /// Require a local installation owned by root or this user. macOS lets the admin
    /// group install apps in /Applications. No other shared write access is accepted.
    static func secureDirectory(_ path: String) -> dev_t? {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var status = stat()
        var volume = statfs()
        guard fstat(fd, &status) == 0, fstatfs(fd, &volume) == 0,
              volume.f_flags & UInt32(MNT_LOCAL) != 0,
              status.st_uid == 0 || status.st_uid == geteuid(),
              status.st_mode & 0o002 == 0,
              status.st_mode & 0o020 == 0 || (status.st_gid == 80 && path.hasPrefix("/Applications")) else { return nil }
        // Darwin reports ENOENT for a descriptor with no extended ACL.
        guard let acl = acl_get_fd(fd) else { return errno == ENOENT ? status.st_dev : nil }
        defer { acl_free(UnsafeMutableRawPointer(acl)) }
        var entry: acl_entry_t?
        var selector = ACL_FIRST_ENTRY
        while acl_get_entry(acl, Int32(selector.rawValue), &entry) == 0 {
            var tag = ACL_UNDEFINED_TAG
            guard let entry, acl_get_tag_type(entry, &tag) == 0, tag == ACL_EXTENDED_DENY else { return nil }
            selector = ACL_NEXT_ENTRY
        }
        return status.st_dev
    }

    public static func permitted(_ url: URL) -> Bool {
        guard canonical(url), let parent = secureDirectory(url.deletingLastPathComponent().path),
              secureDirectory(url.path) == parent else { return false }
        return true
    }
}

/// A fresh, offline signature check is required immediately before a sensitive action.
/// The lightweight stamp also detects replacements across asynchronous UI transitions.
public struct VerifiedCopy: Equatable, Sendable {
    public let url: URL
    public let stamp: InstallationStamp
    public let bundleID: String
    public let team: String?
    public let build: String
    public let version: String
    private let codeIdentity: Data

    public var current: Bool {
        LocalInstallation.permitted(url) && stamp == InstallationStamp(url)
    }

    /// A familiar product identifier alone must never establish the publisher.
    static func publisherMatches(_ id: String, team: String) -> Bool {
        switch id.lowercased() {
        case "us.zoom.xos": return team == "BJ4HAAB9B3"
        case "com.obsproject.obs-studio": return team == "2MMRE5MTB8"
        case "com.raycast.macos": return team == "SY64MV22J9"
        case "net.freemacsoft.appcleaner": return team == "X85ZX835W9"
        case "com.alienator88.pearcleaner": return team == "BK8443AXLU"
        default: return !id.lowercased().hasPrefix("com.apple.") && id.lowercased() != "com.alimbaydoun.pregrant"
        }
    }

    public static func inspect(_ url: URL) -> VerifiedCopy? {
        guard !Task.isCancelled, LocalInstallation.permitted(url), let stamp = InstallationStamp(url) else { return nil }
        var object: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &object) == errSecSuccess, let code = object else { return nil }
        let platform = url.deletingLastPathComponent().path == LocalInstallation.system
        // Fixed requirements only. No bundle-provided text enters the policy expression.
        let policy = platform ? "anchor apple" : """
            anchor apple generic and (certificate leaf[field.1.2.840.113635.100.6.1.9] exists
            or (certificate 1[field.1.2.840.113635.100.6.2.6] exists
            and certificate leaf[field.1.2.840.113635.100.6.1.13] exists))
            """
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode |
                               kSecCSStrictValidate | kSecCSRestrictSymlinks).union(.noNetworkAccess)
        var details: CFDictionary?
        guard SecRequirementCreateWithString(policy as CFString, [], &requirement) == errSecSuccess,
              let requirement, SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess,
              !Task.isCancelled,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess,
              let signing = details as? [String: Any],
              let plist = signing[kSecCodeInfoPList as String] as? [String: Any],
              plist["CFBundlePackageType"] as? String == "APPL",
              let id = signing[kSecCodeInfoIdentifier as String] as? String,
              id == plist["CFBundleIdentifier"] as? String,
              id.utf8.count <= 255, id.range(of: #"\A[A-Za-z0-9][A-Za-z0-9.-]*\z"#, options: .regularExpression) != nil,
              let identity = signing[kSecCodeInfoUnique as String] as? Data, !identity.isEmpty,
              let build = plist["CFBundleVersion"] as? String, !build.isEmpty,
              let version = (plist["CFBundleShortVersionString"] ?? build) as? String else { return nil }
        let team = signing[kSecCodeInfoTeamIdentifier as String] as? String
        if !platform {
            guard let team, team.range(of: #"\A[A-Z0-9]{10}\z"#, options: .regularExpression) != nil,
                  publisherMatches(id, team: team)
            else { return nil }
        }
        let copy = VerifiedCopy(url: url, stamp: stamp, bundleID: id, team: platform ? nil : team,
                                build: build, version: version, codeIdentity: identity)
        return copy.current ? copy : nil
    }

    public func revalidate() throws {
        guard current, Self.inspect(url) == self else { throw RecoveryTarget.Failure.changed }
    }
}

public extension VerifiedCopy {
    static func systemApp(_ url: URL, id: String) async throws -> VerifiedCopy {
        let result = await Task.detached { inspect(url) }.value
        guard let result, result.team == nil, result.bundleID == id,
              url.deletingLastPathComponent().path == LocalInstallation.system else {
            throw RecoveryTarget.Failure.unavailable
        }
        return result
    }
}
