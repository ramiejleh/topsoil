import SwiftUI
import BurrowKit

/// The frame every page shares: what this does, its options, its buttons, then the content.
struct PageLayout<Controls: View, Content: View>: View {
    let about: String
    @ViewBuilder var controls: Controls
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text(about).foregroundStyle(.secondary).frame(maxWidth: 640, alignment: .leading)
                HStack(spacing: 10) { controls }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .layoutPriority(1)
            Divider()
            content.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
    }
}

/// Preview first, then the real command. The second button stays off until a preview of exactly
/// these options has been shown.
struct PreviewButtons: View {
    @Environment(AppModel.self) private var model
    let title: String
    let job: PreviewJob
    let args: [String]
    /// What the first button is called: "Scan" where Mole looks for things, "Check", or "Preview".
    var look = "Scan"
    let verb: String
    var confirm: String?
    var realArgs: [String]?
    /// Why the real command must wait, if it must.
    var blocked: String?
    @State private var asking = false

    private var current: Bool { job.ready && job.args == previewArgs }
    private var previewArgs: [String] { [args[0], "--dry-run"] + args.dropFirst() }

    var body: some View {
        if job.working {
            Button("Cancel") { job.reset() }
        } else {
            Button(current ? "\(look) Again" : look) { job.start(previewArgs) }
                .modifier(Prominent(on: !current))
        }
        Button(verb) { if confirm == nil { go() } else { asking = true } }
            .modifier(Prominent(on: current && blocked == nil))
            .disabled(!current || blocked != nil || model.run?.running == true)
            .help(current ? blocked ?? "" : "\(look) first to see what would change")
            .confirmationDialog("\(title)?", isPresented: $asking) {
                Button(verb, role: .destructive) { go() }
                Button("Cancel", role: .cancel) {}
            } message: { Text(confirm ?? "") }
    }

    private func go() { model.open(title, realArgs ?? args) }

    struct Prominent: ViewModifier {
        let on: Bool
        func body(content: Content) -> some View { if on { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(.bordered) } }
    }
}

struct PreviewResults: View {
    let job: PreviewJob
    var look = "Scan"
    var idle = "Shows what Mole would change. Nothing is touched until you say so."
    /// Whose a row is, for pages where that is known.
    var owner: ((DryRun.Section, DryRun.Row) -> Owner?)?
    var totals: [Owner: Int64] = [:]
    @State private var raw = false

    var body: some View {
        switch job.state {
        case .idle: ContentUnavailableView("No \(look.lowercased()) yet", systemImage: "magnifyingglass", description: Text(idle))
        case .working:
            VStack(spacing: 12) { ProgressView(); Text("Mole is looking. This can take a minute or two.").foregroundStyle(.secondary) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let why):
            ContentUnavailableView { Label("The \(look.lowercased()) failed", systemImage: "exclamationmark.triangle") } description: {
                ScrollView { Text(why.isEmpty ? "Mole gave no reason." : why).font(.callout.monospaced()).textSelection(.enabled) }.frame(maxHeight: 200)
            }
        case .done(let p):
            if p.sections.isEmpty {
                ContentUnavailableView("Nothing to do", systemImage: "checkmark", description: Text((p.notes + p.summary).joined(separator: "\n")))
            } else { results(p) }
        }
    }

