import SwiftUI
import TopsoilKit

struct HealthPage: View {
    @Environment(AppModel.self) private var model
    @State private var status: Status?
    @State private var failure: String?

    var body: some View {
        let s = status
        PageLayout(about: [s?.hardware?.model, s?.hardware?.cpuModel, s?.hardware?.totalRam.map { "\($0) memory" }, s?.hardware?.osVersion, s?.uptime.map { "on for \($0)" }].compactMap { $0 }.joined(separator: ", ")) {
            if let s {
                Text(s.healthScoreMsg ?? "").font(.wide(16, .medium))
                Text("\(s.healthScore)").font(.wide(18)).monospacedDigit().foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.09)).frame(width: 50, height: 50).background(Color.pair(0xffd769, 0xefe9d6), in: Circle())
                    .help("Mole's score for this Mac, out of 100").accessibilityLabel("\(s.healthScore) out of 100")
            }
        } options: {} content: {
            if let s { content(s) } else if let failure { Message("Mole could not read this Mac's health", failure) } else { Message("Reading", busy: true) }
        }
        .task {
            status = model.status
            do { for try await s in Mole.watch() { status = s; model.status = s } } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private func content(_ s: Status) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                HStack(alignment: .top, spacing: 28) {
                    meter("Processor", s.cpu.usage, "in use")
                    meter("Memory", s.memory.usedPercent, "\(Size.text(s.memory.used)) of \(Size.text(s.memory.total))" + (s.memory.pressure.map { ", pressure \($0)" } ?? ""))
                    ForEach(s.disks ?? [], id: \.mount) { d in
                        meter(d.mount == "/" ? "Disk" : (d.mount as NSString).lastPathComponent, d.usedPercent, "\(Size.text(d.total - d.used)) free")
                    }
                    ForEach(Array((s.batteries ?? []).enumerated()), id: \.offset) { _, b in
                        meter("Battery", b.percent, [b.status, b.capacity.map { "holds \($0)% of new" }, b.cycleCount.map { "\($0) cycles" }].compactMap { $0 }.joined(separator: ", "))
                    }
                }
                HStack(alignment: .top, spacing: 48) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Busiest right now").font(.wide(15, .semibold))
                        Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 8) {
                            ForEach(s.topProcesses ?? []) { p in
                                GridRow {
                                    Text(p.name).lineLimit(1).gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(p.memoryBytes.map(Size.text) ?? "").foregroundStyle(Color.inkSoft)
                                    Text("\(p.cpu.formatted(.number.precision(.fractionLength(1))))%")
                                }
                                .monospacedDigit()
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Traffic").font(.wide(15, .semibold))
                        let net = s.network ?? []
                        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                            fact("Download", rate(net.reduce(0) { $0 + $1.rxRateMbs }))
                            fact("Upload", rate(net.reduce(0) { $0 + $1.txRateMbs }))
                            if let io = s.diskIo { fact("Disk read", rate(io.readRate)); fact("Disk write", rate(io.writeRate)) }
                            if let swap = s.memory.swapUsed { fact("Swap", Size.text(swap)) }
                        }
                    }
                    .frame(width: 240, alignment: .leading)
                }
            }
            .padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func meter(_ name: String, _ percent: Double, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).fontWeight(.medium)
            Text("\(Int(percent.rounded()))%").font(.wide(32)).monospacedDigit().contentTransition(.numericText())
            GeometryReader { g in
                Capsule().fill(Color.line).overlay(alignment: .leading) { Capsule().fill(Color.grass).frame(width: max(g.size.width * min(max(percent, 0), 100) / 100, 8)) }
            }
            .frame(height: 8)
            Text(detail).foregroundStyle(Color.inkSoft).monospacedDigit().lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private func fact(_ name: String, _ value: String) -> some View {
        GridRow { Text(name).foregroundStyle(Color.inkSoft); Text(value).monospacedDigit().gridColumnAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing) }
    }
    private func rate(_ mb: Double) -> String { "\(mb.formatted(.number.precision(.fractionLength(1)))) MB/s" }
}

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
