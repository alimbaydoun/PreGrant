import AppKit
import XCTest
import PreGrantCore

final class GuideTests: XCTestCase {
    private func app(_ id: String = "us.zoom.xos", _ team: String? = "BJ4HAAB9B3",
                     _ version: String = "7.3.0 (93366)", evidence: [Permission: [String]] = [:]) -> AppInfo {
        AppInfo(url: URL(fileURLWithPath: "/Example.app"), name: "Zoom", bundleID: id,
                version: version, teamID: team, evidence: evidence, warnings: [])
    }

    private func os(_ major: Int, _ minor: Int = 0) -> OperatingSystemVersion {
        .init(majorVersion: major, minorVersion: minor, patchVersion: 0)
    }

    func testUnknownIdentityOrVersionUsesOnlyEvidence() {
        for candidate in [app("other", evidence: [.photos: ["reason"]]),
                          app("us.zoom.xos", nil), app("us.zoom.xos", "other"),
                          app("us.zoom.xos", "BJ4HAAB9B3", ""),
                          app("us.zoom.xos", "BJ4HAAB9B3", "7.3.1-beta"),
                          app("us.zoom.xos", "BJ4HAAB9B3", "7.30.0"),
                          app("us.zoom.xos", "BJ4HAAB9B3", "8.0.0")] {
            let list = Guides.checklist(for: candidate)
            XCTAssertNil(list.guideName)
            XCTAssertEqual(Set(list.steps.map(\.id)), Set(candidate.evidence.keys))
            XCTAssertTrue(list.steps.allSatisfy { $0.optional && !$0.guided })
        }
    }

    func testZoomMergesEvidenceWithoutPromotingOtherFeatures() throws {
        let list = Guides.checklist(for: app(evidence: [.camera: ["A", "B"], .contacts: ["C"]]))
        XCTAssertNotNil(list.guideName)
        XCTAssertEqual(list.steps.count, Set(list.steps.map(\.id)).count)
        let camera = try XCTUnwrap(list.steps.first { $0.id == .camera })
        XCTAssertEqual(camera.evidence, ["A", "B"])
        XCTAssertTrue(camera.instructions.contains("Sign in"))
        XCTAssertTrue(camera.instructions.contains("Video & effects"))
        XCTAssertFalse(camera.beforeLaunch)
        let mic = try XCTUnwrap(list.steps.first { $0.id == .microphone })
        XCTAssertTrue(mic.instructions.contains("Test microphone"))
        XCTAssertTrue(mic.guided)
        XCTAssertFalse(mic.beforeLaunch)
        let other = try XCTUnwrap(list.steps.first { $0.id == .contacts })
        XCTAssertFalse(other.guided)
        XCTAssertTrue(other.optional)
        XCTAssertEqual(other.evidence, ["C"])
    }

    func testOBSUsesPermissionsReviewAndKeepsShortcutsOptional() throws {
        let obs = app("com.obsproject.obs-studio", "2MMRE5MTB8", "32.2.2")
        let list = Guides.checklist(for: obs, os: os(15))
        XCTAssertEqual(Set(list.steps.filter(\.guided).map(\.id)), [.camera, .microphone, .screen, .accessibility])
        XCTAssertTrue(list.steps.first { $0.id == .accessibility }?.optional == true)
        XCTAssertTrue(list.steps.first { $0.id == .camera }?.instructions.contains("Review App Permissions") == true)
    }

    func testRaycastChangesWithSystemVersion() throws {
        let raycast = app("com.raycast.macos", "SY64MV22J9", "2.18.1.0")
        for (system, name) in [(os(15), "Accessibility"), (os(26), "Accessibility"),
                               (os(27), "Device Control and Data Access"), (os(27, 2), "Device Control and Data Access"),
                               (os(27, 3), "System & App Protection Override")] {
            let list = Guides.checklist(for: raycast, os: system)
            let step = try XCTUnwrap(list.steps.first { $0.guided })
            XCTAssertEqual(step.id, system.majorVersion < 27 ? .accessibility : .control)
            XCTAssertTrue(step.settingsPath.hasSuffix(name))
            XCTAssertTrue(step.optional)
            XCTAssertTrue(step.beforeLaunch)
            if system.minorVersion == 3 {
                XCTAssertTrue(step.instructions.contains("Recently Requested"))
                XCTAssertTrue(step.instructions.contains("Choose Apps"))
            }
        }
    }

    func testGuidedControlRetainsBothCluesWithoutDuplicateSteps() throws {
        let raycast = app("com.raycast.macos", "SY64MV22J9", "2.18.1.0",
                          evidence: [.accessibility: ["AX"], .control: ["post"], .input: ["listen"]])
        for system in [os(26), os(27, 3)] {
            let list = Guides.checklist(for: raycast, os: system)
            XCTAssertEqual(list.steps.count, 2)
            let control = try XCTUnwrap(list.steps.first { $0.guided })
            XCTAssertEqual(Set(control.evidence), ["AX", "post"])
            XCTAssertEqual(list.steps.first { $0.id == .input }?.evidence, ["listen"])
        }
    }

    func testGeneralStepsHaveSafeSettingsAndUsefulCopy() throws {
        for permission in Permission.allCases {
            let list = Guides.checklist(for: app("unknown", evidence: [permission: ["hint"]]), os: os(27, 3))
            let step = try XCTUnwrap(list.steps.first)
            XCTAssertFalse(step.purpose.isEmpty)
            XCTAssertFalse(step.instructions.isEmpty)
            XCTAssertNotNil(NSImage(systemSymbolName: step.symbol, accessibilityDescription: nil), step.symbol)
            XCTAssertTrue(step.settingsPath.hasPrefix("System Settings → Privacy & Security → "))
            if let url = step.settingsURL {
                XCTAssertEqual(url.scheme, "x-apple.systempreferences")
                XCTAssertFalse(url.absoluteString.contains("Privacy_AllFiles"))
            }
            if permission == .fullDisk {
                XCTAssertNil(step.settingsURL)
                XCTAssertTrue(step.instructions.contains("Choose Folder"))
            }
        }
    }
}
