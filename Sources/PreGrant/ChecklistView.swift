import AppKit
import SwiftUI
import PreGrantCore

struct ChecklistView: View {
    @ObservedObject var model: Coordinator
    let app: AppInfo
    @State private var showScan = false

    var body: some View {
        HStack(spacing: 0) {
            if !model.steps.isEmpty {
                VStack(spacing: 0) {
                    List(selection: Binding(get: { model.progress.current }, set: { model.select($0) })) {
                        group("Before launch", steps: model.steps.filter(\.beforeLaunch))
                        group("In the app", steps: model.steps.filter { !$0.beforeLaunch })
                    }
                    .listStyle(.sidebar)
                    .environment(\.defaultMinListRowHeight, 30)
                    Divider()
                    Button { model.select(nil) } label: {
                        HStack {
                            Label("Overview", systemImage: "list.bullet")
                            Spacer()
                            Text("\(model.progress.status.count) of \(model.steps.count) reviewed")
                                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.horizontal, 16).frame(height: 52)
                }.frame(width: 255).background(.bar)
                Divider()
            }
            if let item = model.step {
                Detail(model: model, app: app, item: item).id(item.id)
            } else {
                overview
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showScan.toggle() } label: {
                    Label("Scan details", systemImage: "info.circle")
                }.help("Scan details and limitations").popover(isPresented: $showScan) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(model.guide == nil ? "General checklist" : "Built-in guide").font(.headline)
                        Text(verbatim: app.displayPath).textSelection(.enabled)
                        Text(app.bundleID ?? "Unknown app ID").foregroundStyle(.secondary)
                        ForEach(app.warnings, id: \.self) { Text($0).font(.callout) }
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
                    }.frame(width: 300, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding()
                }
            }
        }
    }

    @ViewBuilder func group(_ title: String, steps: [Step]) -> some View {
        if !steps.isEmpty {
            Section(title) {
                ForEach(steps) { item in
                    let status = model.progress.status[item.id]
                    HStack(spacing: 7) {
                        Image(systemName: item.symbol).frame(width: 19).accessibilityHidden(true)
                        Text(item.title).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let status {
                            Image(systemName: status == .tested ? "checkmark.circle.fill" :
                                    (status == .skipped ? "minus.circle" : "questionmark.circle"))
                                .accessibilityLabel(status.rawValue).help(status.rawValue)
                        } else if !item.optional {
                            Text("Suggested").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tag(item.id)
                }
            }
        }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    AppBadge(url: app.url, size: 36)
                    Text(model.steps.isEmpty ? "No permission clues found" : model.displayName)
                        .font(.title2.bold()).lineLimit(2)
                }
                Text("Try the features you use before starting work. Some permissions only appear when the app asks.")
                    .foregroundStyle(.secondary)
                if !app.warnings.isEmpty {
                    Button("Review scan limits") { showScan = true }.buttonStyle(.link)
                }
                ForEach(model.steps) { item in
                    Divider()
                    HStack {
                        Button { model.select(item.id) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).fontWeight(.medium)
                                Text(model.progress.status[item.id]?.rawValue ?? item.purpose)
                                    .font(.callout).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if model.progress.status[item.id] == nil && item.beforeLaunch {
                            Button("Settings…") {
                                model.select(item.id)
                                model.showSettings(item)
                            }
                        } else {
                            Button("Review") { model.select(item.id) }
                        }
                    }
                }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Troubleshoot(model: model, app: app, item: nil)
                    Button("Privacy & Security") { model.openPrivacy() }
                    Spacer()
                    launchButton
                }.padding(.horizontal, 18).frame(height: 52)
            }.background(.bar)
        }
    }

    private var launchButton: some View {
        Button(model.launchTitle) { model.openApp() }
            .help(app.displayPath).disabled(model.opening)
    }
}

