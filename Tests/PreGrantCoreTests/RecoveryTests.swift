import XCTest
@testable import PreGrantCore

final class RecoveryTests: XCTestCase {
    private func app(_ id: String = "us.zoom.xos", _ team: String? = "BJ4HAAB9B3",
                     _ version: String = "7.3.0", at path: String = "/Applications/PreGrant Test Fixture.app") -> AppInfo {
        AppInfo(url: URL(fileURLWithPath: path), name: "Fixture", bundleID: id, version: version,
                teamID: team, evidence: [:], warnings: [])
    }

    func testOnlyKnownSignedAppsGetDeveloperLinks() {
        for (app, host) in [(app(), "zoom.us"), (app("com.obsproject.obs-studio", "2MMRE5MTB8"), "obsproject.com"),
                            (app("com.raycast.macos", "SY64MV22J9"), "www.raycast.com")] {
            let source = RecoverySource(app: app, hasReceipt: false)
            XCTAssertEqual(source.download?.host, host)
            XCTAssertEqual(source.download?.scheme, "https")
        }
        XCTAssertNil(RecoverySource(app: app("us.zoom.xos", nil), hasReceipt: false).download)
        XCTAssertNil(RecoverySource(app: app("us.zoom.xos", "OTHER"), hasReceipt: false).download)
        XCTAssertEqual(RecoverySource(app: app("org.example.Editor"), hasReceipt: true), .appStore)
    }

    func testToolIdentityAndVersionMustMatch() {
        let cleaner = ReviewTool.appCleaner
        let pear = ReviewTool.pearcleaner
        XCTAssertEqual(ReviewTool.enabled, [.appCleaner])
        XCTAssertTrue(cleaner.qualified(team: "X85ZX835W9", version: "3.7.0", build: "4485"))
        XCTAssertFalse(cleaner.qualified(team: nil, version: "3.7.0", build: "4485"))
        XCTAssertFalse(cleaner.qualified(team: "OTHER", version: "3.7.0", build: "4485"))
        XCTAssertFalse(cleaner.qualified(team: "X85ZX835W9", version: "3.7.0", build: "4486"))
        XCTAssertFalse(cleaner.qualified(team: "X85ZX835W9", version: "3.8", build: "4485"))
        XCTAssertFalse(pear.qualified(team: "BK8443AXLU", version: "5.4.3", build: "1"))
    }

    private func fixture() throws -> URL {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("Example.app")
        try fm.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: dir) }
        return url
    }

    func testManagedOrRestrictedCopyRequiresFinder() throws {
        let url = try fixture()
        let root = url.deletingLastPathComponent()
        let id = "org.example.fixture"
        func permitted(_ disabled: Bool = false) -> Bool {
            RecoveryTarget.removalPermitted(url, id: id, managedRoot: root.path, disabled: disabled)
        }
        XCTAssertTrue(permitted())
        XCTAssertFalse(permitted(true))
        for folder in [root, root.appendingPathComponent(NSUserName())] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let marker = folder.appendingPathComponent(id + ".plist")
            try Data().write(to: marker)
            XCTAssertFalse(permitted())
            try FileManager.default.removeItem(at: marker)
        }
        XCTAssertTrue(permitted())
        try FileManager.default.removeItem(at: url)
        XCTAssertFalse(permitted())
    }

    func testLockedFixtureRequiresFinder() throws {
        let url = try fixture()
        let manager = FileManager.default
        try manager.setAttributes([.immutable: true], ofItemAtPath: url.path)
        defer { try? manager.setAttributes([.immutable: false], ofItemAtPath: url.path) }
        XCTAssertFalse(RecoveryTarget.removalPermitted(url, id: "org.example.fixture",
            managedRoot: url.deletingLastPathComponent().path, disabled: false))
    }

    func testMissingAndReplacedEvenWithSameName() throws {
        let url = try fixture()
        let first = try XCTUnwrap(InstallationStamp(url))
        try Data("data".utf8).write(to: url.appendingPathComponent("Contents/Info.plist"))
        XCTAssertNotEqual(first, InstallationStamp(url))
        let before = try XCTUnwrap(InstallationStamp(url))
        try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent("Old.app"))
        XCTAssertNil(InstallationStamp(url))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        XCTAssertNotEqual(before, InstallationStamp(url))
    }

    func testFilesAndSymbolicLinksAreNeverInstallations() throws {
        let url = try fixture()
        let link = url.deletingLastPathComponent().appendingPathComponent("Alias.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        XCTAssertNil(InstallationStamp(link))
        let file = url.deletingLastPathComponent().appendingPathComponent("File.app")
        try Data().write(to: file)
        XCTAssertNil(InstallationStamp(file))
        XCTAssertNil(InstallationStamp(url.deletingLastPathComponent()))
    }

    func testProtectedAndUnverifiedTargetsAreFinderOnly() throws {
        let url = try fixture()
        let stamp = try XCTUnwrap(InstallationStamp(url))
        for target in [app("com.apple.TextEdit"), app("com.alimbaydoun.PreGrant"),
                       app("org.example.Unknown", nil), app(at: url.path),
                       app(at: "/System/Applications/System.app"), app(at: "/Applications/Outer.app/Inner.app")] {
            let selection = RecoveryTarget(app: target, stamp: stamp)
            XCTAssertFalse(selection.canRemove)
            XCTAssertThrowsError(try selection.validateRemoval(running: false, relatedFiles: false, copies: []))
        }
    }

    func testRunningAmbiguousAndStaleTargetsFailClosed() throws {
        let target = RecoveryTarget(app: app(), stamp: try XCTUnwrap(InstallationStamp(try fixture())))
        XCTAssertFalse(target.canRemove)
        XCTAssertThrowsError(try target.validateRemoval(running: true, relatedFiles: false, copies: [])) {
            XCTAssertEqual($0 as? RecoveryTarget.Failure, .running)
        }
        for copies in [[], [target.app.url, URL(fileURLWithPath: "/other/Example.app")]] {
            XCTAssertThrowsError(try target.validateRemoval(running: false, relatedFiles: true, copies: copies)) {
                XCTAssertEqual($0 as? RecoveryTarget.Failure, .duplicates)
            }
        }
        XCTAssertThrowsError(try target.validateRemoval(running: false, relatedFiles: false, copies: [])) {
            XCTAssertEqual($0 as? RecoveryTarget.Failure, .unavailable)
        }
    }
}
