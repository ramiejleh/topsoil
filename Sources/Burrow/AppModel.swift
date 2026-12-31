import SwiftUI
import BurrowKit

/// A dry run and its result, kept while you look at other pages.
@MainActor @Observable final class PreviewJob {
    enum State { case idle, working, done(DryRun), failed(String) }
    private(set) var state = State.idle
    private(set) var args: [String] = []
    /// While working: the place Mole is in, and what it has found up to now.
    private(set) var step: String?
    private(set) var soFar: Int64 = 0
    /// Only the clean scan is long enough, and says enough, to show how far it is.
    var progress: Double? { working && args.first == "clean" ? DryRun.cleanProgress(step) : nil }
    /// For a scan of this Mac by Clean: every path it would delete.
    private(set) var candidates: [Candidate] = []
    /// The paths that are not plainly caches, and whether the user has looked at them.
    private(set) var toCheck: [Candidate] = []
    var checked = false
    private(set) var totals: [Owner: Int64] = [:]
    private var task: Task<Void, Never>?
    private var current = UUID()

    var working: Bool { if case .working = state { true } else { false } }
    /// What the scan could free, once it is done.
    var found: Int64? { if case .done(let p) = state { p.space } else { nil } }
    func finished() async { await task?.value }
    /// Something was protected since the scan, so it no longer says what Clean would do.
    var stale = false
    var ready: Bool { if case .done = state { !stale } else { false } }

    func start(_ args: [String]) {
        task?.cancel()
        self.args = args
        state = .working
        candidates = []
        toCheck = []
        totals = [:]
        checked = false
        stale = false
        step = nil
        soFar = 0
        let started = UUID()
        current = started
        task = Task {
            do {
                let out = try await Mole.run(args) { text in
                    let part = DryRun(text), step = part.sections.last?.title, space = part.space
                    Task { @MainActor in
                        guard self.current == started, self.working else { return }
                        if let step, !step.isEmpty, DryRun.cleanProgress(step) >= DryRun.cleanProgress(self.step) { self.step = step }
                        self.soFar = max(self.soFar, space)
                    }
                }
                guard !Task.isCancelled else { return }
                // A failed preview must never look like "nothing to clean".
                let all = out.text + (out.errors.isEmpty ? "" : "\n" + out.errors), ok = out.code == 0
                let result = await Task.detached { DryRun(all) }.value
                var list: [Candidate] = []
                if ok, args == ["clean", "--dry-run"] {
                    list = try await Task.detached { Candidate.read(try String(contentsOf: Candidate.file, encoding: .utf8)) }.value
                    if !Candidate.covers(list, result.space) {
                        if !Task.isCancelled { state = .failed("Mole's list of files does not match its scan. Another scan may have been running. Scan again.") }
                        return
                    }
                }
                guard !Task.isCancelled else { return }
                finish(ok ? .done(result) : .failed(result.raw), list)
            } catch { if !Task.isCancelled { state = .failed(error.localizedDescription) } }
        }
    }
    /// Everything pages need is worked out here, once, not while they draw.
    func finish(_ end: State, _ list: [Candidate]) {
        candidates = list
        toCheck = list.filter { !$0.isClearlyCache }
        totals = list.reduce(into: [:]) { $0[$1.owner, default: 0] += $1.bytes ?? 0 }
        state = end
    }
    func reset() { task?.cancel(); state = .idle }
}

@MainActor @Observable final class AppModel {
    var page = Page.home
    var status: Status?
    /// Set when a layer on Home is clicked: Disk opens showing only that owner.
    var diskOnly: Owner?
    /// Looking with every tool at once, from Home.
    private(set) var looking = false
    var problem: String?
    var run: TerminalRun?
    var version = ""
    private(set) var access = DiskAccess.unknown
    /// Goes up after every real run, so pages know to read again.
    private(set) var changes = 0

