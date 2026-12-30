import Darwin
import Foundation
import MachO
import Security

public enum Scanner {
    public static func scan(_ url: URL) throws -> AppInfo {
        try Task.checkCancellation()
        guard url.isFileURL, url.pathExtension.lowercased() == "app" else {
            throw ScanFailure("Select a Mac application ending in .app.")
        }
        // Resolve aliases in the parent path (for example /var), never inside the app.
        guard let parent = realpath(url.deletingLastPathComponent().path, nil) else {
            throw ScanFailure("Cannot find this application. Choose it again in Finder.")
        }
        defer { free(parent) }
        let root = URL(fileURLWithPath: String(cString: parent), isDirectory: true)
            .appendingPathComponent(url.lastPathComponent)
        let scan = Inspection()
        let info = try scan.metadata(root)
        guard info["CFBundlePackageType"] == nil || info.string("CFBundlePackageType") == "APPL" else {
            throw ScanFailure("This bundle is not a Mac application.")
        }
        let team = scan.inspect(root, info: info, primary: true)
        scan.walk(root.appendingPathComponent("Contents"), depth: 0)
        try Task.checkCancellation()
        return AppInfo(url: url, name: info.string("CFBundleDisplayName") ?? info.string("CFBundleName")
                       ?? url.deletingPathExtension().lastPathComponent,
                       bundleID: info.string("CFBundleIdentifier"),
                       version: info.string("CFBundleShortVersionString") ?? info.string("CFBundleVersion") ?? "",
                       teamID: team, evidence: scan.evidence, warnings: scan.warnings)
    }
}

private struct ScanFailure: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

private typealias Metadata = [String: Any]

private extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String? {
        guard let text = self[key] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return text
    }
}

private final class Inspection {
    var evidence: [Permission: [String]] = [:]
    var warnings: [String] = []
    private var remainingEntries = 2048
    private var remainingComponents = 64
    private var remainingBytes = 48 * 1024 * 1024

    private func warn(_ message: String) {
        guard !warnings.contains(message) else { return }
        if warnings.count < 5 { warnings.append(message) }
        else if warnings.count == 5 { warnings.append("Some additional components could not be fully inspected.") }
    }

    private func record(_ permission: Permission, _ clue: String, in component: URL) {
        let text = "\(component.lastPathComponent) · \(clue)"
        if evidence[permission, default: []].count < 8, !evidence[permission, default: []].contains(text) {
            evidence[permission, default: []].append(text)
        }
    }

    private func file(_ url: URL) throws -> (FileHandle, Int) {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw ScanFailure("Cannot safely open \(url.lastPathComponent).") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var status = stat()
        guard fstat(fd, &status) == 0, status.st_mode & S_IFMT == S_IFREG else {
            throw ScanFailure("Expected a regular file for \(url.lastPathComponent).")
        }
        return (handle, Int(status.st_size))
    }

    func metadata(_ app: URL) throws -> Metadata {
        let path = app.appendingPathComponent("Contents/Info.plist")
        guard let (handle, size) = try? file(path), size > 0, size <= 2 * 1024 * 1024,
              let data = try? handle.read(upToCount: size),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? Metadata,
              !info.isEmpty, let name = info.string("CFBundleExecutable"),
              name != ".", name != "..", !name.contains("/"), !name.utf8.contains(0) else {
            throw ScanFailure("Cannot read valid Mac app metadata for \(app.lastPathComponent). Choose an intact .app bundle.")
        }
        return info
    }

