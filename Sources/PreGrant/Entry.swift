import AppKit
import PreGrantCore
import SwiftUI
import UniformTypeIdentifiers

@main
struct PreGrantApp: App {
    @NSApplicationDelegateAdaptor(Coordinator.self) var coordinator

    #if PREGRANT_UPDATES
    @StateObject private var updates = Updates()
    #endif

    var body: some Scene {
        Window("PreGrant", id: "main") {
            ContentView(model: coordinator)
                .frame(minWidth: 715, minHeight: 465)
                #if PREGRANT_UPDATES
                .onAppear { updates.start() }
                #endif
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 785, height: 525)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Choose App…") { coordinator.chooseApp() }
                    .keyboardShortcut("o").disabled(coordinator.resetting)
            }
            #if PREGRANT_UPDATES
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updates.check() }
                    .disabled(!updates.available || coordinator.resetting || coordinator.recovery != nil)
                Toggle("Check Automatically", isOn: $updates.automatic)
            }
            #endif
            CommandGroup(replacing: .help) {
                Link("PreGrant on github.com", destination: WebDestination.project.url)
            }
        }
    }
}

@MainActor
final class Coordinator: NSObject, NSApplicationDelegate, ObservableObject {
    @Published private(set) var target: AppInfo?
    @Published private(set) var steps: [Step] = []
    @Published private(set) var guide: String?
    @Published private(set) var loading = false
    @Published private(set) var resetting = false
    @Published var progress = Preparation(order: [], optional: [])
    @Published var message: String?
    struct PendingReset {
        let step: Step
        let token: UUID
    }
    @Published var resetCandidate: PendingReset?
    @Published private(set) var opening = false
    @Published var filter = ""
    var displayName: String {
        guard let target else { return "App" }
        return guide ?? (target.verification == nil ? target.filename : target.name)
    }
    var launchTitle: String {
        if opening { return "Checking…" }
        let name = guide == "Zoom Workplace" ? "Zoom" : displayName
        return (isRunning ? "Show " : "Open ") + (name.count > 18 ? "App" : name)
    }
    @Published var notice: String?
    @Published var recovery: RecoverySession?
    @Published private(set) var scanFailure: String?
    private var stamp: InstallationStamp?

    var canRecover: Bool {
        guard let target, stamp != nil, !opening, !resetting else { return false }
        let path = target.url.resolvingSymlinksInPath().path
        return !path.hasPrefix("/System/") && path != Bundle.main.bundleURL.path
    }

    func recover(_ mode: RecoverySession.Mode) {
        guard canRecover, let target, let stamp else { return }
        if mode == .uninstall && target.verification?.team == nil { return }
        visiting = nil
        recovery = RecoverySession(target: RecoveryTarget(app: target, stamp: stamp), mode: mode)
    }