    @ViewBuilder private func results(_ p: DryRun) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(p.summary.enumerated()), id: \.offset) { i, line in
                        Text(line).font(line.hasPrefix("Potential space") || line.hasPrefix("Would apply") || p.summary.count == 1 ? .title3.weight(.semibold) : .callout)
                    }
                }
                .textSelection(.enabled)
                Spacer()
                Picker("Show", selection: $raw) { Text("List").tag(false); Text("Mole's Text").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            if totals.values.contains(where: { $0 > 0 }) { OwnerBar(totals: totals).padding(.bottom, 8) }
            Divider()
            if raw {
                ScrollView([.vertical, .horizontal]) { Text(p.raw).font(.callout.monospaced()).textSelection(.enabled).padding(20).frame(maxWidth: .infinity, alignment: .leading) }
            } else { list(p) }
        }
    }

    /// Everything Mole would delete that is not plainly a cache. Clean stays locked until this is ticked.
    private var toCheck: some View {
        Section {
            ForEach(job.toCheck.prefix(40)) { c in
                HStack(alignment: .firstTextBaseline) {
                    Swatch(owner: c.owner)
                    VStack(alignment: .leading, spacing: 1) {
                        Text((c.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Text((c.path as NSString).abbreviatingWithTildeInPath).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                    Spacer()
                    Text(c.size).monospacedDigit()
                }
                .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.path)]) } }
            }
            if job.toCheck.count > 40 { Text("And \(job.toCheck.count - 40) more. Show Every File lists them all.").foregroundStyle(.secondary) }
            Toggle("I have looked at these. They can be deleted for good.", isOn: Binding(get: { job.checked }, set: { job.checked = $0 }))
        } header: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Look at these first, \(job.toCheck.count) \(job.toCheck.count == 1 ? "item" : "items")")
                Text("Mole would delete them too, but they are not plainly caches. To keep one, protect it with Show Every File.").fontWeight(.regular)
            }
        }
    }

    private func list(_ p: DryRun) -> some View {
        let empty = p.sections.filter { s in s.rows.allSatisfy { $0.name.hasPrefix("Nothing to") } }
        let full = p.sections.filter { s in !empty.contains { $0.id == s.id } }
        return List {
            if !job.toCheck.isEmpty { toCheck } else if !job.candidates.isEmpty {
                Label("Every file in this scan is a cache, a log or temporary. Apps make them again when they need them.", systemImage: "checkmark.shield")
            }
            ForEach(p.notes, id: \.self) { Label($0, systemImage: "info.circle").foregroundStyle(.secondary) }
            ForEach(full) { s in Section(s.title) { ForEach(s.rows) { PreviewRow(row: $0, owner: owner?(s, $0)) } } }
            if !empty.isEmpty { Text("Nothing to do in: \(empty.map(\.title).joined(separator: ", "))").foregroundStyle(.secondary) }
        }
    }
}

private struct PreviewRow: View {
    let row: DryRun.Row
    var owner: Owner?
    var body: some View {
        if row.children.isEmpty { line } else {
            DisclosureGroup { ForEach(Array(row.children.enumerated()), id: \.offset) { Text($1).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) } } label: { line }
        }
    }
    private var line: some View {
        HStack(alignment: .firstTextBaseline) {
            if let owner { Swatch(owner: owner) }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name).textSelection(.enabled)
                if !row.detail.isEmpty { Text(row.detail).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer()
            if row.kind == .review { Text("Kept").font(.callout).foregroundStyle(.secondary) }
            if row.kind == .unavailable { Text("Unavailable").font(.callout).foregroundStyle(.secondary) }
            if let s = row.size { Text(s).monospacedDigit().foregroundStyle(row.kind == .review ? .secondary : .primary) }
        }
        .padding(.vertical, 1)
    }
}

/// Installers, Intel code and Optimize: a preview and one command.
struct TaskPage: View {
    @Environment(AppModel.self) private var model
    let tool, about, verb: String
    var look = "Scan"
    var confirm: String?
    var body: some View {
        let job = model.job(tool)
        PageLayout(about: about) {
            PreviewButtons(title: model.page.rawValue, job: job, args: [tool], look: look, verb: verb, confirm: confirm)
        } content: { PreviewResults(job: job, look: look) }
        .id(tool)
    }
}

struct CleanPage: View {
    @Environment(AppModel.self) private var model
    @State private var volume: String?
    @State private var showFiles = false

    var body: some View {
        let job = model.job("clean")
        let args = ["clean"] + (volume.map { ["--external", $0] } ?? [])
        PageLayout(about: volume == nil
            ? "Deletes caches, logs, temporary files and leftovers of apps you already removed. This is permanent, and it empties the Trash unless you protect it."
            : "Deletes the hidden files macOS leaves on an external disk (.DS_Store, ._ files and .TemporaryItems). This is permanent.") {
            Picker("Clean", selection: $volume) {
                Text("This Mac").tag(String?.none)
                ForEach(volumes, id: \.self) { Text(($0 as NSString).lastPathComponent).tag(String?.some($0)) }
            }
            .fixedSize()
            PreviewButtons(title: volume == nil ? "Clean this Mac" : "Clean \((volume! as NSString).lastPathComponent)", job: job, args: args, verb: "Clean Now",
                           confirm: volume == nil
                               ? "Deleted files cannot be restored. Mole first asks about system caches, which this scan may not include: press Space to skip them, Return to sign in and clean them too, or Escape to cancel. If admin access is already active, it starts right away."
                               : "Deleted files cannot be restored. Mole starts right away.",
                           blocked: volume == nil && !job.toCheck.isEmpty && !job.checked ? "First look at the items at the top of the list, and tick the box below them" : nil)
            if job.ready, volume == nil { Button("Show Every File…") { showFiles = true } }
            if volume == nil {
                Button("Scan with System Caches") {
                    model.launch("Scan with system caches", "/bin/sh", ["-c", "sudo -v && exec \"$0\" clean --dry-run", Mole.path ?? "mo"])
                }
                .help("Asks for your admin password below, then scans everything. Changes nothing.")
            }
        } content: {
            PreviewResults(job: job, owner: volume == nil ? Self.owner : nil,
                           totals: job.candidates.reduce(into: [:]) { $0[$1.owner, default: 0] += $1.bytes ?? 0 })
        }
        .sheet(isPresented: $showFiles) { CandidateList() }
    }

