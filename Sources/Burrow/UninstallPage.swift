import SwiftUI
import BurrowKit

struct UninstallPage: View {
    enum PersonalData: String, CaseIterable { case usual = "Let Mole choose", all = "Select all of it", none = "Keep all of it" }
    @Environment(AppModel.self) private var model
    @State private var picked: Set<String> = []
    @State private var search = ""
    @State private var order = [KeyPathComparator(\InstalledApp.name, comparator: .localizedStandard)]
    @State private var data = PersonalData.usual
    @State private var permanent = false

    var body: some View {
        let job = model.job("uninstall")
        PageLayout(about: "Removes apps together with the files they leave around the system. Everything goes to the Trash unless you turn that off. Quit the apps first.") {
            PreviewButtons(title: picked.count == 1 ? "Uninstall 1 app" : "Uninstall \(picked.count) apps", job: job, args: args, look: "Preview", verb: "Uninstall…",
                           confirm: permanent ? "The apps and their files are deleted right away and cannot be restored from the Trash. Mole shows its plan and asks once more below." : nil)
                .disabled(picked.isEmpty)
            Picker("Personal data", selection: $data) { ForEach(PersonalData.allCases, id: \.self) { Text($0.rawValue) } }.fixedSize()
            Toggle("Skip the Trash", isOn: $permanent)
        } content: {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack {
                        TextField("Filter apps", text: $search, prompt: Text("Filter apps")).textFieldStyle(.roundedBorder)
                        Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.readApps() } }.labelStyle(.iconOnly).disabled(model.readingApps).help("Read the app list again")
                    }
                    .padding(10)
                    if model.apps.isEmpty, model.readingApps {
                        VStack(spacing: 12) { ProgressView(); Text("Measuring your apps. This can take half a minute.").foregroundStyle(.secondary) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Table(shown, selection: $picked, sortOrder: $order) {
                            TableColumn("App", value: \.name, comparator: .localizedStandard) { a in Label { Text(a.name) } icon: { Image(nsImage: NSWorkspace.shared.icon(forFile: a.path)).resizable().frame(width: 18, height: 18) }.help(a.path) }
                            TableColumn("From", value: \.maker) { a in HStack(spacing: 6) { Swatch(owner: a.maker == "Apple" ? .system : .apps); Text(a.maker) } }.width(100)
                            TableColumn("Size", value: \.bytes) { Text($0.size).monospacedDigit() }.width(80)
                        }
                    }
                }
                .frame(minWidth: 320)
                Divider()
                PreviewResults(job: job, look: "Preview", idle: "Pick one or more apps, then preview.", owner: { Self.owner($1) }, totals: totals(job)).frame(minWidth: 280)
            }
        }
        .task(id: model.changes) { await model.readApps(); picked.formIntersection(model.apps.map(\.id)) }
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
        model.apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.bundleId.localizedCaseInsensitiveContains(search) }.sorted(using: order)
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
