import SwiftUI
import BurrowKit

/// A dry run and its result, kept while you look at other pages.
@MainActor @Observable final class PreviewJob {
    enum State { case idle, working, done(DryRun), failed(String) }
    private(set) var state = State.idle
    private(set) var args: [String] = []
    /// For a scan of this Mac by Clean: every path it would delete.
    private(set) var candidates: [Candidate] = []
    /// The paths that are not plainly caches, and whether the user has looked at them.
    private(set) var toCheck: [Candidate] = []
    var checked = false
    private var task: Task<Void, Never>?

    var working: Bool { if case .working = state { true } else { false } }
    var ready: Bool { if case .done = state { true } else { false } }

    func start(_ args: [String]) {
        task?.cancel()
        self.args = args
        state = .working
        candidates = []
        toCheck = []
        checked = false
        task = Task {
            do {
                let out = try await Mole.run(args)
                guard !Task.isCancelled else { return }
                // A failed preview must never look like "nothing to clean".
                if out.code == 0, args == ["clean", "--dry-run"] {
                    let text = try String(contentsOf: Candidate.file, encoding: .utf8)
                    candidates = await Task.detached { Candidate.read(text) }.value
                    let all = candidates
                    toCheck = await Task.detached { all.filter { $0.owner != .caches } }.value
                    guard !Task.isCancelled else { return }
                }
                let all = out.text + (out.errors.isEmpty ? "" : "\n" + out.errors)
                state = out.code == 0 ? .done(DryRun(all)) : .failed(DryRun(all).raw)
            } catch { if !Task.isCancelled { state = .failed(error.localizedDescription) } }
        }
    }
    func reset() { task?.cancel(); state = .idle }
}

@MainActor @Observable final class AppModel {
    var page = Page.health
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