    @discardableResult
    func inspect(_ app: URL, info: Metadata, primary: Bool) -> String? {
        for (key, permission) in Self.usage where info[key] != nil {
            record(permission, key, in: app)
        }
        guard let name = info.string("CFBundleExecutable") else { return nil }
        let executable = app.appendingPathComponent("Contents/MacOS").appendingPathComponent(name)
        guard inspectBinary(executable, component: app), !Task.isCancelled else { return nil }

        var code: SecStaticCode?
        var details: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess,
              let signing = details as? Metadata else {
            warn("Signing information was unavailable for \(app.lastPathComponent).")
            return nil
        }
        if let entitlements = signing[kSecCodeInfoEntitlementsDict as String] as? Metadata {
            for (key, permission) in Self.entitlements where entitlements[key] as? Bool == true {
                record(permission, key, in: app)
            }
        }
        guard primary, !Task.isCancelled else { return nil }

        // Only use a team for guides when the signature seals this identity and
        // chains to Apple. Entitlements alone are merely static hints.
        var requirement: SecRequirement?
        guard let team = signing.string(kSecCodeInfoTeamIdentifier as String),
              team.range(of: "^[A-Z0-9]{10}$", options: .regularExpression) != nil,
              let id = info.string("CFBundleIdentifier"),
              signing.string(kSecCodeInfoIdentifier as String) == id,
              SecRequirementCreateWithString("anchor apple generic and certificate leaf[subject.OU] = \"\(team)\"" as CFString,
                                             [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures |
                kSecCSDoNotValidateResources | kSecCSRestrictSymlinks).union(.noNetworkAccess), requirement) == errSecSuccess else {
            warn("Could not verify the signing team for \(app.lastPathComponent). Only static clues are available.")
            return nil
        }
        return team
    }

    func walk(_ directory: URL, depth: Int) {
        guard !Task.isCancelled else { return }
        guard depth < 12, remainingEntries > 0, remainingComponents > 0 else {
            warn("Some nested components exceeded the scan limits.")
            return
        }
        let fd = open(directory.path, O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0, let stream = fdopendir(fd) else {
            if fd >= 0 { close(fd) }
            warn("Could not inspect \(directory.lastPathComponent).")
            return
        }
        defer { closedir(stream) }
        // Inspect sibling bundles before descending into framework and data trees.
        var helpers: [URL] = []
        var otherDirectories: [URL] = []
        while let entry = readdir(stream) {
            guard !Task.isCancelled else { return }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
            }
            guard name != ".", name != ".." else { continue }
            guard remainingEntries > 0, remainingComponents > 0 else {
                warn("Some nested components exceeded the scan limits.")
                return
            }
            remainingEntries -= 1
            let child = directory.appendingPathComponent(name)
            switch Int32(entry.pointee.d_type) {
            case DT_DIR:
                if ["app", "xpc", "appex"].contains(child.pathExtension.lowercased()) {
                    remainingComponents -= 1
                    do { inspect(child, info: try metadata(child), primary: false) }
                    catch { warn(error.localizedDescription) }
                    otherDirectories.append(child.appendingPathComponent("Contents"))
                } else if ["Helpers", "PlugIns", "XPCServices", "Library", "LoginItems", "LaunchServices"].contains(name) {
                    helpers.append(child)
                } else if !["Resources", "_CodeSignature", "_MASReceipt"].contains(name) {
                    otherDirectories.append(child)
                }
            case DT_REG where ["Helpers", "LaunchServices"].contains(directory.lastPathComponent)
                || directory.pathExtension == "framework" || directory.deletingLastPathComponent().lastPathComponent == "Versions":
                remainingComponents -= 1
                _ = inspectBinary(child, component: child)
            case DT_LNK where ["PlugIns", "Helpers", "Frameworks", "Library", "XPCServices"].contains(name)
                || ["app", "xpc", "appex"].contains(child.pathExtension):
                warn("Skipped a symbolic link to \(name).")
            default: break
            }
        }
        for child in helpers + otherDirectories {
            guard !Task.isCancelled else { return }
            walk(child, depth: depth + 1)
        }
    }

    private func inspectBinary(_ url: URL, component: URL) -> Bool {
        guard !Task.isCancelled else { return false }
        guard remainingBytes > 0 else {
            warn("The binary scan reached its size limit. Some components were skipped.")
            return false
        }
        guard let (handle, size) = try? file(url), size > 4,
              let header = try? handle.read(upToCount: 4), header.count == 4,
              [MH_MAGIC, MH_MAGIC_64, MH_CIGAM, MH_CIGAM_64, FAT_MAGIC, FAT_CIGAM, FAT_MAGIC_64, FAT_CIGAM_64]
                .contains(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }) else {
            warn("Could not inspect the executable in \(component.lastPathComponent).")
            return false
        }
        let count = min(remainingBytes, 12 * 1024 * 1024, size - 4)
        remainingBytes -= count
        if size - 4 > count { warn("Large executables were sampled. Some clues may be missing.") }
        do {
            // Framework paths are near the header and imported symbols near the end.
            let first = count / 2
            var bytes = try handle.read(upToCount: first) ?? Data()
            guard !Task.isCancelled else { return false }
            try handle.seek(toOffset: UInt64(size - (count - first)))
            if size - 4 > count { bytes.append(0) }
            bytes.append(try handle.read(upToCount: count - first) ?? Data())
            for (symbol, permission) in Self.symbols {
                guard !Task.isCancelled else { return false }
                if bytes.range(of: Data(symbol.utf8)) != nil {
                    record(permission, symbol, in: component)
                }
            }
            guard size <= 512 * 1024 * 1024 else {
                warn("Skipped signing information for an unusually large executable.")
                return false
            }
            return true
        } catch {
            warn("Cannot read \(url.lastPathComponent). Some clues may be missing.")
            return false
        }
    }
}

