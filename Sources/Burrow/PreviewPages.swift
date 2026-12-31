import SwiftUI
import BurrowKit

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
        func body(content: Content) -> some View { content.buttonStyle(Pill(main: on)) }
    }
}

struct PreviewResults: View {
    let job: PreviewJob
    var look = "Scan"
    var idle = "Nothing is touched until you say so."
    /// Long results start as one line per group.
    var folded = false
    /// Whose a row is, for pages where that is known.
    var owner: ((DryRun.Section, DryRun.Row) -> Owner?)?
    var totals: [Owner: Int64] = [:]
    var showFiles: (() -> Void)?
    @State private var raw = false
    @State private var flipped: Set<Int> = []

    var body: some View {
        switch job.state {
        case .idle: Message(look == "Scan" ? "Not scanned yet" : look == "Check" ? "Not checked yet" : "Nothing picked yet", idle)
        case .working:
            Digging(title: job.soFar > 0 ? "\(Size.text(job.soFar)) so far" : "Mole is looking", text: job.step.map { "Looking in \($0)" } ?? "This can take a minute or two.", value: job.progress)
        case .failed(let why):
            Message(title: "The \(look.lowercased()) failed", text: "") {
                ScrollView { Text(why.isEmpty ? "Mole gave no reason." : why).font(.callout.monospaced()).textSelection(.enabled) }.frame(maxHeight: 200)
            }
        case .done(let p):
            if p.sections.isEmpty { Message("Nothing to do", (p.notes + p.summary).joined(separator: "\n")) } else { results(p) }
        }
    }

    @ViewBuilder private func results(_ p: DryRun) -> some View {
        // Uninstall marks its rows as found, not as changes, so there the owners' total counts.
        let space = p.space > 0 ? p.space : totals.values.reduce(0, +)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if space > 0 {
                    Text(Size.text(space)).font(.wide(28)).lineLimit(1).fixedSize()
                    Text("can go").font(.wide(16, .medium)).foregroundStyle(Color.inkSoft).lineLimit(1)
                } else { Text(p.summary.first { $0.hasPrefix("Would apply") }?.replacingOccurrences(of: "Would apply", with: "Would do") ?? "Nothing to clear").font(.wide(22)) }
                Spacer()
                if let showFiles { Button("Every File…", action: showFiles) }
                Choice(value: $raw, options: [("List", false), ("Mole's text", true)]).help("Mole's text is exactly what Mole printed")
            }
            .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 10)
            if totals.values.contains(where: { $0 > 0 }) { OwnerBar(totals: totals).padding(.bottom, 8) }
            if raw {
                ScrollView([.vertical, .horizontal]) { Text(p.raw).font(.callout.monospaced()).textSelection(.enabled).padding(28).frame(maxWidth: .infinity, alignment: .leading) }
            } else { list(p) }
        }
    }

    /// Everything Mole would delete that is not plainly a cache. Clean stays locked until this is ticked.
    private var toCheck: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Look at \(job.toCheck.count == 1 ? "this one" : "these \(job.toCheck.count)") first").font(.wide(16, .semibold))
            Text("Mole would delete them too, but they are not plainly caches. To keep one, protect it under Every File.").foregroundStyle(Color.inkSoft)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(job.toCheck) { c in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Swatch(owner: c.owner)
                            VStack(alignment: .leading, spacing: 1) {
                                Text((c.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Text((c.path as NSString).abbreviatingWithTildeInPath).font(.callout).foregroundStyle(Color.inkSoft).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                            }
                            Spacer()
                            Text(Size.text(c.size)).monospacedDigit()
                        }
                        .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.path)]) } }
                    }
                }
            }
            .frame(height: min(CGFloat(job.toCheck.count) * 42, 126))
            Toggle("I have looked at these. They can be deleted for good.", isOn: Binding(get: { job.checked }, set: { job.checked = $0 })).toggleStyle(.checkbox).fontWeight(.medium)
        }
        .padding(18).background(Color.raised, in: RoundedRectangle(cornerRadius: 18))
    }

    private func list(_ p: DryRun) -> some View {
        let empty = p.sections.filter { s in !s.rows.isEmpty && s.rows.allSatisfy { $0.name.hasPrefix("Nothing to") } }
        let full = p.sections.filter { s in !s.rows.isEmpty && !empty.contains { $0.id == s.id } }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                if let skipped = p.skipped { note("In use, so not in this scan: \(skipped). If they are closed when you clean, Mole cleans them too. Close them and scan again to see what would go.", "exclamationmark.circle") }
                if !job.toCheck.isEmpty { toCheck.padding(.bottom, 8) } else if !job.candidates.isEmpty {
                    note("Every file in this scan is a cache, a log or temporary. Apps make them again when they need them.", "checkmark.shield")
                }
                ForEach(full) { s in group(s) }
                if !empty.isEmpty { note("Nothing in \(empty.map(\.title).joined(separator: ", "))", "checkmark") }
                ForEach(p.notes, id: \.self) { note($0, "info.circle") }
            }
            .padding(.horizontal, 28).padding(.bottom, 24)
        }
    }

    private func note(_ text: String, _ icon: String) -> some View { Label(text, systemImage: icon).foregroundStyle(Color.inkSoft).padding(.vertical, 5) }

    @ViewBuilder private func group(_ s: DryRun.Section) -> some View {
        let open = s.title.isEmpty || flipped.contains(s.id) == folded
        if !s.title.isEmpty {
            Button { flipped.formSymmetricDifference([s.id]) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.inkSoft).rotationEffect(.degrees(open ? 90 : 0)).frame(width: 12)
                    Text(s.title).font(.wide(14, .semibold)).lineLimit(1).fixedSize()
                    if !open { Text(s.rows.map(\.name).joined(separator: ", ")).foregroundStyle(Color.inkSoft).lineLimit(1) }
                    Spacer(minLength: 12)
                    if s.space > 0 { Text(Size.text(s.space)).monospacedDigit().fontWeight(.medium) }
                }
                .padding(.horizontal, 10).frame(height: 40)
            }
            .buttonStyle(RowButton()).padding(.horizontal, -10).accessibilityValue(open ? "Open" : "Closed")
        }
        if open { ForEach(s.rows) { PreviewRow(row: $0, owner: owner?(s, $0)).padding(.leading, s.title.isEmpty ? 0 : 22) } }
    }
}

