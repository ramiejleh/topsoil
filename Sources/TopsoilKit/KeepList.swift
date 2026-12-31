import Foundation

/// Lends Mole a longer list of things to leave alone, for the length of one clean. Afterwards the
/// user's own list is back as it was. If Topsoil stops halfway, too much is kept, never too little,
/// and the next start puts the list back.
public struct KeepList: Sendable {
    let list: ListFile
    let note: URL
    let defaults: @Sendable () throws -> [String]
    private struct Note: Codable { let before: String?; let lent: String }

    init(list: ListFile, note: URL, defaults: @escaping @Sendable () throws -> [String]) { self.list = list; self.note = note; self.defaults = defaults }
    public static let clean = KeepList(list: .clean, note: ListFile.folder == ListFile.realFolder
        ? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/Topsoil/lent-list.json")
        : ListFile.folder.appendingPathComponent("lent-list.json"), defaults: { try Mole.defaultKeeps() })

    /// Places that hold more than caches. Mole passes them over while their app is open, so a scan may not
    /// have shown them, and the app may be closed by the time of the clean.
    static let always = ["Archives", "Products", "iOS DeviceSupport", "watchOS DeviceSupport", "tvOS DeviceSupport", "visionOS DeviceSupport"].map { "\(NSHomeDirectory())/Library/Developer/Xcode/\($0)" }
        + ["\(NSHomeDirectory())/Library/Developer/CoreSimulator"]
    public static let trash = "\(NSHomeDirectory())/.Trash"

    public func lend(_ paths: [String]) throws {
        try giveBack()
        let before = list.exists ? try String(contentsOf: list.url, encoding: .utf8) : nil
        // A list of one's own replaces Mole's defaults, so without one they have to be in here too.
        var text = try before ?? defaults().joined(separator: "\n")
        if !text.isEmpty, !text.hasSuffix("\n") { text += "\n" }
        text += try Set((paths + Self.always).map(Self.accepted)).sorted().joined(separator: "\n") + "\n"
        try FileManager.default.createDirectory(at: note.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(Note(before: before, lent: text)).write(to: note, options: .atomic)
        try list.write(text)
    }

    public func giveBack() throws {
        guard let data = try? Data(contentsOf: note) else { return }
        let n = try JSONDecoder().decode(Note.self, from: data)
        // Changed by someone else in the meantime: then it is theirs, and stays.
        if list.exists, try String(contentsOf: list.url, encoding: .utf8) == n.lent {
            if let before = n.before { try list.write(before) } else { try FileManager.default.removeItem(at: list.url) }
        }
        try FileManager.default.removeItem(at: note)
    }

    /// Mole passes over entries it cannot read. Then the folder around it is kept instead.
    static func accepted(_ path: String) throws -> String {
        var p = path
        while ListFile.refusal(p, pattern: true) != nil {
            p = (p as NSString).deletingLastPathComponent
            if p.isEmpty || p == "/" { throw MoleError("Topsoil could not make sure that \(path) is kept, so nothing was cleaned.") }
        }
        return p
    }
}

/// What the simple clean shows and does: only what is plainly junk. The rest is kept.
public struct Junk: Sendable {
    public struct Group: Sendable, Identifiable { public let name: String; public let bytes: Int64; public var id: String { name } }
    public let groups: [Group]
    public let bytes, trash: Int64
    /// Everything Mole would delete that is not plainly junk.
    public let kept: [String]

    public init(_ list: [Candidate]) {
        var sums: [String: Int64] = [:], bin: Int64 = 0, kept: [String] = []
        for c in list {
            if c.path.hasPrefix(KeepList.trash + "/") { bin += c.bytes ?? 0 } else if c.isClearlyCache { sums[Self.name(c.section), default: 0] += c.bytes ?? 0 } else { kept.append(c.path) }
        }
        groups = sums.filter { $0.value > 0 }.map { Group(name: $0.key, bytes: $0.value) }.sorted { $0.bytes > $1.bytes }
        bytes = groups.reduce(0) { $0 + $1.bytes }
        trash = bin
        self.kept = kept
    }

    public static func name(_ section: String) -> String {
        switch section {
        case "Browsers": "Web browsers"
        case "Developer tools", "Project artifacts", "Virtualization": "Developer tools"
        case "User essentials", "App caches", "Cloud & Office", "Apps & utilities", "Application Support": "Temporary app files"
        default: "Other temporary files"
        }
    }

    /// What Mole says it removed.
    public static func removed(_ text: String) -> Int64? { text.firstMatch(of: /Removed: ([0-9.]+[KMGT]?B)/).flatMap { Size.bytes(String($0.1)) } }
}
