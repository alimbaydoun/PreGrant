import XCTest
@testable import PreGrantCore

final class PreparationTests: XCTestCase {
    private let url = URL(fileURLWithPath: "/Applications/Example.app")
    private func app(_ id: String? = "com.example.App", team: String? = "TEAM") -> AppInfo {
        AppInfo(url: url, name: "Example", bundleID: id, version: "1", teamID: team,
                evidence: [.camera:["Usage"], .microphone:["Usage"]], warnings: [])
    }

    func testResetIsNarrow() throws {
        let request = try ResetRequest(app: app(), permission: .microphone, matches: [url])
        XCTAssertEqual(request.arguments, ["reset", "Microphone", "com.example.App"])
        XCTAssertThrowsError(try ResetRequest(app: app(), permission: .automation, matches: [url]))
        XCTAssertThrowsError(try ResetRequest(app: app(), permission: .control, matches: [url]))
        XCTAssertThrowsError(try ResetRequest(app: app(), permission: .camera, matches: [url, URL(fileURLWithPath: "/other.app")]))
        XCTAssertThrowsError(try ResetRequest(app: app(), permission: .camera, matches: []))
        XCTAssertThrowsError(try ResetRequest(app: app(), permission: .camera, matches: [URL(fileURLWithPath: "/Other.app")]))
    }

    func testRejectsUntrustedTargets() {
        for id: String? in [nil, "", "All", "-all.test", "a.b c", "org..app", "test.app\n"] {
            XCTAssertThrowsError(try ResetRequest(app: app(id), permission: .camera, matches: [url]))
        }
        XCTAssertThrowsError(try ResetRequest(app: app(team: nil), permission: .camera, matches: [url]))
    }

    func testProgressKeepsUnverifiedSeparate() {
        var plan = Preparation(order: [.screen, .microphone, .camera], optional: [.microphone])
        XCTAssertEqual(plan.current, .screen)
        plan.advance(.opened)
        XCTAssertEqual(plan.current, .camera)
        XCTAssertEqual(plan.status[.screen], .opened)
        plan.advance(.skipped)
        XCTAssertNil(plan.current)
        XCTAssertNil(plan.status[.microphone])
        plan.current = .microphone
        plan.advance(.tested)
        XCTAssertEqual(plan.status[.microphone], .tested)
        XCTAssertNil(plan.current)
    }
    func testOptionalOnlyNeedsExplicitChoice() {
        let plan = Preparation(order: [.fullDisk], optional: [.fullDisk])
        XCTAssertNil(plan.current)
        XCTAssertNil(Preparation(steps: Guides.checklist(for: app()).steps).current)
    }

    func testPreviewSharingThenAdvanceThroughMeetingChecks() {
        let zoom = AppInfo(url: url, name: "Zoom", bundleID: "us.zoom.xos", version: "7.3.0",
                           teamID: "BJ4HAAB9B3", evidence: [.automation: ["event"]], warnings: [])
        var plan = Preparation(steps: Guides.checklist(for: zoom).steps)
        XCTAssertEqual(plan.current, .screen)
        XCTAssertTrue(plan.status.isEmpty)
        plan.advance(.skipped)
        XCTAssertEqual(plan.current, .camera)
        plan.advance(.tested)
        XCTAssertEqual(plan.current, .microphone)
        plan.advance(.tested)
        XCTAssertNil(plan.current)
        XCTAssertNil(plan.status[.automation])
        plan.clear(.camera)
        XCTAssertNil(plan.status[.camera])
        XCTAssertEqual(plan.current, .camera)
        XCTAssertEqual(plan.status[.microphone], .tested)
    }

    func testSelectionCheckDetectsChangedApp() {
        XCTAssertTrue(app().matchesSelection(app()))
        XCTAssertFalse(app().matchesSelection(app(team: nil)))
        XCTAssertFalse(app().matchesSelection(app("com.example.Other")))
        let updated = AppInfo(url: url, name: "Example", bundleID: "com.example.App", version: "2",
                              teamID: "TEAM", evidence: [:], warnings: [])
        XCTAssertFalse(updated.matchesSelection(app()))
    }
}
