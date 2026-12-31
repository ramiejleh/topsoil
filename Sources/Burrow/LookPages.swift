import SwiftUI
import BurrowKit

struct HealthPage: View {
    @Environment(AppModel.self) private var model
    @State private var status: Status?
    @State private var failure: String?

    var body: some View {
        Group {
            if let s = status { content(s) }
            else if let failure { ContentUnavailableView("Mole could not read this Mac's health", systemImage: "exclamationmark.triangle", description: Text(failure)) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .task {
            do { for try await s in Mole.watch() { status = s } } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private func content(_ s: Status) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(s.healthScore)").font(.system(size: 52, weight: .semibold)).monospacedDigit()
                    VStack(alignment: .leading) {
                        Text("out of 100").foregroundStyle(.secondary)
                        Text(s.healthScoreMsg ?? "").font(.title3.weight(.medium))
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text([s.hardware?.model, s.hardware?.cpuModel, s.hardware?.totalRam].compactMap { $0 }.joined(separator: ", "))
                        Text([s.hardware?.osVersion, s.uptime.map { "up \($0)" }].compactMap { $0 }.joined(separator: ", "))
                    }
                    .foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 14) {
                    meter("Processor", s.cpu.usage, "\(Int(s.cpu.usage.rounded()))% in use")
                    meter("Memory", s.memory.usedPercent, "\(Size.text(s.memory.used)) of \(Size.text(s.memory.total))" + (s.memory.pressure.map { ", pressure \($0)" } ?? ""))
                    ForEach(s.disks ?? [], id: \.mount) { d in
                        meter(d.mount == "/" ? "Disk" : (d.mount as NSString).lastPathComponent, d.usedPercent, "\(Size.text(d.total - d.used)) free of \(Size.text(d.total))")
                    }
                    ForEach(Array((s.batteries ?? []).enumerated()), id: \.offset) { _, b in
                        meter("Battery", b.percent, [b.status, b.capacity.map { "\($0)% of original capacity" }, b.cycleCount.map { "\($0) cycles" }].compactMap { $0 }.joined(separator: ", "))
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Busiest processes").font(.headline)
                    Grid(alignment: .trailing, horizontalSpacing: 28, verticalSpacing: 6) {
                        ForEach(s.topProcesses ?? []) { p in
                            GridRow {
                                Text(p.name).gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                Text(p.memoryBytes.map(Size.text) ?? "").foregroundStyle(.secondary)
                                Text("\(p.cpu.formatted(.number.precision(.fractionLength(1))))%")
                            }
                            .monospacedDigit()
                        }
                    }
                }
                HStack(spacing: 28) {
                    let net = s.network ?? []
                    fact("Download", rate(net.reduce(0) { $0 + $1.rxRateMbs }))
                    fact("Upload", rate(net.reduce(0) { $0 + $1.txRateMbs }))
                    if let io = s.diskIo { fact("Disk read", rate(io.readRate)); fact("Disk write", rate(io.writeRate)) }
                    if let swap = s.memory.swapUsed { fact("Swap", Size.text(swap)) }
                }
            }
            .padding(24).frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func meter(_ name: String, _ percent: Double, _ detail: String) -> some View {
        GridRow {
            Text(name).fontWeight(.medium)
            ProgressView(value: min(max(percent, 0), 100), total: 100).frame(minWidth: 160)
            Text(detail).foregroundStyle(.secondary).monospacedDigit()
        }
    }
    private func fact(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading) { Text(name).foregroundStyle(.secondary); Text(value).monospacedDigit() }
    }
    private func rate(_ mb: Double) -> String { "\(mb.formatted(.number.precision(.fractionLength(1)))) MB/s" }
}

struct HistoryPage: View {
    @Environment(AppModel.self) private var model
    @State private var history: History?
    @State private var search = ""

    var body: some View {
        PageLayout(about: "The latest 200 records of what Mole did on this Mac. Older ones stay in its log files.") {
            TextField("Find a file", text: $search, prompt: Text("Find a file")).textFieldStyle(.roundedBorder).frame(width: 260)
            Button("Show Log Files") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/Library/Logs/mole")) }
        } content: {
            if let h = history {
                if h.sessions.isEmpty, h.deletions.isEmpty {
                    ContentUnavailableView("Nothing yet", systemImage: "clock", description: Text("Mole has not cleaned or removed anything."))
                } else { list(h) }
            } else { ProgressView() }
        }
        .task(id: model.changes) {
            do { history = try await Mole.json(History.self, ["history", "--json", "--limit", "200"]) } catch { if !Task.isCancelled { model.problem = error.localizedDescription } }
        }
    }

    private func list(_ h: History) -> some View {
        List {
            if search.isEmpty {
                Section("Runs") {
                    ForEach(Array(h.sessions.enumerated()), id: \.offset) { _, s in
                        HStack {
                            Text((s.command ?? "Unknown").replacingOccurrences(of: "-dry-run", with: ", preview").capitalized(with: nil))
                            Spacer()
                            Text([s.items.map { "\($0.value) items" }, s.size].compactMap { $0 }.joined(separator: ", ")).monospacedDigit()
                            Text(s.startedAt ?? "").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            Section("Files") {
                ForEach(Array(h.deletions.filter { search.isEmpty || ($0.path ?? "").localizedCaseInsensitiveContains(search) }.enumerated()), id: \.offset) { _, d in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(((d.path ?? "") as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(d.path ?? "")
                            Text([d.status == "ok" ? (d.mode == "trash" ? "Moved to the Trash" : "Deleted") : d.status, d.timestamp].compactMap { $0 }.joined(separator: ", ")).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let kb = d.sizeKb { Text(Size.text(kb.value * 1000)).monospacedDigit() }
                    }
                }
            }
        }
    }
}
