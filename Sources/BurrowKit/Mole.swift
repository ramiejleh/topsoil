import Foundation

public struct MoleError: LocalizedError {
    public let errorDescription: String?
    public init(_ text: String) { errorDescription = text }
}

public struct Output: Sendable {
    public let text: String
    public let errors: String
    public let code: Int32
}

/// Runs the installed `mo` command without a terminal. Only for reading and previews:
/// everything that changes the Mac runs in the terminal panel, where Mole can ask first.
public enum Mole {
    public static var path: String? {
        ["/opt/homebrew/bin/mo", "/usr/local/bin/mo", "\(NSHomeDirectory())/.local/bin/mo"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// An app opened from Finder gets a bare PATH, and Mole skips the caches of tools it cannot
    /// find (npm, uv, cargo), so the PATH is read once from the login shell.
    public static let environment: [String: String] = {
        var env = ProcessInfo.processInfo.environment
        let base = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lic", "printf '\\n@@%s@@' \"$PATH\""]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        var found = ""
        if (try? p.run()) != nil {
            DispatchQueue.global().asyncAfter(deadline: .now() + 6) { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
            let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let parts = text.components(separatedBy: "@@")
            if parts.count >= 3 { found = parts[parts.count - 2] }
        }
        env["PATH"] = found.isEmpty ? base : found + ":" + base
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        return env
    }()

    private static func process(_ args: [String]) throws -> Process {
        guard let path else { throw MoleError("Mole is not installed. Run: brew install mole") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.environment = environment.merging(["NO_COLOR": "1"]) { $1 }
        p.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
        p.standardInput = FileHandle.nullDevice
        return p
    }

    /// `mo` is a script that starts helpers, so stopping it means stopping its whole group.
    private static func stop(_ p: Process) {
        guard p.isRunning else { return }
        let id = p.processIdentifier
        if getpgid(id) == id { kill(-id, SIGTERM) } else { p.terminate() }
    }

    /// `soFar` gets everything printed up to now, at most five times a second and once at the end.
    public static func run(_ args: [String], soFar: (@Sendable (String) -> Void)? = nil) async throws -> Output {
        let p = try await Task.detached { try process(args) }.value
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try Task.checkCancellation()
        return try await withTaskCancellationHandler {
            try p.run()
            if Task.isCancelled { stop(p) }
            async let errors = Task.detached { err.fileHandleForReading.readDataToEndOfFile() }.value
            let data = await Task.detached {
                guard let soFar else { return out.fileHandleForReading.readDataToEndOfFile() }
                var all = Data(), told = ContinuousClock.now
                while case let more = out.fileHandleForReading.availableData, !more.isEmpty {
                    all.append(more)
                    if told.duration(to: .now) > .milliseconds(200) { soFar(String(decoding: all, as: UTF8.self)); told = .now }
                }
                soFar(String(decoding: all, as: UTF8.self))
                return all
            }.value
            let e = await errors
            await Task.detached { p.waitUntilExit() }.value
            try Task.checkCancellation()
            return Output(text: String(decoding: data, as: UTF8.self), errors: String(decoding: e, as: UTF8.self), code: p.terminationStatus)
        } onCancel: { stop(p) }
    }

    public static func json<T: Decodable>(_ type: T.Type, _ args: [String]) async throws -> T {
        let out = try await run(args)
        do { return try decode(type, Data(out.text.utf8)) } catch {
            let why = out.errors.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MoleError(why.isEmpty ? "Mole's answer to \"mo \(args.joined(separator: " "))\" could not be read." : why)
        }
    }

    /// One answer per line. A place that could not be scanned is left out; none at all is an error.
    public static func jsonLines<T: Decodable>(_ type: T.Type, _ args: [String]) async throws -> [T] {
        let out = try await run(args)
        let found = out.text.components(separatedBy: "\n").compactMap { try? decode(type, Data($0.utf8)) }
        if found.isEmpty { throw MoleError(out.errors.isEmpty ? "Mole could not measure the disk." : out.errors) }
        return found
    }

    public static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return try d.decode(type, from: data)
    }

    /// Live health, one snapshot per line, until the caller stops listening.
    public static func watch() -> AsyncThrowingStream<Status, Error> {
        AsyncThrowingStream { feed in
            let task = Task.detached {
                do {
                    let p = try process(["status", "--watch", "--interval", "2s"])
                    let out = Pipe()
                    p.standardOutput = out
                    p.standardError = FileHandle.nullDevice
                    try p.run()
                    try await withTaskCancellationHandler {
                        for try await line in out.fileHandleForReading.bytes.lines {
                            if let s = try? decode(Status.self, Data(line.utf8)) { feed.yield(s) }
                        }
                    } onCancel: { stop(p) }
                    feed.finish()
                } catch { feed.finish(throwing: error) }
            }
            feed.onTermination = { _ in task.cancel() }
        }
    }
}
