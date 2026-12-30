import Foundation
import XCTest
@testable import PreGrantCore

final class ScannerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @discardableResult
    private func bundle(_ path: String = "Example.app", extra: [String: Any] = [:],
                        binary: Data = Data("dummy".utf8)) throws -> URL {
        let app = root.appendingPathComponent(path)
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"),
                                                withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundleExecutable": "Tool", "CFBundleName": "Example",
                                   "CFBundleIdentifier": "us.zoom.xos", "CFBundleVersion": "42"]
        info.merge(extra) { _, new in new }
        try PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        try binary.write(to: contents.appendingPathComponent("MacOS/Tool"))
        return app
    }

    func testMetadataAndUsageDescriptionsNeverEstablishIdentity() throws {
        let app = try bundle("A copy.app", extra: [
            "CFBundleDisplayName": "A Copy", "CFBundleShortVersionString": "1.2",
            "NSCameraUsageDescription": "Capture video", "NSMicrophoneUsageDescription": "Record",
            "com.apple.developer.team-identifier": "BJ4HAAB9B3"
        ])
        let result = try Scanner.scan(app)
        XCTAssertEqual(result.url, app)
        XCTAssertEqual(result.name, "A Copy")
        XCTAssertEqual(result.version, "1.2")
        XCTAssertEqual(result.bundleID, "us.zoom.xos")
        XCTAssertNil(result.teamID)
        XCTAssertEqual(Set(result.evidence.keys), [.camera, .microphone])
        XCTAssertTrue(result.evidence[.camera]?.first?.contains("NSCameraUsageDescription") == true)
        XCTAssertFalse(result.warnings.isEmpty)
    }

    func testNestedComponentsAndStaticSymbols() throws {
        var bytes = Data([0xcf, 0xfa, 0xed, 0xfe])
        bytes.append(Data("\0_AXIsProcessTrustedWithOptions\0/System/Library/Frameworks/ScreenCaptureKit.framework/Versions/A/ScreenCaptureKit\0".utf8))
        let app = try bundle(binary: bytes)
        try bundle("Example.app/Contents/PlugIns/Share.appex", extra: ["NSContactsUsageDescription": "Share"])
        try bundle("Example.app/Contents/Frameworks/Agent.app", extra: ["NSAppleEventsUsageDescription": "Control"])
        let result = try Scanner.scan(app)
        XCTAssertEqual(Set(result.evidence.keys), [.accessibility, .screen, .contacts, .automation])
        XCTAssertTrue(result.evidence[.contacts]?.first?.contains("Share.appex") == true)
        XCTAssertTrue(result.evidence[.automation]?.first?.contains("Agent.app") == true)
    }

    func testRejectsInvalidBundleAndMetadata() throws {
        XCTAssertThrowsError(try Scanner.scan(root))
        let app = try bundle(extra: ["CFBundlePackageType": "FMWK"])
        XCTAssertThrowsError(try Scanner.scan(app))
        try Data("bad plist".utf8).write(to: app.appendingPathComponent("Contents/Info.plist"))
        XCTAssertThrowsError(try Scanner.scan(app)) { XCTAssertFalse($0.localizedDescription.isEmpty) }
    }

    func testSymlinksCannotSupplyMetadataOrNestedClues() throws {
        let app = try bundle()
        let other = try bundle("Other.app", extra: ["NSCameraUsageDescription": "Video"])
        let manager = FileManager.default
        try manager.createSymbolicLink(at: app.appendingPathComponent("Contents/PlugIns"),
                                       withDestinationURL: root)
        XCTAssertNil(try Scanner.scan(app).evidence[.camera])
        let info = app.appendingPathComponent("Contents/Info.plist")
        try manager.removeItem(at: info)
        try manager.createSymbolicLink(at: info, withDestinationURL: other.appendingPathComponent("Contents/Info.plist"))
        XCTAssertThrowsError(try Scanner.scan(app))
    }

    func testUnreadableHelperKeepsParentEvidence() throws {
        let app = try bundle(extra: ["NSAudioCaptureUsageDescription": "System sound"])
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/XPCServices/Broken.xpc"),
                                                withIntermediateDirectories: true)
        let result = try Scanner.scan(app)
        XCTAssertNotNil(result.evidence[.systemAudio])
        XCTAssertTrue(result.warnings.contains { $0.contains("Broken.xpc") })
    }

    func testRejectsExecutableTraversalAndOversizedMetadata() throws {
        let app = try bundle(extra: ["CFBundleExecutable": "../Tool"])
        XCTAssertThrowsError(try Scanner.scan(app))
        try Data(repeating: 0, count: 2_097_153).write(to: app.appendingPathComponent("Contents/Info.plist"))
        XCTAssertThrowsError(try Scanner.scan(app))
    }

    func testSkipsUnsupportedScriptWithoutRunningIt() throws {
        let marker = root.appendingPathComponent("executed")
        let app = try bundle(binary: Data("#!/bin/sh\ntouch '\(marker.path)'\n# CGRequestListenEventAccess".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0o755],
            ofItemAtPath: app.appendingPathComponent("Contents/MacOS/Tool").path)
        let result = try Scanner.scan(app)
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
        XCTAssertNil(result.evidence[.input])
        XCTAssertFalse(result.warnings.isEmpty)
    }

    func testCancellationStopsScan() async throws {
        let app = try bundle()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try Scanner.scan(app)
        }
        do {
            _ = try await task.value
            XCTFail("Cancelled scan returned an application")
        } catch is CancellationError { }
    }

    func testHelpersScannedBeforeLargeFrameworkDirectory() throws {
        let app = try bundle()
        let framework = app.appendingPathComponent("Contents/Frameworks/Many.framework")
        try FileManager.default.createDirectory(at: framework, withIntermediateDirectories: true)
        for index in 0..<70 {
            try Data("dummy".utf8).write(to: framework.appendingPathComponent("File-\(index)"))
        }
        try bundle("Example.app/Contents/XPCServices/Helper.xpc", extra: ["NSCameraUsageDescription": "Camera"])
        XCTAssertNotNil(try Scanner.scan(app).evidence[.camera])
    }
}
