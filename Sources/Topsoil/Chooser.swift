import SwiftUI
import SwiftTerm
import TopsoilKit

/// Mole scans once and then waits at its own list, out of sight. The user chooses in Topsoil, and the choice
/// is passed to that same waiting Mole, so nothing is scanned twice. Every step is read back from the screen;
/// if anything is not as expected, Topsoil stops before Mole's last question and nothing is removed.
@MainActor @Observable final class Chooser {
    enum State { case idle, scanning, ready, empty, failed(String) }
    let tool: String
    private(set) var state = State.idle
    private(set) var picks: [Pick] = []
    var chosen: Set<Int> = []
    @ObservationIgnored private var term: HeadlessTerminal?
    @ObservationIgnored private var code: Int32?
    @ObservationIgnored private var id = UUID()
    @ObservationIgnored private var at = 0
    /// The keep list as Mole read it. It reads it once, before the scan.
    @ObservationIgnored private var kept: String?
    private var keeps: String? { try? String(contentsOf: ListFile.clean.url, encoding: .utf8) }
    @ObservationIgnored private var task: Task<Void, Never>?

    init(_ tool: String) { self.tool = tool }
    var working: Bool { if case .scanning = state { true } else { false } }
    /// What Mole advises to take, or everything where it gives no advice.
    var bytes: Int64 { picks.reduce(0) { $0 + (tool != "purge" || $1.ticked && !$1.cloud ? $1.bytes ?? 0 : 0) } }
    func finished() async { await task?.value }

    func reset() {
        task?.cancel()
        close()
        picks = []
        chosen = []
        state = .idle
    }

    func scan(_ more: [String] = []) {
        reset()
        guard let mo = Mole.path else { return }
        state = .scanning
        task = Task {
            let env = await Task.detached { Mole.environment }.value.merging(["TERM": "xterm-256color"]) { $1 }
            guard !Task.isCancelled else { return }
            var options = TerminalOptions.default
            options.cols = 220
            options.rows = 62
            code = nil
            at = 0
            let mine = UUID()
            id = mine
            let t = HeadlessTerminal(queue: .main, options: options) { [weak self] c in MainActor.assumeIsolated { if let self, self.id == mine { self.code = c ?? -1 } } }
            term = t
            kept = keeps
            t.process.startProcess(executable: mo, args: [tool] + more, environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: NSHomeDirectory())
            do {
                while screen == nil {
                    try await Task.sleep(for: .milliseconds(150))
                    guard let code else { continue }
                    let said = text
                    close()
                    state = code == 0 && ChooserScreen.foundNothing(said) ? .empty : .failed(said)
                    return
                }
                try await read()
                chosen = Set(picks.filter { $0.ticked && !$0.cloud }.map(\.id))
                state = .ready
            } catch {
                if Task.isCancelled { return }
                close()
                state = .failed(error.localizedDescription)
            }
        }
    }

    /// Ticks exactly these in Mole's list, answers its question, and waits until it is done.
    func take(_ wanted: Set<Int>) async throws -> (text: String, code: Int32) {
        defer { close(); picks = []; chosen = []; state = .idle }
        do {
            guard !wanted.isEmpty else { throw lost }
            guard keeps == kept else { throw MoleError("What is protected changed after this scan, so Topsoil stopped. Nothing was removed. Look again first.") }
            for i in picks.indices {
                if picks[i].ticked == wanted.contains(i) { continue }
                try await move(to: i)
                try await tick(wanted.contains(i))
            }
            guard let s = screen, let f = s.focused, s.picked == wanted.count, s.total == picks.count else { throw lost }
            for (n, row) in s.rows.enumerated() where picks.indices.contains(at - f + n) {
                guard picks[at - f + n].row == row.text, wanted.contains(at - f + n) == row.ticked else { throw lost }
            }
            try await press("\r") { ChooserScreen.asks($0) != nil }
            guard ChooserScreen.asks(text) == wanted.count else { throw lost }
            // The user was only told about cloud folders that Topsoil knew of.
            guard !text.contains("Cloud-synced") || picks.contains(where: { $0.cloud && wanted.contains($0.id) }) else { throw lost }
            // Mole throws away keys pressed before it listens.
            try await Task.sleep(for: .milliseconds(400))
            try await press("\r") { _ in ChooserScreen.asks(self.text) == nil }
            while code == nil { try await Task.sleep(for: .milliseconds(200)) }
            return (text, code ?? -1)
        } catch is CancellationError {
            term?.send("\u{03}")
            try? await Task.detached { try await Task.sleep(for: .seconds(1)) }.value
            throw CancellationError()
        }
    }

    // MARK: Reading and pressing

    private var lost: MoleError { MoleError("Mole's list was not as expected, so Topsoil stopped. Nothing was removed.") }
    private var lines: [String] {
        guard let t = term?.terminal else { return [] }
        return (0..<t.rows).map { t.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }
    }
    private var screen: ChooserScreen? { ChooserScreen(lines) }
    private var text: String { term.map { String(decoding: $0.terminal.getBufferAsData(), as: UTF8.self) } ?? "" }

    private func close() {
        term?.process.terminate()
        term = nil
    }

    /// The whole list, also what does not fit on the screen.
    private func read() async throws {
        try await Task.sleep(for: .milliseconds(200))
        guard let s = screen else { throw lost }
        var rows = s.rows
        while rows.count < s.total {
            at = min(at, rows.count - 1)
            try await step(down: true)
            guard let now = screen, let f = now.focused else { throw lost }
            if at >= rows.count { rows.append(now.rows[f]) }
        }
        picks = rows.enumerated().map { Pick(id: $0, row: $1.text, ticked: $1.ticked) }
    }

    private func move(to i: Int) async throws {
        while at != i { try await step(down: i > at) }
        guard let s = screen, let f = s.focused, s.rows[f].text == picks[i].row, s.position == nil || s.position == i else { throw lost }
    }

    private func step(down: Bool) async throws {
        let before = screen
        try await press(down ? "\u{1b}[B" : "\u{1b}[A") { _ in
            guard let now = self.screen else { return false }
            return now.position != before?.position || now.focused != before?.focused || now.rows != before?.rows
        }
        at += down ? 1 : -1
    }

    private func tick(_ on: Bool) async throws {
        try await press(" ") { _ in self.screen.map { s in s.focused.map { s.rows[$0].ticked == on } ?? false } ?? false }
    }

    /// Presses a key until the screen answers. It is only pressed again if nothing at all happened.
    private func press(_ key: String, until: @escaping (String) -> Bool) async throws {
        for _ in 0..<4 {
            let before = text
            term?.send(key)
            for n in 0..<400 {
                try await Task.sleep(for: .milliseconds(25))
                if until(text) { return try await Task.sleep(for: .milliseconds(40)) }
                if code != nil { throw lost }
                if n > 80, text == before { break }
            }
        }
        throw lost
    }
}
