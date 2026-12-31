import Foundation

/// One of Mole's own settings files: a path or name per line, `#` for comments.
/// Comments and order are left as they are.
public struct ListFile: Sendable {
    public let url: URL
    public init(_ url: URL) { self.url = url }

    private static let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config/mole")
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
        guard entry.hasPrefix("/") || entry.hasPrefix("~/"), !entry.contains("\n"), !entry.contains("\r"), !entry.components(separatedBy: "/").contains("..") else {
            throw MoleError("Mole only accepts full paths without \"..\" in them.")
        }
        guard exists || creating else { throw MoleError("Save Mole's default protections first, then add your own.") }
        if try entries().contains(entry) { return }
        var text = exists ? try String(contentsOf: url, encoding: .utf8) : ""
        if !text.isEmpty, !text.hasSuffix("\n") { text += "\n" }
        try write(text + entry + "\n")
    }

    public func remove(_ entry: String) throws {
        let kept = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").filter { $0.trimmingCharacters(in: .whitespaces) != entry }
        try write(kept.joined(separator: "\n"))
    }

    /// Written whole and swapped in, so Mole never reads half a list. A link is followed, not replaced.
    private func write(_ text: String) throws {
        let target = url.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: target, options: .atomic)
    }
}
