import SwiftUI
import TopsoilKit

/// App icons are slow to read, and every redraw asks for them again.
@MainActor enum Icons {
    private static var known: [String: NSImage] = [:]
    static func of(_ path: String) -> NSImage {
        if let i = known[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        known[path] = i
        return i
    }
}

struct UninstallPage: View {
    enum PersonalData: String, CaseIterable { case usual = "Let Mole choose", all = "Select all of it", none = "Keep all of it" }
    @Environment(AppModel.self) private var model
    @State private var picked: Set<String> = []
    @State private var search = ""
    @State private var byName = false
    @State private var data = PersonalData.usual
    @State private var permanent = false

    var body: some View {
        let job = model.job("uninstall")
        PageLayout(about: model.advanced ? "Removes apps together with the files they leave around the system. Everything goes to the Trash unless you turn that off. Quit the apps first."
                                         : "Pick the apps you no longer use. Topsoil removes them with the leftovers that are clearly theirs.") {
            if !model.advanced { RemoveButton(apps: model.apps.filter { picked.contains($0.id) }, args: args) } else { PreviewButtons(title: picked.count == 1 ? "Uninstall 1 app" : "Uninstall \(picked.count) apps", job: job, args: args, look: "Preview", verb: "Uninstall…",
                           confirm: permanent ? "The apps and their files are deleted right away and cannot be restored from the Trash. Mole shows its plan and asks once more below." : nil)
                .disabled(picked.isEmpty) }
        } options: {} content: {
            if let c = model.chore, c.kind == .uninstall { ChoreView(chore: c) } else { HStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        TextField("Find an app", text: $search, prompt: Text("Find an app")).textFieldStyle(.plain).padding(.horizontal, 14).frame(height: 32).background(Color.raised, in: Capsule())
                        Choice(value: $byName, options: [("Biggest", false), ("Name", true)])
                        Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.readApps() } }.labelStyle(.iconOnly).disabled(model.readingApps).help("Read the app list again")
                    }
                    .padding(.leading, 28).padding(.trailing, 18).padding(.vertical, 12)
                    if model.apps.isEmpty, model.readingApps { Digging(title: "Measuring your apps", text: "This can take half a minute.") } else {
                        ScrollView { LazyVStack(spacing: 2) { ForEach(shown) { row($0) } }.padding(.leading, 18).padding(.trailing, 10).padding(.bottom, 20) }
                    }
                }
                .frame(minWidth: 420)
                if model.advanced {
                Color.line.frame(width: 1)
                VStack(alignment: .leading, spacing: 0) {
                    if !picked.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(picked.count == 1 ? model.apps.first { picked.contains($0.id) }?.name ?? "" : "\(picked.count) apps").font(.wide(18, .semibold)).lineLimit(1)
                            HStack { Text("Personal data"); Spacer(); Picker("Personal data", selection: $data) { ForEach(PersonalData.allCases, id: \.self) { Text($0.rawValue) } }.labelsHidden().fixedSize() }
                            Toggle("Skip the Trash", isOn: $permanent).toggleStyle(.checkbox)
                        }
                        .padding(18).background(Color.raised, in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 18).padding(.top, 14)
                    }
                    PreviewResults(job: job, look: "Preview", idle: picked.isEmpty ? "Click the apps you no longer use." : "Preview shows every file that would go. Nothing is touched yet.", owner: { Self.owner($1) }, totals: totals(job))
                }
                .frame(width: 440)
                }
            } }
        }
        .task(id: model.changes) { await model.readApps() }
        .onChange(of: model.apps) { picked.formIntersection(model.apps.map(\.id)) }
    }

    private func row(_ a: InstalledApp) -> some View {
        let on = picked.contains(a.id)
        return Button { picked.formSymmetricDifference([a.id]) } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 17)).foregroundStyle(on ? Color.grass : Color.inkSoft.opacity(0.6))
                Image(nsImage: Icons.of(a.path)).resizable().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(a.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    if model.advanced { HStack(spacing: 5) { Swatch(owner: a.maker == "Apple" ? .system : .apps); Text(a.maker == "App" ? "Other" : a.maker).font(.callout).foregroundStyle(Color.inkSoft) } }
                }
                Spacer()
                Text(Size.text(a.size)).monospacedDigit()
            }
            .padding(.horizontal, 10).frame(height: 48)
        }
        .buttonStyle(RowButton(on: on)).help(a.path).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The app and everything it stored is the app's, wherever it sits; only its caches are apart.
    private static func owner(_ r: DryRun.Row) -> Owner? {
        guard r.name.hasPrefix("/") || r.name.hasPrefix("~") else { return nil }
        let path = (r.name as NSString).expandingTildeInPath
        if Owner.isClearlyCache(path) { return .caches }
        return Owner(path: path) == .you ? .you : .apps
    }

    private func totals(_ job: PreviewJob) -> [Owner: Int64] {
        guard case .done(let p) = job.state else { return [:] }
        return p.sections.flatMap(\.rows).filter { $0.kind != .review }.reduce(into: [:]) { sum, r in
            if let o = Self.owner(r) { sum[o, default: 0] += r.size.flatMap(Size.bytes) ?? 0 }
        }
    }

    private var shown: [InstalledApp] {
        model.apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.bundleId.localizedCaseInsensitiveContains(search) }
            .sorted { byName || $0.bytes == $1.bytes ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $0.bytes > $1.bytes }
    }

    private var args: [String] {
        var a = ["uninstall"]
        if data == .all { a.append("--with-data") }
        if data == .none { a.append("--keep-data") }
        if permanent { a.append("--permanent") }
        let chosen = model.apps.filter { picked.contains($0.id) }.sorted { $0.path < $1.path }
        // The path is exact even when two apps share a name.
        let names = Dictionary(grouping: model.apps) { $0.uninstallName.lowercased() }
        return a + chosen.map { (names[$0.uninstallName.lowercased()]?.count ?? 0) > 1 || $0.uninstallName.hasPrefix("-") ? $0.path : $0.uninstallName }
    }
}
