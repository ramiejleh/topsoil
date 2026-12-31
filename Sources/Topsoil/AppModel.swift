import SwiftUI
import TopsoilKit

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
    /// The same scan as the simple clean sees it.
    private(set) var junk = Junk([])
    private(set) var ended = Date.distantPast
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
        junk = Junk(list)
        ended = .now
        totals = list.reduce(into: [:]) { $0[$1.owner, default: 0] += $1.bytes ?? 0 }
        state = end
    }
    func reset() { task?.cancel(); state = .idle }
}

/// A clean, tune-up or uninstall without the terminal.
@MainActor @Observable final class Chore {
    enum Kind: Equatable { case clean, tuneUp, uninstall, pick(String) }
    enum State { case working, done(String, String), failed(String) }
    let kind: Kind
    let title: String
    fileprivate(set) var state = State.working
    /// Where Mole is now, and everything it printed, for who wants to know.
    fileprivate(set) var step: String?
    fileprivate(set) var log = ""
    fileprivate var task: Task<Void, Never>?
    init(_ kind: Kind, _ title: String) { self.kind = kind; self.title = title }
    var working: Bool { if case .working = state { true } else { false } }
    var happy: Bool { if case .done = state { true } else { false } }
    var progress: Double? { kind == .clean ? DryRun.cleanProgress(step) : nil }
    func stop() { task?.cancel() }
}

@MainActor @Observable final class AppModel {
    var page = Page.home
    /// Every tool is always there. This adds Mole's terminal and raw text, single files, and options that need some knowledge.
    var advanced = UserDefaults.standard.bool(forKey: "advanced") { didSet { UserDefaults.standard.set(advanced, forKey: "advanced") } }
    var chore: Chore?
    /// The scan was too old to clean by, so there is a new one first.
    private(set) var again = false
    var busy: Bool { chore?.working == true || run?.running == true }
    var status: Status?
    /// Set when a layer on Home is clicked: Disk opens showing only that owner.
    var diskOnly: Owner?
    /// Looking with every tool at once, from Home.
    private(set) var looking = false
    private var lookTask: Task<Void, Never>?
    var problem: String?
    var run: TerminalRun?
    var version = ""
    private(set) var access = DiskAccess.unknown
    /// Read again whenever Topsoil comes to the front, in case Mole was installed or removed elsewhere.
    private(set) var hasMole = Mole.path != nil
    enum Install: Equatable { case idle, working, failed(String) }
    private(set) var install = Install.idle
    /// Goes up after every real run, so pages know to read again.
    private(set) var changes = 0

    var apps: [InstalledApp] = []
    /// Measured places by path, "" for the whole Mac. Kept while other pages are open.
    var disk: [String: DiskReport] = [:]
    var readingApps = false
    private var jobs: [String: PreviewJob] = [:]
    /// The tools where the user chooses from a list.
    private let choosers = ["purge": Chooser("purge"), "installer": Chooser("installer"), "slim": Chooser("slim")]
    func chooser(_ tool: String) -> Chooser { choosers[tool]! }
    private let tools: Set = ["clean", "optimize", "uninstall", "purge", "installer", "slim"]

    func job(_ name: String) -> PreviewJob {
        if let j = jobs[name] { return j }
        let j = PreviewJob()
        jobs[name] = j
        return j
    }

    /// Sizes measured without access are too low, so they are forgotten once when access is turned on.
    func checkAccess() {
        if install != .working { hasMole = Mole.path != nil }
        access = DiskAccess.check()
        let had = UserDefaults.standard.bool(forKey: "hadAccess")
        if access == .on, !had {
            Measurements.forget()
            disk = [:]
            for name in ["clean", "optimize"] { job(name).reset() }
        }
        if access != .unknown { UserDefaults.standard.set(access == .on, forKey: "hadAccess") }
    }

    var digging: Bool { looking || chore?.working == true || !advanced && job("clean").working }
    /// The clean scan takes nearly all of the time.
    var lookProgress: Double {
        if !looking { return digging ? chore?.progress ?? job("clean").progress ?? 0.3 : 0 }
        guard looking else { return 0 }
        let clean = job("clean"), quick = Self.finders.dropFirst().filter { if case .done = look($0.tool) { true } else { false } }.count
        return (clean.working ? clean.progress ?? 0 : 1) * 0.94 + Double(quick) * 0.02
    }

    struct Finder { let tool: String; let page: Page; var title: String { page == .clean ? "Temporary files" : page.rawValue } }
    static let finders = [Finder(tool: "clean", page: .clean), Finder(tool: "purge", page: .purge), Finder(tool: "installer", page: .installers), Finder(tool: "slim", page: .slim)]