    private static func owner(_ s: DryRun.Section, _ r: DryRun.Row) -> Owner? {
        guard r.kind == .change else { return nil }
        return r.name.hasPrefix("Trash") ? .you : s.title == "App leftovers" ? .apps : .caches
    }

    private var volumes: [String] {
        (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsInternalKey, .volumeIsReadOnlyKey], options: .skipHiddenVolumes) ?? [])
            .filter { $0.path.hasPrefix("/Volumes/") && (try? $0.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) != true }.map(\.path)
    }
}

/// Every path the last clean preview listed, each of which can be protected.
struct CandidateList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var all: [Candidate] = []
    @State private var search = ""
    @State private var kept: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(all.count) paths in the last scan").font(.headline)
                Spacer()
                TextField("Filter", text: $search, prompt: Text("Filter")).textFieldStyle(.roundedBorder).frame(width: 220)
            }
            .padding(16)
            List(all.filter { search.isEmpty || $0.path.localizedCaseInsensitiveContains(search) }) { c in
                HStack {
                    Swatch(owner: c.owner)
                    Text((c.path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).help(c.path)
                    Spacer()
                    Text(c.size).monospacedDigit().foregroundStyle(.secondary)
                    if kept.contains(c.path) { Text("Protected").foregroundStyle(.secondary) } else {
                        Button("Protect") { model.attempt { try ListFile.clean.add(c.path); kept.insert(c.path); model.job("clean").reset() } }
                            .disabled(!ListFile.clean.exists)
                    }
                }
            }
            HStack {
                if !ListFile.clean.exists { Text("To protect files here, first save Mole's defaults on the Protected page.").foregroundStyle(.secondary) }
                else if !kept.isEmpty { Text("Scan again to see the new list.").foregroundStyle(.secondary) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 760, height: 520)
        .task {
            all = Candidate.read((try? String(contentsOf: Candidate.file, encoding: .utf8)) ?? "")
            kept = Set((try? ListFile.clean.entries()) ?? [])
        }
    }
}

struct PurgePage: View {
    @Environment(AppModel.self) private var model
    @AppStorage("includeEmpty") private var includeEmpty = false
    @State private var folders: [String] = []

    var body: some View {
        let job = model.job("purge")
        PageLayout(about: "Deletes build output and downloaded dependencies (node_modules, build, target, Pods, venv) from old projects. Your own code is never touched. This is permanent, but the files can be rebuilt or downloaded again.") {
            PreviewButtons(title: "Project files", job: job, args: ["purge"] + (includeEmpty ? ["--include-empty"] : []), verb: "Choose Projects…")
            Toggle("Include empty folders", isOn: $includeEmpty)
        } content: {
            HStack(spacing: 0) {
                PreviewResults(job: job)
                Divider()
                PathListView(title: "Folders to scan", file: .purge, creating: true,
                             empty: "Mole scans its usual places, such as ~/Projects and ~/Developer. Once you add a folder, it scans only the folders listed here.") { job.reset() }
                    .frame(width: 280)
            }
        }
    }
}

/// An editable view of one of Mole's lists.
struct PathListView: View {
    @Environment(AppModel.self) private var model
    let title: String
    let file: ListFile
    var creating = false
    var canAdd = true
    let empty: String
    var changed: () -> Void = {}
    @State private var entries: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if canAdd { Button("Add…") { pick() }.disabled(!creating && !file.exists) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            if entries.isEmpty {
                Text(empty).foregroundStyle(.secondary).padding(.horizontal, 14)
                Spacer()
            } else {
                List(entries, id: \.self) { e in
                    HStack {
                        Text((e as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).help(e)
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") { model.attempt { try file.remove(e); changed() }; read() }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).help("Remove from this list")
                    }
                }
            }
        }
        .onAppear(perform: read)
        .onChange(of: model.changes) { read() }
    }

    private func read() { model.attempt { entries = try file.entries() } }
    private func pick() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = !creating
        p.allowsMultipleSelection = true
        p.showsHiddenFiles = !creating
        p.prompt = "Add"
        guard p.runModal() == .OK else { return }
        model.attempt { for u in p.urls { try file.add(u.path, creating: creating) }; changed() }
        read()
    }
}