private extension Inspection {
    static let usage: [(String, Permission)] = [
        ("NSCameraUsageDescription", .camera), ("NSMicrophoneUsageDescription", .microphone),
        ("NSAudioCaptureUsageDescription", .systemAudio), ("NSScreenCaptureUsageDescription", .screen),
        ("NSAppleEventsUsageDescription", .automation), ("NSContactsUsageDescription", .contacts),
        ("NSCalendarsUsageDescription", .calendars), ("NSCalendarsFullAccessUsageDescription", .calendars),
        ("NSCalendarsWriteOnlyAccessUsageDescription", .calendars), ("NSRemindersUsageDescription", .reminders),
        ("NSRemindersFullAccessUsageDescription", .reminders), ("NSPhotoLibraryUsageDescription", .photos),
        ("NSPhotoLibraryAddUsageDescription", .photos), ("NSLocationUsageDescription", .location),
        ("NSLocationWhenInUseUsageDescription", .location), ("NSLocationAlwaysUsageDescription", .location),
        ("NSLocationAlwaysAndWhenInUseUsageDescription", .location), ("NSBluetoothAlwaysUsageDescription", .bluetooth),
        ("NSBluetoothPeripheralUsageDescription", .bluetooth), ("NSSpeechRecognitionUsageDescription", .speech),
        ("NSLocalNetworkUsageDescription", .localNetwork), ("NSDesktopFolderUsageDescription", .desktop),
        ("NSDocumentsFolderUsageDescription", .documents), ("NSDownloadsFolderUsageDescription", .downloads),
        ("NSNetworkVolumesUsageDescription", .networkVolumes), ("NSRemovableVolumesUsageDescription", .removableVolumes),
        ("NSAppleMusicUsageDescription", .music), ("NSFocusStatusUsageDescription", .focus),
        ("NSHomeKitUsageDescription", .home), ("NSMotionUsageDescription", .motion)
    ]

    static let entitlements: [(String, Permission)] = [
        ("com.apple.security.device.camera", .camera), ("com.apple.security.device.audio-input", .microphone),
        ("com.apple.security.device.microphone", .microphone), ("com.apple.security.automation.apple-events", .automation),
        ("com.apple.security.personal-information.addressbook", .contacts),
        ("com.apple.security.personal-information.calendars", .calendars),
        ("com.apple.security.personal-information.photos-library", .photos),
        ("com.apple.security.personal-information.location", .location),
        ("com.apple.security.device.bluetooth", .bluetooth), ("com.apple.developer.homekit", .home),
        ("com.apple.security.files.downloads.read-only", .downloads),
        ("com.apple.security.files.downloads.read-write", .downloads)
    ]

    static let symbols: [(String, Permission)] = [
        ("ScreenCaptureKit.framework/", .screen), ("CGPreflightScreenCaptureAccess", .screen),
        ("CGRequestScreenCaptureAccess", .screen), ("CGDisplayStreamCreate", .screen),
        ("AXIsProcessTrusted", .accessibility), ("AXUIElementCreate", .accessibility),
        ("CGPreflightListenEventAccess", .input), ("CGRequestListenEventAccess", .input),
        ("CGPreflightPostEventAccess", .control), ("CGRequestPostEventAccess", .control),
        ("AEDeterminePermissionToAutomateTarget", .automation), ("AudioHardwareCreateProcessTap", .systemAudio),
        ("SFSpeechRecognizer", .speech), ("CBCentralManager", .bluetooth)
    ]
}