    /// Previews only. The slow one runs beside the three quick ones.
    func lookForSpace() {
        guard !looking, !busy else { return }
        looking = true
        // Old results go first, so progress starts from nothing.
        chore = nil
        job("clean").start(["clean", "--dry-run"])
        choosers.values.forEach { $0.reset() }
        lookTask = Task {
            for tool in ["purge", "installer", "slim"] where !Task.isCancelled {
                find(tool)
                await chooser(tool).finished()
            }
            await job("clean").finished()
            if !Task.isCancelled { looking = false }
        }
    }
    func stopLooking() {
        lookTask?.cancel()
        job("clean").reset()
        choosers.values.forEach { $0.reset() }
        looking = false
    }
    /// Scans from before a change to the keep list no longer count.
    func protectionChanged() {
        for (tool, c) in choosers where chore?.kind != .pick(tool) || chore?.working != true { c.reset() }
    }
    func find(_ tool: String) { chooser(tool).scan(tool == "purge" && advanced && UserDefaults.standard.bool(forKey: "includeEmpty") ? ["--include-empty"] : []) }

    enum Look: Equatable { case idle, working(Int64), done(Int64), failed }
    /// How far a tool is, and what it found.
    func look(_ tool: String) -> Look {
        if let c = choosers[tool] {
            switch c.state {
            case .idle: return .idle
            case .scanning: return .working(0)
            case .ready: return .done(c.bytes)
            case .empty: return .done(0)
            case .failed: return .failed
            }
        }
        let j = job(tool)
        switch j.state {
        case .idle: return .idle
        case .working: return .working(j.soFar)
        case .failed: return .failed
        case .done(let p): return .done(advanced ? p.space : j.junk.bytes)
        }
    }

    /// Hands the choice to the Mole that made the list, so there is no second scan.
    func take(_ tool: String, _ title: String, after: String) {
        guard !busy else { return }
        let c = Chore(.pick(tool), title), list = chooser(tool), wanted = list.chosen
        chore = c
        c.task = Task {
            do {
                let (text, code) = try await list.take(wanted)
                c.log = text
                c.state = code == 0 ? .done(ChooserScreen.freed(text).map { "\(Size.text($0)) freed" } ?? "Done", after) : .failed("Some of it could not be done. The rest is.")
            } catch { c.state = .failed(error is CancellationError ? "Stopped. What was already done stays done." : error.localizedDescription) }
            ended([tool])
        }
    }

    func measureMac() async {
        if let s = try? await Mole.json(Status.self, ["status", "--json"]) { status = s }
        guard disk[""] == nil else { return }
        do { let r = try await DiskReport.wholeMac(); if !Task.isCancelled { disk[""] = r } } catch { if !Task.isCancelled { problem = error.localizedDescription } }
    }

    func installMole() {
        guard install != .working else { return }
        install = .working
        Task {
            let command = Mole.installCommand(brew: Mole.brew)
            do {
                let o = try await Mole.run(Array(command.dropFirst()), executable: command[0])
                let said = DryRun(o.text + "\n" + o.errors).raw.trimmingCharacters(in: .whitespacesAndNewlines)
                install = Mole.path != nil ? .idle : .failed(said.isEmpty ? "It ended with code \(o.code) and said nothing." : said)
            } catch { install = .failed(error.localizedDescription) }
            hasMole = Mole.path != nil
            if hasMole { await start() }
        }
    }