    var step: Step? { steps.first { $0.id == progress.current } }
    var isRunning: Bool {
        guard let target else { return false }
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL?.resolvingSymlinksInPath().path == target.url.resolvingSymlinksInPath().path
        }
    }

    private var scanTask: Task<Void, Never>?
    private var token = UUID()
    private var visiting: Permission?
    private var leftWindow = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !resetting }

    @objc func checkWithPreGrant(_ pasteboard: NSPasteboard, userData: String?,
                                  error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self],
              options: [.urlReadingFileURLsOnly: true]) as? [URL], urls.count == 1, let url = urls.first,
              url.pathExtension.lowercased() == "app", !resetting, recovery == nil else {
            error.pointee = "Select one Mac app and finish any open recovery or reset first."
            return
        }
        scan(url)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }

    func chooseApp() {
        guard recovery == nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Check Permissions"
        if panel.runModal() == .OK, let url = panel.url { scan(url) }
    }

    func home() {
        guard !resetting else { return }
        recovery = nil
        scanFailure = nil
        stamp = nil
        token = UUID()
        scanTask?.cancel()
        target = nil
        loading = false
        steps = []
        guide = nil
        progress = Preparation(order: [], optional: [])
        visiting = nil
        resetCandidate = nil
        opening = false
        notice = nil
        message = nil
    }

    func scan(_ url: URL) {
        guard !resetting else { return }
        home()
        let original = InstallationStamp(url)
        loading = true
        scanTask = Task {
            let worker = Task.detached(priority: .userInitiated) {
                Result { try PreGrantCore.Scanner.scan(url) }
            }
            let result = await withTaskCancellationHandler(operation: { await worker.value },
                                                          onCancel: { worker.cancel() })
            guard !Task.isCancelled else { return }
            loading = false
            guard original == InstallationStamp(url) else {
                message = "The app changed during the scan. Select it again."
                return
            }
            stamp = original
            switch result {
            case .failure(let error):
                guard original != nil else { message = error.localizedDescription; return }
                scanFailure = DisplayText.plain(error.localizedDescription)
                target = AppInfo(url: url, name: url.deletingPathExtension().lastPathComponent,
                                 bundleID: nil, version: "", teamID: nil, evidence: [:],
                                 warnings: [error.localizedDescription])
            case .success(let app):
                let list = Guides.checklist(for: app)
                target = app
                guide = list.guideName
                steps = list.steps
                progress = Preparation(steps: steps)
            }
        }
    }

    func select(_ permission: Permission?) {
        notice = nil
        visiting = nil
        progress.current = permission
    }
    func advance(_ status: Preparation.Status) {
        visiting = nil
        notice = nil
        progress.advance(status)
    }

    func applicationDidResignActive(_ notification: Notification) {
        if visiting != nil { leftWindow = true }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard leftWindow, let visiting, progress.current == visiting else { return }
        leftWindow = false
        advance(.opened)
    }

    func showSettings(_ item: Step) {
        visiting = item.id
        // A click can arrive through accessibility while another app is already active.
        leftWindow = !NSApp.isActive
        openSettings(item.settingsURL ?? SettingsDestination.privacy)
    }

    func openPrivacy() {
        visiting = nil
        openSettings(SettingsDestination.privacy)
    }

    private func openSettings(_ url: URL) {
        guard target?.verification != nil, SettingsDestination.accepts(url), !opening else { return }
        let original = token
        opening = true
        Task {
            defer { if token == original { opening = false } }
            do {
                let settings = try await VerifiedCopy.systemApp(SettingsDestination.application,
                                                                 id: "com.apple.systempreferences")
                guard original == token else { return }
                guard settings.current, target?.verification?.current == true else {
                    visiting = nil
                    message = "The selected copy changed. Scan the app again first."
                    return
                }
                let config = NSWorkspace.OpenConfiguration()
                config.allowsRunningApplicationSubstitution = false
                _ = try await NSWorkspace.shared.open([url], withApplicationAt: settings.url, configuration: config)
            } catch {
                guard original == token else { return }
                visiting = nil
                message = "Open System Settings → Privacy & Security and follow the path shown."
            }
        }
    }

    func openApp() {
        guard let app = target, let proof = app.verification, stamp == proof.stamp, !opening, !resetting else { return }
        let original = token
        let selected = progress.current
        let sheet = recovery?.id
        visiting = nil
        opening = true
        Task {
            defer { if original == token { opening = false } }
            do {
                try await Task.detached { try proof.revalidate() }.value
                guard original == token, selected == progress.current, recovery?.id == sheet else { return }
                guard proof.current else { throw RecoveryTarget.Failure.changed }
                let config = NSWorkspace.OpenConfiguration()
                config.allowsRunningApplicationSubstitution = false
                config.activates = true
                _ = try await NSWorkspace.shared.openApplication(at: app.url, configuration: config)
                guard original == token, selected == progress.current else { return }
                notice = "Try the feature before marking it tested."
            } catch {
                guard original == token else { return }
                recovery = nil
                message = "Couldn’t verify or open this copy. Check the app again or use Finder."
            }
        }
    }

    private func request(_ app: AppInfo, _ step: Step) throws -> ResetRequest {
        guard let proof = app.verification, proof.team != nil, proof.current, stamp == proof.stamp
        else { throw ResetRequest.Failure.uncertain }
        let copies = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: app.bundleID ?? "")
        return try ResetRequest(app: app, permission: step.id, matches: copies)
    }

    func confirmReset(_ step: Step) {
        guard let target, !opening, !resetting else { return }
        do {
            _ = try request(target, step)
            resetCandidate = PendingReset(step: step, token: token)
        } catch { message = error.localizedDescription }
    }

    func reset(_ candidate: PendingReset) {
        guard candidate.token == token, !opening else { return }
        let item = candidate.step
        guard let target, let proof = target.verification, item.id == progress.current, !resetting else { return }
        resetting = true
        visiting = nil
        Task {
            defer { resetting = false }
            do {
                try await Task.detached { try proof.revalidate() }.value
                let args = try request(target, item).arguments
                let ok = try await Task.detached {
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                    proc.arguments = args
                    guard proof.current else { throw ResetRequest.Failure.uncertain }
                    try proc.run()
                    proc.waitUntilExit()
                    return proc.terminationReason == .exit && proc.terminationStatus == 0
                }.value
                if ok {
                    progress.clear(item.id)
                    notice = "Reset request completed. Try the feature again to request access."
                } else {
                    message = "macOS couldn’t reset this permission. Review it in System Settings."
                }
            } catch { message = error.localizedDescription }
        }
    }
}
