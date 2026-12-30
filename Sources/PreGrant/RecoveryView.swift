import AppKit
import SwiftUI
import PreGrantCore

struct RecoverySession: Identifiable {
    enum Mode { case reinstall, uninstall }
    let id = UUID()
    let target: RecoveryTarget
    let mode: Mode
}

struct RecoveryView: View {
    @ObservedObject var model: Coordinator
    let session: RecoverySession

    private var target: RecoveryTarget { session.target }
    private var app: AppInfo { target.app }
    private var reinstall: Bool { session.mode == .reinstall }
    @State private var clean = false
    @State private var visitedSource = false
    @State private var confirmTrash = false
    @State private var checking = true
    @State private var busy = false
    @State private var tools: [ReviewTool: URL] = [:]
    @State private var companion: URL?
    @State private var missing = false
    @State private var replaced = false
    @State private var running = false
    @State private var multiple = false
    @State private var feedback: String?

    private var removal: Bool { (!reinstall || clean) && !missing && !replaced }
    private var source: RecoverySource { target.source }
    private var verifiedZoom: Bool { source == .zoom && target.canRemove }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                AppBadge(url: app.url, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(reinstall ? "Reinstall \(model.displayName)" : "Uninstall \(model.displayName)")
                        .font(.title2.bold()).lineLimit(2)
                    Text(app.url.path).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                }
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if missing {
                        Text("The app is no longer at this location.").font(.headline)
                        Text("Check the Trash before emptying it. Other files may still be on your Mac.")
                    } else if replaced {
                        Text("The app at this location changed.").font(.headline)
                        Text("Check the new copy before starting work. PreGrant won’t open it.")
                    } else if reinstall {
                        Picker("Reinstall", selection: $clean) {
                            Text("Standard").tag(false)
                            Text("Clean").tag(true)
                        }.labelsHidden().pickerStyle(.segmented)
                            .onChange(of: clean) { _, _ in feedback = nil }
                    }
                    if removal { removalActions }
                    if reinstall && (!replaced || missing) {
                        if removal { Divider() }
                        installActions
                    }
                    if let feedback {
                        Text(feedback).font(.callout).textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("Done") {
                    model.recovery = nil
                    if missing || replaced { model.home() }
                }.keyboardShortcut(.cancelAction)
                Spacer()
                if missing && !reinstall {
                    Button("Reinstall…") { model.recover(.reinstall) }
                } else if missing {
                    Button("Choose Installed App…") {
                        model.home()
                        DispatchQueue.main.async { model.chooseApp() }
                    }
                } else if reinstall || replaced {
                    Button("Check Permissions") { model.scan(app.url) }
                        .help("Scan the copy at the location shown above")
                        .keyboardShortcut(visitedSource || replaced ? .defaultAction : nil)
                } else {
                    Button("Reinstall…") { model.recover(.reinstall) }
                }
            }.padding(16)
        }
        .frame(width: 490, height: removal && reinstall ? 455 : 385)
        .disabled(busy)
        .interactiveDismissDisabled()
        .alert("Move \(model.displayName) to the Trash?", isPresented: $confirmTrash) {
            Button("Move to Trash", role: .destructive) { removeAppOnly() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only \(app.url.path) will move. PreGrant leaves preferences, other files and privacy decisions alone.")
        }
        .task {
            refresh()
            await findOptions()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                if NSApp.isActive { refresh() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    @ViewBuilder private var installActions: some View {
        Text(clean ? "Install a fresh copy after removal" : "Replace the app").font(.headline)
        if !clean && !missing {
            Text("Save your work and quit the app. Install the latest compatible version over the current copy to keep your settings where possible.")
        }
        if let url = source.download {
            if source == .appStore {
                Text("Open your account in the App Store to find previous purchases.")
            }
            Button(source == .appStore ? "Open App Store" : "Visit \(url.host ?? "Developer")") {
                if NSWorkspace.shared.open(url) { visitedSource = true }
                else { feedback = "Couldn’t open \(url.absoluteString)." }
            }.buttonStyle(.borderedProminent)
        } else {
            Text("Use the original installer or the developer’s official website. PreGrant couldn’t verify a download link for this app.")
            Link("Redownload a Mac App Store purchase", destination: URL(string: "https://support.apple.com/en-us/102417")!)
        }
        if !clean || missing {
            Text("After installing, return here to check permissions.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private var preferredTool: ReviewTool? {
        guard !multiple, !verifiedZoom, companion == nil else { return nil }
        return ReviewTool.allCases.first { tools[$0] != nil }
    }

    @ViewBuilder private var removalActions: some View {
        Text(reinstall ? "Review what to remove" : "Remove this copy").font(.headline)
        Text(warning)
        if checking {
            ProgressView("Checking uninstall options…").controlSize(.small)
        } else if !target.canRemove {
            Text("Use the developer’s uninstaller if available. Otherwise review this copy in Finder. PreGrant can’t safely remove it directly.")
            Button("Show App in Finder") { reveal(app.url) }
        } else {
            if verifiedZoom {
                Text("In Zoom, choose Zoom Workplace → Uninstall Zoom Workplace.")
            } else if companion != nil {
                Text("Use the matching uninstaller from the same developer.")
            } else if running {
                Text("Save your work and quit the app to continue.")
            } else if multiple {
                Text("Other copies may share data. Only the selected app will move.")
            } else if preferredTool == nil {
                Text("Moving the app alone leaves settings behind. Check the developer’s instructions for a full cleanup.")
            } else {
                Text("Confirm the app and related files in the cleaner before removal.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                if verifiedZoom {
                    Button(model.launchTitle) { model.openApp() }.disabled(model.opening)
                } else if let companion {
                    Button("Show Uninstaller in Finder") { reveal(companion) }
                } else if let tool = preferredTool, let url = tools[tool] {
                    reviewButton(tool, url)
                } else {
                    trashButton
                }
                Menu("Other Options") {
                    if !multiple {
                        ForEach(ReviewTool.allCases, id: \.self) { tool in
                            if let url = tools[tool], tool != preferredTool {
                                reviewButton(tool, url)
                            }
                        }
                    }
                    if verifiedZoom || companion != nil || preferredTool != nil { trashButton }
                    Button("Show App in Finder") { reveal(app.url) }
                }.fixedSize()
            }
        }
    }

    private var trashButton: some View {
        Button("Move App Only to Trash…", role: .destructive) { confirmTrash = true }
            .disabled(running)
    }

    private func reviewButton(_ tool: ReviewTool, _ url: URL) -> some View {
        Button("Review Files in \(tool.rawValue)…") { review(tool, at: url) }
            .disabled(running)
    }

    private var warning: String {
        switch source {
        case .zoom: return "Keep Zoom’s Keychain entries. Removing them can make encrypted mail and voicemail unreadable."
        case .obs: return "Back up both OBS profiles and scene collections before removing related files."
        case .raycast: return "Back up Raycast settings and snippets before removing related files."
        default: return "Back up any local data you want to keep. Removing related files can erase preferences and saved work."
        }
    }

    private func copies() -> [URL] {
        guard let id = app.bundleID else { return [] }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id)
    }

    private func refresh() {
        guard model.recovery?.id == session.id else { return }
        let stamp = InstallationStamp(app.url)
        if stamp == nil {
            missing = true
        } else {
            if missing || stamp != target.stamp { replaced = true }
            missing = false
        }
        running = model.isRunning
        if target.canRemove {
            multiple = Set(copies().map { $0.resolvingSymlinksInPath().path }) != [app.url.path]
        }
        if missing || replaced { feedback = nil }
    }

    private func findOptions() async {
        defer { checking = false }
        guard target.canRemove else { return }
        let candidate = target
        companion = await Task.detached { candidate.companion() }.value
        for tool in ReviewTool.allCases where tool.bundleID != app.bundleID {
            let urls = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: tool.bundleID)
            for url in urls where !Task.isCancelled {
                let parent = url.deletingLastPathComponent().path
                guard parent == "/Applications" || parent == NSHomeDirectory() + "/Applications" else { continue }
                if let info = await Task.detached(operation: { try? PreGrantCore.Scanner.scan(url) }).value,
                   tool.accepts(info) {
                    tools[tool] = url
                    break
                }
            }
        }
    }

    private func reveal(_ url: URL) {
        guard target.stamp == InstallationStamp(app.url) else { refresh(); return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func perform(related: Bool, action: @escaping @MainActor () async throws -> Void) {
        guard !busy, !model.opening else { return }
        busy = true
        feedback = nil
        let candidate = target
        let installed = copies()
        let active = model.isRunning
        Task { @MainActor in
            defer { busy = false; refresh() }
            do {
                try await Task.detached {
                    try candidate.validateRemoval(running: active, relatedFiles: related, copies: installed)
                }.value
                guard model.recovery?.id == session.id, !model.isRunning,
                      InstallationStamp(app.url) == target.stamp else { throw RecoveryTarget.Failure.changed }
                try await action()
            } catch { feedback = error.localizedDescription }
        }
    }

    private func review(_ tool: ReviewTool, at url: URL) {
        perform(related: true) {
            let current = try await Task.detached { try PreGrantCore.Scanner.scan(url) }.value
            guard tool.accepts(current), model.recovery?.id == session.id,
                  !model.isRunning, InstallationStamp(app.url) == target.stamp,
                  Set(copies().map { $0.resolvingSymlinksInPath().path }) == [app.url.path]
            else { throw RecoveryTarget.Failure.changed }
            let config = NSWorkspace.OpenConfiguration()
            config.allowsRunningApplicationSubstitution = false
            _ = try await NSWorkspace.shared.open([app.url], withApplicationAt: url, configuration: config)
            feedback = "Sent this copy to \(tool.rawValue) for review. Check the file list there."
        }
    }

    private func removeAppOnly() {
        perform(related: false) {
            try FileManager.default.trashItem(at: app.url, resultingItemURL: nil)
        }
    }
}
