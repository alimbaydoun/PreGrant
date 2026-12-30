import XCTest
@testable import PreGrantCore

final class TrustTests: XCTestCase {
    func testKnownPublisherIdentityIsRequired() {
        XCTAssertTrue(VerifiedCopy.publisherMatches("us.zoom.xos", team: "BJ4HAAB9B3"))
        for id in ["us.zoom.xos", "com.obsproject.obs-studio", "COM.RAYCAST.MACOS",
                   "net.freemacsoft.AppCleaner", "com.alienator88.Pearcleaner",
                   "com.apple.Preview", "com.alimbaydoun.PreGrant"] {
            XCTAssertFalse(VerifiedCopy.publisherMatches(id, team: "OTHERTEAM1"))
        }
    }

    func testExactWebCatalog() {
        XCTAssertEqual(Set(WebDestination.allCases.map(\.rawValue)), [
            "https://zoom.us/download", "https://obsproject.com/download", "https://www.raycast.com/",
            "https://support.apple.com/en-us/102417", "https://github.com/alimbaydoun/PreGrant"
        ])
        for site in WebDestination.allCases {
            XCTAssertEqual(site.url.scheme, "https")
            XCTAssertEqual(site.url.absoluteString, site.rawValue)
            XCTAssertNil(site.url.user)
            XCTAssertNil(site.url.password)
            XCTAssertNil(site.url.port)
            XCTAssertNil(site.url.query)
            XCTAssertNil(site.url.fragment)
            XCTAssertNil(WebDestination(rawValue: site.rawValue + "?context=extra"))
        }
    }

    func testNoUnreviewedRoutes() throws {
        XCTAssertNil(SettingsDestination.pane("Other"))
        XCTAssertFalse(SettingsDestination.accepts(WebDestination.project.url))
        XCTAssertTrue(SettingsDestination.accepts(SettingsDestination.privacy))
        XCTAssertFalse(SettingsDestination.accepts(try XCTUnwrap(URL(string:
            SettingsDestination.privacy.absoluteString + "?Privacy_Camera&extra"))))
        let app = AppInfo(url: URL(fileURLWithPath: "/Example.app"), name: "Example", bundleID: nil,
                          version: "", teamID: nil,
                          evidence: Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, ["example"]) }),
                          warnings: [])
        for major in [15, 26, 27] {
            let list = Guides.checklist(for: app, os: .init(majorVersion: major, minorVersion: 3, patchVersion: 0))
            for step in list.steps {
                if let url = step.settingsURL { XCTAssertTrue(SettingsDestination.accepts(url)) }
                else { XCTAssertTrue([.control, .fullDisk, .localNetwork].contains(step.id)) }
            }
        }
    }

    func testFilenameAndEvidenceCannotChangeTextDirectionOrAddLines() {
        let plain = DisplayText.plain("Review\u{202E}\nApp\u{2069}")
        XCTAssertEqual(plain, "Review��App�")
        XCTAssertEqual(DisplayText.plain("ABCDEF", limit: 3), "ABC…")
        XCTAssertEqual(DisplayText.plain("Música 2"), "Música 2")
    }

    func testOnlyCanonicalInstalledCopiesQualify() {
        for path in ["/Users/Shared/Example.app", "/tmp/Example.app", "/Applications/Sub/Example.app",
                     "/Volumes/Installer/Example.app", "/Applications/Test\u{202E}.app",
                     "/Applications/Example.app/Contents/Helper.app"] {
            XCTAssertFalse(LocalInstallation.permitted(URL(fileURLWithPath: path)))
        }
        XCTAssertFalse(LocalInstallation.canonical(WebDestination.project.url))
    }

    func testApplePlatformVerificationAndRevalidation() throws {
        let url = SettingsDestination.application
        let app = try Scanner.scan(url)
        let identity = try XCTUnwrap(app.verification)
        XCTAssertNil(identity.team)
        XCTAssertEqual(identity.bundleID, "com.apple.systempreferences")
        XCTAssertTrue(identity.current)
        XCTAssertNoThrow(try identity.revalidate())
        XCTAssertFalse(ReviewTool.appCleaner.accepts(identity))
        XCTAssertFalse(RecoveryTarget(app: app, stamp: identity.stamp).canRemove)
    }

    func testSystemAppRecipientMustMatch() async throws {
        do {
            _ = try await VerifiedCopy.systemApp(SettingsDestination.application, id: "com.apple.AppStore")
            XCTFail("A different Apple app must not receive the request")
        } catch {
            XCTAssertEqual(error as? RecoveryTarget.Failure, .unavailable)
        }
    }

    func testNoIncomingURLRegistrationOrUnreviewedWebLiterals() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let plist = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
        let object = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        XCTAssertNil(object?["CFBundleURLTypes"])
        let services = try XCTUnwrap(object?["NSServices"] as? [[String: Any]])
        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services.first?["NSMessage"] as? String, "checkWithPreGrant")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root.appendingPathComponent("Sources"),
                                                                 includingPropertiesForKeys: nil))
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "Destinations.swift" {
            let code = try String(contentsOf: url, encoding: .utf8)
            for line in code.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                XCTAssertFalse(line.contains("://") || line.contains("x-apple.systempreferences:"), url.lastPathComponent)
            }
        }
    }
}
