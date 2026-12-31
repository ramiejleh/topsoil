import Foundation

/// One of Mole's own settings files: a path or name per line, `#` for comments.
/// Comments and order are left as they are.
public struct ListFile: Sendable {
    public let url: URL
    public init(_ url: URL) { self.url = url }

    static let realFolder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config/mole")
    /// Debug builds can try a clean with a stand-in for Mole and its settings.
    static let folder: URL = {
        #if DEBUG
        if let f = ProcessInfo.processInfo.environment["TOPSOIL_CONFIG"] { return URL(fileURLWithPath: f) }
        #endif
        return realFolder
    }()
    public static let clean = ListFile(folder.appendingPathComponent("whitelist"))
    public static let optimize = ListFile(folder.appendingPathComponent("whitelist_optimize"))
    public static let purge = ListFile(folder.appendingPathComponent("purge_paths"))

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    public func entries() throws -> [String] {
        guard exists else { return [] }
        return try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    /// `creating` is only for lists where a missing file and a new one mean the same to Mole.
    /// A new clean list would switch off Mole's default protections.
    public func add(_ entry: String, creating: Bool = false) throws {
        if let why = Self.refusal(entry, pattern: !creating) { throw MoleError(why) }
        guard exists || creating else { throw MoleError("Save Mole's default protections first, then add your own.") }
        if try entries().contains(entry) { return }
        var text = exists ? try String(contentsOf: url, encoding: .utf8) : ""
        if !text.isEmpty, !text.hasSuffix("\n") { text += "\n" }
        try write(text + entry + "\n")
    }

    /// Adds to what Mole must never clean. The first time, Mole's defaults go in too, because a list replaces them.
    public static func protect(_ path: String) throws {
        if let why = refusal(path, pattern: true) { throw MoleError(why) }
        if !clean.exists { try clean.write(Mole.defaultKeeps().joined(separator: "\n") + "\n") }
        try clean.add(path)
    }

    /// Mole skips entries it does not accept, so one of those would look protected and still be deleted.
    /// These are the rules of Mole's `load_mole_whitelist`.
    static func refusal(_ entry: String, pattern: Bool) -> String? {
        let system = ["/System", "/bin", "/sbin", "/usr/bin", "/usr/sbin", "/etc", "/var/db"]
        if !entry.hasPrefix("/") && !entry.hasPrefix("~/") { return "Mole only accepts full paths." }
        if entry.contains("..") || entry.contains("//") || entry.contains("$") || entry != entry.trimmingCharacters(in: .whitespacesAndNewlines) || entry.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            return "Mole cannot keep a path with these characters in its list, so it would not be protected. Add the folder it is in instead."
        }
        // The protected list holds patterns, where these mean something else than themselves.
        if pattern, entry.contains("[") || entry.contains("\\") { return "Mole would read the brackets or backslash in this path as a pattern, so it would not be protected. Add the folder it is in instead." }
        if entry == "/" || system.contains(where: { entry == $0 || entry.hasPrefix($0 + "/") }) { return "Mole does not take system folders in this list. It has its own rules for them." }
        return nil
    }

    public func remove(_ entry: String) throws {
        let kept = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").filter { $0.trimmingCharacters(in: .whitespaces) != entry }
        try write(kept.joined(separator: "\n"))
    }

    /// Written whole and swapped in, so Mole never reads half a list. A link is followed, not replaced.
    func write(_ text: String) throws {
        let target = url.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: target, options: .atomic)
    }
}