private struct Detail: View {
    @ObservedObject var model: Coordinator
    let app: AppInfo
    let item: Step

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        AppBadge(url: app.url, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(.title2.bold())
                            Text(model.progress.status[item.id]?.rawValue ??
                                 (item.guided ? (item.optional ? "Optional" : "Suggested") : "May request access"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Text(item.purpose).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.beforeLaunch ? "In System Settings" : "In \(model.displayName)").font(.headline)
                        Text(item.instructions).lineSpacing(2).textSelection(.enabled)
                        if item.beforeLaunch {
                            Text(item.settingsPath).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        } else {
                            Button { model.showSettings(item) } label: {
                                Text(item.settingsPath).multilineTextAlignment(.leading)
                            }.buttonStyle(.link).font(.callout).padding(.top, 3)
                        }
                    }
                    if let practice = item.practice {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Try it in \(model.displayName)").font(.headline)
                            Text(practice).lineSpacing(2).textSelection(.enabled)
                            Button(model.launchTitle) { model.openApp() }.disabled(model.opening)
                        }
                    }
                    if let notice = model.notice {
                        Text(notice).font(.callout)
                    }
                    if model.isRunning || item.beforeLaunch {
                        Text("Save your work before quitting if macOS asks you to reopen the app.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    DisclosureGroup("Why this appears") {
                        VStack(alignment: .leading, spacing: 6) {
                            if item.guided { Text("Included in the \(model.displayName) guide.") }
                            ForEach(item.evidence, id: \.self) { clue in
                                Text(clue).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            }
                            ForEach(app.warnings, id: \.self) { Text($0) }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                    }.font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
            Divider()
            HStack(spacing: 10) {
                Troubleshoot(model: model, app: app, item: item)
                Spacer()
                Button("Skip") { model.advance(.skipped) }
                Button("Mark Tested") { model.advance(.tested) }
                    .help("Mark as tested only after the feature works")
                Button(item.beforeLaunch ? "Open Settings" : model.launchTitle) {
                    if item.beforeLaunch { model.showSettings(item) } else { model.openApp() }
                }.keyboardShortcut(.defaultAction).disabled(model.opening)
            }.padding(.horizontal, 16).frame(height: 52)
        }
    }
}

private struct Troubleshoot: View {
    @ObservedObject var model: Coordinator
    let app: AppInfo
    let item: Step?

    var body: some View {
        Menu {
            if let item, item.beforeLaunch && item.practice == nil {
                Button(model.launchTitle) { model.openApp() }
            }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
            Button("Open Privacy & Security") { model.openPrivacy() }
            if let item, app.verification?.team != nil {
                Button("Reset \(item.title)…") { model.confirmReset(item) }
            }
            if model.canRecover {
                Divider()
                Button("Reinstall App…") { model.recover(.reinstall) }
                Button("Uninstall App…") { model.recover(.uninstall) }
            }
        } label: {
            Label("Troubleshoot", systemImage: "ellipsis.circle")
        }.labelStyle(.iconOnly).menuStyle(.borderlessButton).fixedSize().help("Troubleshoot")
    }
}

/// An untrusted bundle can supply clues, never instructions or a launch button.
struct ScanOnlyView: View {
    @ObservedObject var model: Coordinator
    let app: AppInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Scan only", systemImage: "info.circle").font(.headline)
                Text(model.scanFailure ?? "PreGrant couldn’t verify this copy in an Applications folder. Check its source before granting access.")
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(20)
            Divider()
            List(model.steps) { item in
                HStack(spacing: 12) {
                    Label(item.title, systemImage: item.symbol).frame(width: 200, alignment: .leading)
                    Text(item.purpose).foregroundStyle(.secondary)
                }.padding(.vertical, 5)
            }.overlay {
                if model.steps.isEmpty { Text("No permission clues found").foregroundStyle(.secondary) }
            }
            Divider()
            HStack {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
                if model.canRecover { Button("Reinstall Help…") { model.recover(.reinstall) } }
                Spacer()
                Button("Scan Again") { model.scan(app.url) }
            }.padding(16)
        }
    }
}
