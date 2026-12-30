import SwiftUI
import UniformTypeIdentifiers
import PreGrantCore

struct AppBadge: View {
    let url: URL
    let size: CGFloat
    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable().interpolation(.high).frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ContentView: View {
    @ObservedObject var model: Coordinator
    @State private var hovering = false
    @State private var showInfo = false

    var body: some View {
        Group {
            if model.loading {
                VStack(spacing: 14) {
                    ProgressView("Checking app files…")
                    Button("Cancel") { model.home() }.keyboardShortcut(.cancelAction)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let app = model.target, app.verification == nil {
                ScanOnlyView(model: model, app: app)
            } else if let app = model.target {
                ChecklistView(model: model, app: app)
            } else {
                Applications(model: model)
            }
        }
        .navigationTitle(model.target == nil ? "PreGrant" : model.displayName)
        .navigationSubtitle(model.target?.displayPath ?? "Check app permissions")
        .toolbar {
            if model.target != nil {
                ToolbarItem(placement: .navigation) {
                    Button { model.home() } label: {
                        Label("All Apps", systemImage: "chevron.backward")
                    }.keyboardShortcut("[").help("Back to apps")
                }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.chooseApp() } label: {
                    Label("Choose App…", systemImage: "folder")
                }.help("Choose an app (⌘O)")
                Button { showInfo.toggle() } label: {
                    Label("PreGrant Help", systemImage: "questionmark.circle")
                }.help("How PreGrant works").popover(isPresented: $showInfo) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Check an app before you start work").font(.headline)
                        Text("Select an app here or drop one anywhere in this window. In Finder, use Services → Check with PreGrant.")
                        Text("PreGrant looks for clues on your Mac. Only the app can request certain permissions. You decide what to allow in macOS.")
                        Text("Opening Settings leaves access unverified. Mark a feature tested after you try it. Save your work before restarting an app.")
                        Link("PreGrant on github.com", destination: WebDestination.project.url)
                    }.fixedSize(horizontal: false, vertical: true).frame(width: 295).padding()
                }
            }
        }
        .sheet(item: $model.recovery) { session in
            RecoveryView(model: model, session: session).id(session.id)
        }
        .disabled(model.resetting)
        .overlay {
            if model.resetting {
                ProgressView("Resetting permission…").padding().background(.regularMaterial)
            } else if hovering {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $hovering) { providers in
            guard providers.count == 1, let first = providers.first, !model.resetting, model.recovery == nil else {
                model.message = "Drop one Mac app at a time."
                return false
            }
            first.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                Task { @MainActor in
                    guard model.recovery == nil, let data, let url = URL(dataRepresentation:data,relativeTo:nil), url.isFileURL
                    else { model.message = "Drop an app from Finder or use Choose App."; return }
                    model.scan(url)
                }
            }
            return true
        }
        .alert("PreGrant", isPresented: Binding(get:{ model.message != nil }, set:{ if !$0 { model.message = nil }})) {
            Button("OK") { model.message = nil }
        } message: { Text(model.message ?? "") }
        .alert("Reset \(model.resetCandidate?.step.title ?? "permission") for \(model.target?.filename ?? "this app")?",
               isPresented: Binding(get:{ model.resetCandidate != nil }, set:{ if !$0 { model.resetCandidate = nil }}),
               presenting: model.resetCandidate) { item in
            Button("Reset",role:.destructive) { model.reset(item) }
            Button("Cancel",role:.cancel) {}
        } message: { _ in
            Text("\(model.target?.displayPath ?? "")\n\nmacOS will forget the previous choice for \(model.target?.bundleID ?? ""). Copies sharing that identifier may be affected. The app can ask again the next time it uses this feature.")
        }
    }
}

private struct InstalledApp: Identifiable {
    let id: URL
    let name: String

    // Search by product names too. Filenames never establish eligibility for a guide.
    var searchName: String {
        switch name {
        case "zoom.us": return "Zoom Workplace"
        case "OBS": return "OBS Studio"
        default: return name
        }
    }

    static func load() -> [InstalledApp] {
        let fm = FileManager.default
        let locations = [URL(fileURLWithPath: "/Applications"),
                         fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
                         URL(fileURLWithPath: "/System/Applications")]
        var apps: [InstalledApp] = []
        for directory in locations {
            guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                         options: [.skipsHiddenFiles]) else { continue }
            for url in files where url.pathExtension.lowercased() == "app" {
                guard url.lastPathComponent != "PreGrant.app" else { continue }
                apps.append(InstalledApp(id: url, name: url.deletingPathExtension().lastPathComponent))
            }
        }
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

private struct Applications: View {
    @ObservedObject var model: Coordinator
    @State private var apps: [InstalledApp]?
    @State private var highlighted: URL?

    var body: some View {
        let results = (apps ?? []).filter { model.filter.isEmpty || $0.name.localizedStandardContains(model.filter)
            || $0.searchName.localizedStandardContains(model.filter) }
        VStack(spacing: 0) {
            List(results) { app in
                Button { model.scan(app.id) } label: {
                    HStack(spacing: 10) {
                        AppBadge(url: app.id, size: 32)
                        Text(verbatim: DisplayText.plain(app.name)).fontWeight(.medium).lineLimit(1)
                        Spacer()
                        if app.id.deletingLastPathComponent().path != "/Applications" {
                            Text(app.id.deletingLastPathComponent().path.replacingOccurrences(
                                of: NSHomeDirectory(), with: "~")).lineLimit(1)
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                    }.padding(.horizontal, 8).padding(.vertical, 3)
                        .contentShape(Rectangle())
                        .background(.quaternary.opacity(highlighted == app.id ? 0.65 : 0),
                                    in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain).help("Check permissions for \(DisplayText.plain(app.id.path, limit: 1024))")
                .onHover { highlighted = $0 ? app.id : nil }
            }
            .listStyle(.inset)
            .overlay {
                if apps == nil {
                    ProgressView()
                } else if results.isEmpty {
                    ContentUnavailableView {
                        Label("No matching apps", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try another name or choose an app in Finder.")
                    } actions: {
                        Button("Choose App…") { model.chooseApp() }
                    }
                }
            }
            Divider()
            HStack {
                Text("Select or drop an app to check permissions without launching it.")
                Spacer()
                Text("\(results.count) \(results.count == 1 ? "app" : "apps")").monospacedDigit()
            }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 18).frame(height: 36)
        }
        .searchable(text: $model.filter, placement: .toolbar, prompt: "Search apps")
        .onSubmit(of: .search) {
            if let first = results.first { model.scan(first.id) }
        }
        .task { apps = await Task.detached { InstalledApp.load() }.value }
    }
}
