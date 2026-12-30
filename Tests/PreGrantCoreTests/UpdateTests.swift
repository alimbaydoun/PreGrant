import XCTest
@testable import PreGrantCore

final class UpdateTests: XCTestCase {
    func testClosedReleaseLocations() {
        let root = "https://github.com/alimbaydoun/PreGrant/releases"
        let dmg = root + "/download/v1.0/PreGrant-1.0.dmg"
        XCTAssertEqual(UpdateDestination.feed, root + "/latest/download/appcast.xml")
        XCTAssertTrue(UpdateDestination.accepts(URL(string: dmg), version: "1.0"))
        XCTAssertTrue(UpdateDestination.accepts(URL(string: dmg.replacingOccurrences(of: "1.0", with: "1.0.3")), version: "1.0.3"))
        for bad in [dmg + "?target=x", dmg + "#anchor", dmg + ".zip",
                    dmg.replacingOccurrences(of: "github.com", with: "github.com.example.org"),
                    dmg.replacingOccurrences(of: "https:", with: "http:"),
                    dmg.replacingOccurrences(of: "/v1.0/", with: "/v2.0/")] {
            XCTAssertFalse(UpdateDestination.accepts(URL(string: bad), version: "1.0"))
        }
        XCTAssertFalse(UpdateDestination.accepts(URL(string: dmg), version: "1.2"))
        XCTAssertFalse(UpdateDestination.accepts(nil, version: "1.0"))
        XCTAssertFalse(UpdateDestination.accepts(nil, version: "../1.0"))
    }

    func testSignedFeedAndManualInstallPolicy() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["SUFeedURL"] as? String, UpdateDestination.feed)
        XCTAssertEqual(plist["SUPublicEDKey"] as? String, "Z/B8jPAYsvTHOBKgxTTrFP+r1xytVA6E1/EC45qNkec=")
        for key in ["SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed", "SURequireFeedBundleIdentifier"] {
            XCTAssertEqual(plist[key] as? Bool, true, key)
        }
        for key in ["SUAllowsAutomaticUpdates", "SUAllowsKeyRotationBeforeExtraction", "SUEnableSystemProfiling", "SUShowReleaseNotes"] {
            XCTAssertEqual(plist[key] as? Bool, false, key)
        }
    }
}