private struct PreviewRow: View {
    let row: DryRun.Row
    var owner: Owner?
    var body: some View {
        if row.children.isEmpty { line } else {
            DisclosureGroup { ForEach(Array(row.children.enumerated()), id: \.offset) { Text($1).font(.callout).foregroundStyle(Color.inkSoft).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) } } label: { line }
        }
    }
    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let owner { Swatch(owner: owner) }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name).textSelection(.enabled)
                if !row.detail.isEmpty { Text(row.detail).font(.callout).foregroundStyle(Color.inkSoft) }
            }
            Spacer()
            if row.kind == .review { Text("Kept").font(.callout).foregroundStyle(Color.inkSoft) }
            if row.kind == .unavailable { Text("Unavailable").font(.callout).foregroundStyle(Color.inkSoft) }
            if let s = row.size { Text(Size.text(s)).monospacedDigit().foregroundStyle(row.kind == .review ? Color.inkSoft : .ink) }
        }
        .padding(.vertical, 5)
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
        } options: {} content: { PreviewResults(job: job, look: look, folded: tool == "optimize") }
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
            ? "Deletes caches, logs, temporary files and what removed apps left behind. This is permanent, and it empties the Trash unless you protect it."
            : "Deletes the hidden files macOS leaves on an external disk (.DS_Store, ._ files and .TemporaryItems). This is permanent.") {
            PreviewButtons(title: volume == nil ? "Clean this Mac" : "Clean \((volume! as NSString).lastPathComponent)", job: job, args: args, verb: "Clean Now",
                           confirm: volume == nil
                               ? "Deleted files cannot be restored. Mole first asks about system caches, which this scan may not include: press Space to skip them, Return to sign in and clean them too, or Escape to cancel. If admin access is already active, it starts right away."
                               : "Deleted files cannot be restored. Mole starts right away.",
                           blocked: volume == nil && !job.toCheck.isEmpty && !job.checked ? "First look at the items at the top of the list, and tick the box below them" : nil)
        } options: {
            if !volumes.isEmpty || volume != nil {
                Picker("Clean", selection: $volume) {
                    Text("This Mac").tag(String?.none)
                    ForEach(volumes, id: \.self) { Text(($0 as NSString).lastPathComponent).tag(String?.some($0)) }
                }
                .labelsHidden().fixedSize()
            }
            if volume == nil {
                Button("Scan with System Caches") {
                    model.launch("Scan with system caches", "/bin/sh", ["-c", "sudo -v && exec \"$0\" clean --dry-run", Mole.path ?? "mo"])
                }
                .help("Asks for your admin password below, then scans everything. Changes nothing.")
            }
        } content: {
            PreviewResults(job: job, folded: true, owner: volume == nil ? Self.owner : nil,
                           totals: job.candidates.reduce(into: [:]) { $0[$1.owner, default: 0] += $1.bytes ?? 0 },
                           showFiles: volume == nil ? { showFiles = true } : nil)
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
                Text("\(all.count) paths in the last scan").font(.wide(17, .semibold))
                Spacer()
                TextField("Filter", text: $search, prompt: Text("Filter")).textFieldStyle(.roundedBorder).frame(width: 220)
            }
            .padding(16)
            List(all.filter { search.isEmpty || $0.path.localizedCaseInsensitiveContains(search) }) { c in
                HStack {
                    Swatch(owner: c.owner)
                    Text((c.path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).help(c.path)
                    Spacer()
                    Text(Size.text(c.size)).monospacedDigit().foregroundStyle(Color.inkSoft)
                    if kept.contains(c.path) { Text("Protected").foregroundStyle(Color.inkSoft) } else {
                        Button("Protect") { model.attempt { try ListFile.clean.add(c.path); kept.insert(c.path); model.job("clean").reset() } }
                            .disabled(!ListFile.clean.exists)
                    }
                }
            }
            HStack {
                if !ListFile.clean.exists { Text("To protect files here, first save Mole's defaults on the Protected page.").foregroundStyle(Color.inkSoft) }
                else if !kept.isEmpty { Text("Scan again to see the new list.").foregroundStyle(Color.inkSoft) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .scrollContentBackground(.hidden).background(Color.surface).foregroundStyle(Color.ink).buttonStyle(Pill())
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
        PageLayout(about: "Deletes build output and downloaded parts (node_modules, build, target, Pods, venv) from old projects, never your own code. This is permanent, but they can be built or downloaded again.") {
            PreviewButtons(title: "Project files", job: job, args: ["purge"] + (includeEmpty ? ["--include-empty"] : []), verb: "Choose Projects…")
        } options: {
            Toggle("Include empty folders", isOn: $includeEmpty).toggleStyle(.checkbox)
        } content: {
            HStack(spacing: 0) {
                PreviewResults(job: job)
                Color.line.frame(width: 1)
                PathListView(title: "Folders to scan", file: .purge, creating: true,
                             empty: "Mole scans its usual places, such as ~/Projects and ~/Developer. Once you add a folder, it scans only the folders listed here.") { job.reset() }
                    .frame(width: 300)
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
                Text(title).font(.wide(15, .semibold))
                Spacer()
                if canAdd { Button("Add…") { pick() }.disabled(!creating && !file.exists) }
            }
            .padding(.leading, 28).padding(.trailing, 20).padding(.vertical, 12)
            if entries.isEmpty {
                Text(empty).foregroundStyle(Color.inkSoft).padding(.leading, 28).padding(.trailing, 20)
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
                .scrollContentBackground(.hidden).contentMargins(.leading, 10, for: .scrollContent)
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
