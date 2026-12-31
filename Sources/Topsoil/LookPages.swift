import SwiftUI
import TopsoilKit

struct HistoryPage: View {
    @Environment(AppModel.self) private var model
    @State private var history: History?
    @State private var search = ""

    var body: some View {
        PageLayout(about: "The latest 200 records of what Mole did on this Mac. Older ones stay in its log files.") {
            TextField("Find a file", text: $search, prompt: Text("Find a file")).textFieldStyle(.plain).padding(.horizontal, 14).frame(width: 240, height: 32).background(Color.raised, in: Capsule())
            if model.advanced { Button("Show Log Files") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/Library/Logs/mole")) } }
        } options: {} content: {
            if let h = history {
                if h.sessions.isEmpty, h.deletions.isEmpty {
                    Message("Nothing yet", "Mole has not cleaned or removed anything.")
                } else { list(h) }
            } else { Message("Reading", busy: true) }
        }
        .task(id: model.changes) {
            do { history = try await Mole.json(History.self, ["history", "--json", "--limit", "200"]) } catch { if !Task.isCancelled { model.problem = error.localizedDescription } }
        }
    }

    /// Mole's command, by the name its page has here.
    private static func name(_ command: String?) -> String {
        let c = (command ?? "").replacingOccurrences(of: "-dry-run", with: "")
        return ["clean": "Junk", "purge": "Project files", "installer": "Installers", "slim": "Intel code", "uninstall": "Apps", "optimize": "Tune-up", "touchid": "Touch ID"][c] ?? (c.isEmpty ? "Unknown" : c.capitalized)
    }

    private func list(_ h: History) -> some View {
        List {
            if search.isEmpty {
                Section("Runs") {
                    ForEach(Array(h.sessions.enumerated()), id: \.offset) { _, s in
                        HStack {
                            let looked = s.command?.hasSuffix("-dry-run") == true
                            Text(Self.name(s.command)).fontWeight(looked ? .regular : .semibold)
                            if looked { Text("only looked").foregroundStyle(Color.inkSoft) }
                            Spacer()
                            if let n = s.items?.value, n > 0 { Text(["\(n) \(n == 1 ? "item" : "items")", s.size.flatMap { Size.bytes($0) == 0 ? nil : Size.text($0) }].compactMap { $0 }.joined(separator: ", ")).monospacedDigit() }
                            Text(s.startedAt ?? "").foregroundStyle(Color.inkSoft).monospacedDigit()
                        }
                    }
                }
            }
            Section("Files") {
                ForEach(Array(h.deletions.filter { search.isEmpty || ($0.path ?? "").localizedCaseInsensitiveContains(search) }.enumerated()), id: \.offset) { _, d in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(((d.path ?? "") as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(d.path ?? "")
                            Text([d.status == "ok" ? (d.mode == "trash" ? "Moved to the Trash" : "Deleted") : d.status, d.timestamp].compactMap { $0 }.joined(separator: ", ")).font(.callout).foregroundStyle(Color.inkSoft)
                        }
                        Spacer()
                        if let kb = d.sizeKb { Text(Size.text(kb.value * 1000)).monospacedDigit() }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).contentMargins(.horizontal, 20, for: .scrollContent)
    }
}