    func start() async {
        hasMole = Mole.path != nil
        if chore?.working != true { try? KeepList.clean.giveBack() }
        if let out = try? await Mole.run(["--version"]) { version = out.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    func readApps() async {
        guard !readingApps else { return }
        readingApps = true
        defer { readingApps = false }
        do { apps = Self.here(try await Mole.json([InstalledApp].self, ["uninstall", "--list"])) } catch is CancellationError {} catch { problem = error.localizedDescription }
    }

    /// Reading the list takes long, so an app can be gone by the time it is there.
    private static func here(_ apps: [InstalledApp]) -> [InstalledApp] { apps.filter { FileManager.default.fileExists(atPath: $0.path) } }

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
        if chore?.working == true { problem = "\(chore!.title) is not finished yet."; return }
        run = TerminalRun(title: title, executable: executable, args: args) { [weak self] in self?.ended(args) }
    }

    private func ended(_ args: [String]) {
        // Removed apps go from the list at once. Measuring the rest again takes much longer.
        if args.first == "uninstall" { apps = Self.here(apps) }
        changes += 1
        // Old previews no longer hold once something was really removed.
        if args.first == "analyze" { disk = [:] }
        if tools.contains(args.first ?? ""), !args.contains("--dry-run") {
            disk = [:]
            jobs.values.filter { !$0.working }.forEach { $0.reset() }
            if args.contains("--whitelist") { protectionChanged() }
            // Lists that this run can have changed.
            for tool in ["uninstall": ["slim"], "clean": [], "optimize": []][args[0]] ?? [args[0]] { choosers[tool]?.reset() }
        }
        Task { await self.start() }
    }

    // MARK: Without the terminal

    /// Reading only.
    func findJunk(again: Bool = false) {
        guard !busy else { return }
        chore = nil
        self.again = again
        job("clean").start(["clean", "--dry-run"])
    }

    /// Deletes only what the scan showed as plain junk. Everything else Mole would take is lent to its keep list first.
    func cleanJunk(emptyTrash: Bool) {
        let job = job("clean")
        guard !busy, job.ready else { return }
        // Too much can have changed since then to still know what Mole will find.
        if job.ended.timeIntervalSinceNow < -600 { findJunk(again: true); return }
        let c = Chore(.clean, "Cleaning"), keep = job.junk.kept + (emptyTrash ? [] : [KeepList.trash])
        chore = c
        c.task = Task {
            do {
                try await Task.detached { try KeepList.clean.lend(keep) }.value
                let out: Result<Output, Error>
                do { out = .success(try await run(c, ["clean"])) } catch { out = .failure(error) }
                try KeepList.clean.giveBack()
                let o = try out.get()
                if o.code == 0 {
                    let gone = Junk.removed(o.text)
                    c.state = .done(gone.map { "\(Size.text($0)) cleaned" } ?? "Already clean", gone == nil ? "There was nothing left to take away." : "Your Mac has a bit more room to breathe.")
                } else { c.state = .failed("The clean stopped before it was finished.") }
            } catch { c.state = .failed(error is CancellationError ? "Stopped. What was already cleaned stays cleaned." : error.localizedDescription) }
            ended(["clean"])
        }
    }

    func tuneUp() {
        guard !busy else { return }
        let c = Chore(.tuneUp, "The tune-up")
        chore = c
        c.task = Task {
            do {
                let o = try await run(c, ["optimize"])
                c.state = o.code == 0 ? .done("All tuned up", "Icons, previews and settings are fresh again.") : .failed("The tune-up stopped before it was finished.")
            } catch { c.state = .failed(error is CancellationError ? "Stopped." : error.localizedDescription) }
            ended(["optimize"])
        }
    }

    private func run(_ c: Chore, _ args: [String]) async throws -> Output {
        let o = try await Mole.run(args) { text in
            let step = DryRun(text).sections.last?.title
            Task { @MainActor in if let step, !step.isEmpty { c.step = step } }
        }
        c.log = DryRun(o.text + "\n" + o.errors).raw
        return o
    }

    /// Mole only uninstalls in a terminal, so it gets one out of sight. The user said yes in Topsoil, so
    /// Topsoil answers the one question, and only if it is about the same number of apps.
    func uninstall(_ title: String, _ names: [String], undo: Bool) {
        guard !busy, let mo = Mole.path else { return }
        let c = Chore(.uninstall, title), args = ["uninstall"] + names
        let r = TerminalRun(title: title, executable: mo, args: args) { [weak self] in
            guard let self, let r = run else { return }
            c.log = r.text
            if r.code == 0, r.text.contains("Uninstall complete") { c.state = .done(names.count == 1 ? "It's gone" : "They're gone", undo ? "Everything is in the Trash, in case you change your mind." : "Your Mac has a bit more room to breathe.") }
            else { c.state = .failed(r.code == 2 ? "Something changed since you picked. Nothing was removed." : "Not everything could be removed.") }
            if r.hidden { run = nil }
            ended(args)
        }
        r.hidden = true
        chore = c
        run = r
        Task {
            var asked = "", waited = 0
            while r.running, r.hidden {
                try? await Task.sleep(for: .milliseconds(400))
                // The question can be broken over two lines.
                let text = r.text.replacingOccurrences(of: "\n", with: "")
                if text.contains("Enter your credentials") || text.contains("Password:") { r.hidden = false; return }
                guard text.contains("Enter confirm"), text.hasSuffix("cancel:") || text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).hasSuffix("cancel:") else { continue }
                // Mole throws away keys pressed before it listens, so the answer is given again if nothing happened.
                if asked == text { waited += 1; if waited < 6 { continue } }
                asked = text
                waited = 0
                try? await Task.sleep(for: .milliseconds(500))
                r.view.send(txt: text.contains("Remove \(names.count) app") ? "\r" : "\u{1b}")
            }
        }
    }

    func quit() { choosers.values.forEach { $0.reset() } }

    func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }
}