    var apps: [InstalledApp] = []
    /// Measured places by path, "" for the whole Mac. Kept while other pages are open.
    var disk: [String: DiskReport] = [:]
    var readingApps = false
    private var jobs: [String: PreviewJob] = [:]
    private let tools: Set = ["clean", "optimize", "uninstall", "purge", "installer", "slim"]

    func job(_ name: String) -> PreviewJob {
        if let j = jobs[name] { return j }
        let j = PreviewJob()
        jobs[name] = j
        return j
    }

    /// Sizes measured without access are too low, so they are forgotten once when access is turned on.
    func checkAccess() {
        access = DiskAccess.check()
        let had = UserDefaults.standard.bool(forKey: "hadAccess")
        if access == .on, !had {
            Measurements.forget()
            disk = [:]
            for name in ["clean", "optimize"] { job(name).reset() }
        }
        if access != .unknown { UserDefaults.standard.set(access == .on, forKey: "hadAccess") }
    }

    /// The clean scan takes nearly all of the time.
    var lookProgress: Double {
        guard looking else { return 0 }
        let clean = job("clean"), quick = Self.finders.dropFirst().filter { job($0.tool).found != nil }.count
        return (clean.working ? clean.progress ?? 0 : 1) * 0.94 + Double(quick) * 0.02
    }

    struct Finder { let tool: String; let page: Page; var title: String { page == .clean ? "Caches and leftovers" : page.rawValue } }
    static let finders = [Finder(tool: "clean", page: .clean), Finder(tool: "purge", page: .purge), Finder(tool: "installer", page: .installers), Finder(tool: "slim", page: .slim)]

    /// Previews only. The slow one runs beside the three quick ones.
    func lookForSpace() {
        guard !looking else { return }
        looking = true
        // Old results go first, so progress starts from nothing.
        for f in Self.finders { job(f.tool).reset() }
        Task {
            async let clean: Void = look("clean")
            await look("purge", UserDefaults.standard.bool(forKey: "includeEmpty") ? ["--include-empty"] : [])
            await look("installer")
            await look("slim")
            await clean
            looking = false
        }
    }
    private func look(_ tool: String, _ more: [String] = []) async {
        job(tool).start([tool, "--dry-run"] + more)
        await job(tool).finished()
    }

    func measureMac() async {
        if let s = try? await Mole.json(Status.self, ["status", "--json"]) { status = s }
        guard disk[""] == nil else { return }
        do { let r = try await DiskReport.wholeMac(); if !Task.isCancelled { disk[""] = r } } catch { if !Task.isCancelled { problem = error.localizedDescription } }
    }

    func start() async {
        if let out = try? await Mole.run(["--version"]) { version = out.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    func readApps() async {
        guard !readingApps else { return }
        readingApps = true
        defer { readingApps = false }
        do { apps = try await Mole.json([InstalledApp].self, ["uninstall", "--list"]) } catch is CancellationError {} catch { problem = error.localizedDescription }
    }

    /// Everything that can change the Mac goes through here, into the visible terminal.
    func open(_ title: String, _ args: [String]) {
        guard let mo = Mole.path else { return }
        let debug = UserDefaults.standard.bool(forKey: "debug") && tools.contains(args.first ?? "")
        launch(title, mo, args + (debug ? ["--debug"] : []))
    }

    func launch(_ title: String, _ executable: String, _ args: [String]) {
        if let run, run.running {
            problem = "\(run.title) is still running. Finish or stop it first."
            return
        }
        run = TerminalRun(title: title, executable: executable, args: args) { [weak self] in
            guard let self else { return }
            changes += 1
            // Old previews no longer hold once something was really removed.
            if args.first == "analyze" { disk = [:] }
            if tools.contains(args.first ?? ""), !args.contains("--dry-run") {
                disk = [:]
                jobs.values.filter { !$0.working }.forEach { $0.reset() } }
            Task { await self.start() }
        }
    }

    func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }
}
