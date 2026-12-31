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

/// Runs the installed `mo` command without a terminal: for reading, previews, and the simple clean and
/// tune-up, which Mole then does without questions and without admin access.
public enum Mole {
    public static var path: String? {
        #if DEBUG
        if let p = ProcessInfo.processInfo.environment["TOPSOIL_MO"] { return FileManager.default.isExecutableFile(atPath: p) ? p : nil }
        #endif
        return ["/opt/homebrew/bin/mo", "/usr/local/bin/mo", "\(NSHomeDirectory())/.local/bin/mo"]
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

    /// What Mole keeps when the user has no list, asked from Mole itself.
    public static func defaultKeeps() throws -> [String] {
        let real = URL(fileURLWithPath: path ?? "").resolvingSymlinksInPath().deletingLastPathComponent()
        let base = ["../libexec/lib/core/base.sh", "lib/core/base.sh", "../lib/core/base.sh"].map { real.appendingPathComponent($0).standardizedFileURL.path } + ["\(NSHomeDirectory())/.config/mole/lib/core/base.sh"]
        guard let file = base.first(where: { FileManager.default.fileExists(atPath: $0) }) else { throw MoleError("Topsoil could not read what Mole keeps by default, so nothing was cleaned.") }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", "source \"$0\" > /dev/null 2>&1; printf '%s\\n' \"${DEFAULT_WHITELIST_PATTERNS[@]}\"", file]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        let found = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).components(separatedBy: "\n").filter { !$0.isEmpty }
        if found.count < 5 { throw MoleError("Topsoil could not read what Mole keeps by default, so nothing was cleaned.") }
        return found
    }

    public static var brew: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Mole's install script of one release, by commit and checksum, so a later change to it on GitHub is never run.
    /// To move to a newer Mole, read its script first, then change all three together.
    static let script = (version: "1.78.0", commit: "4dd5c5a7cd04e9e3d9f1d7a4c912fc546a0b938b", sha256: "90a398173526aeadc640639b4a84405c3906e719ab6fa9de7ea4cc6d001ee6c3")

    /// The two ways Mole itself documents. Its script gets a folder of the user's own, so no password is needed.
    public static func installCommand(brew: String?) -> [String] { installCommand(brew: brew, sha256: script.sha256) }

    static func installCommand(brew: String?, sha256: String) -> [String] {
        if let brew { return [brew, "install", "mole"] }
        return ["/bin/bash", "-c", """
            set -euo pipefail
            script="$(mktemp "${TMPDIR:-/tmp}/topsoil-mole.XXXXXX")"
            trap 'rm -f "$script"' EXIT
            curl -fsSL --connect-timeout 10 --max-time 60 https://raw.githubusercontent.com/tw93/Mole/\(script.commit)/install.sh -o "$script"
            echo "\(sha256)  $script" | /usr/bin/shasum -a 256 -c - > /dev/null || { echo "Mole's install script is not the one Topsoil knows, so it was not run." >&2; exit 1; }
            mkdir -p "$HOME/.local/bin"
            /bin/bash "$script" --prefix "$HOME/.local/bin" \(script.version)
            """]
    }

    private static func process(_ args: [String], _ executable: String? = nil) throws -> Process {
        guard let path = executable ?? path else { throw MoleError("Mole is not installed. Run: brew install mole") }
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
    public static func run(_ args: [String], executable: String? = nil, soFar: (@Sendable (String) -> Void)? = nil) async throws -> Output {
        let p = try await Task.detached { try process(args, executable) }.value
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
