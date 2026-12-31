import Foundation

/// What a `--dry-run` printed, as sections and rows. Anything not recognised is kept in `raw`,
/// which the app can always show.
public struct DryRun: Sendable {
    public enum Kind: Sendable { case change, fine, notice, review, unavailable }
    public struct Row: Sendable, Identifiable {
        public let id: Int
        public let kind: Kind
        public let name: String
        public let detail: String
        public let size: String?
        public var children: [String] = []
    }
    public struct Section: Sendable, Identifiable {
        public let id: Int
        public let title: String
        public var rows: [Row] = []
        public var space: Int64 { rows.reduce(0) { $0 + ($1.kind == .change ? $1.size.flatMap(Size.bytes) ?? 0 : 0) } }
    }

    public var sections: [Section] = []
    public var notes: [String] = []
    public var summary: [String] = []
    public let raw: String

    private static let icons: [Character: Kind] = ["○": .change, "→": .change, "•": .change, "✓": .fine, "◎": .notice, "⚠": .notice, "⊙": .review, "-": .unavailable]

    private static let titles: Set = ["Clean Your Mac", "Purge Project Artifacts", "Optimize"]

    public init(_ output: String) {
        raw = Self.plain(output).trimmingCharacters(in: .newlines)
        var next = 0
        var boxed = false
        func id() -> Int { next += 1; return next }

        for line in raw.components(separatedBy: "\n") {
            var text = line.trimmingCharacters(in: .whitespaces)
            if text.isEmpty { continue }
            if text.hasPrefix("=====") { boxed.toggle(); continue }
            if boxed {
                // Command-line hints; the app has buttons for these.
                if !text.contains("--dry-run"), !text.hasPrefix("Detailed file list") { summary.append(text) }
                continue
            }
            let indent = line.prefix { $0 == " " }.count

            if indent == 0, text.hasPrefix("➤ ") { sections.append(Section(id: id(), title: String(text.dropFirst(2)))); continue }
            if indent == 0, text.hasSuffix(":") || text == "Performance diagnosis" { sections.append(Section(id: id(), title: text.hasSuffix(":") ? String(text.dropLast()) : text)); continue }

            var kind: Kind?
            if let first = text.first, let k = Self.icons[first], text.dropFirst().first == " " {
                kind = k
                text = String(text.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            }
            if indent >= 4, kind == nil, let s = sections.indices.last, let r = sections[s].rows.indices.last {
                sections[s].rows[r].children.append(text)
            } else if indent >= 2 || (kind != nil && !sections.isEmpty) {
                if sections.isEmpty { sections.append(Section(id: id(), title: "")) }
                sections[sections.count - 1].rows.append(Self.row(text, kind ?? .change, id()))
            } else if text.uppercased().contains("DRY RUN MODE") || Self.titles.contains(text) {
                continue
            } else if text.hasPrefix("System caches need sudo") {
                notes.append("System caches are not in this scan. They need your admin password.")
            } else if sections.isEmpty {
                notes.append(text.hasPrefix("⚙ ") ? String(text.dropFirst(2)) : text)
            } else {
                summary.append(text)
            }
        }
        // Worked out once, here, because pages ask for these on every redraw.
        let total = summary.lazy.compactMap { $0.firstMatch(of: /Potential space: ([0-9.]+[KMGT]?B)/).flatMap { Size.bytes(String($0.1)) } }.first
        space = total ?? sections.reduce(0) { $0 + $1.space }
        skipped = summary.first { $0.hasPrefix("Skipped in this preview · ") }.map { String($0.dropFirst("Skipped in this preview · ".count)) }
    }

    private static func row(_ text: String, _ kind: Kind, _ id: Int) -> Row {
        // "Mole.dmg      29.9MB | Downloads"
        if let m = text.wholeMatch(of: /(.+?)\s{2,}([0-9.]+[KMGT]?B)(?:\s+\|\s*(.*))?/) {
            return Row(id: id, kind: kind, name: String(m.1), detail: m.3.map(String.init) ?? "", size: String(m.2))
        }
        // "User app cache · 15 items, 246.1MB dry"
        var parts = text.components(separatedBy: " · ")
        parts = parts.map { $0.replacingOccurrences(of: "grant Full Disk Access to your terminal", with: "needs Full Disk Access, see Settings") }
        let name = parts.removeFirst()
        var size: String?
        var detail: [String] = []
        for part in parts {
            var kept: [String] = []
            for bit in part.components(separatedBy: ", ") {
                if size == nil, let m = bit.wholeMatch(of: /(?:would free )?([0-9.]+[KMGT]?B)(?: dry)?/) { size = String(m.1) } else { kept.append(bit) }
            }
            if !kept.isEmpty { detail.append(kept.joined(separator: ", ")) }
        }
        return Row(id: id, kind: kind, name: name, detail: detail.joined(separator: " · "), size: size)
    }

    /// What Mole left out because it was in use. The real run looks again, and takes it if it is closed by then.
    public private(set) var skipped: String?
    /// How much would be freed: Mole's own total where it gives one, else the sum of the rows.
    public private(set) var space: Int64 = 0

    /// How far a clean scan is, from the step it is in. Each number is the share of the time that
    /// has usually passed when Mole reaches that step.
    public static func cleanProgress(_ step: String?) -> Double {
        ["App caches": 0.14, "Browsers": 0.23, "Cloud & Office": 0.24, "Developer tools": 0.25, "Apps & utilities": 0.59, "Virtualization": 0.67, "Application Support": 0.68,
         "App leftovers": 0.69, "Apple Silicon updates": 0.71, "Device backups & firmware": 0.72, "Time Machine": 0.73, "Large files": 0.74, "Project artifacts": 0.97][step ?? ""] ?? 0.03
    }

    /// Without colours and cursor moves.
    static func plain(_ text: String) -> String {
        text.replacing(/\x{1B}\[[0-9;?]*[A-Za-z]/, with: "").replacingOccurrences(of: "\r", with: "")
    }
}

/// The path list `mo clean --dry-run` leaves behind.
public struct Candidate: Sendable, Identifiable {
    public let path, size, section: String
    /// False means the user looks at it before Clean is unlocked. What a removed app left behind may be
    /// all that is left of someone's work, so there a folder's name proves nothing.
    public let isClearlyCache: Bool
    public let owner: Owner
    /// Nil when the size is already part of another path in the list.
    public let bytes: Int64?

    init(path: String, size: String, section: String) {
        self.path = path
        self.size = size
        self.section = section
        isClearlyCache = section != "App leftovers" && Owner.isClearlyCache(path)
        owner = isClearlyCache ? .caches : Owner(path: path)
        bytes = Size.bytes(size)
    }
    public var id: String { path }

    public static let file = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config/mole/clean-list.txt")

    /// Whether the list can be the one of a scan that found this much. An empty or half-written list
    /// must never pass for "nothing to look at".
    public static func covers(_ list: [Candidate], _ space: Int64) -> Bool { list.reduce(0) { $0 + ($1.bytes ?? 0) } * 2 >= space }

    public static func read(_ text: String) -> [Candidate] {
        var seen = Set<String>(), section = ""
        return text.components(separatedBy: "\n").compactMap { line in
            if line.hasPrefix("=== "), line.hasSuffix(" ==="), line.count > 8 { section = String(line.dropFirst(4).dropLast(4)); return nil }
            guard line.hasPrefix("/") else { return nil }
            let at = line.range(of: "  # ", options: .backwards)
            let path = String(at.map { line[..<$0.lowerBound] } ?? line[...])
            return seen.insert(path).inserted ? Candidate(path: path, size: at.map { String(line[$0.upperBound...]) } ?? "", section: section) : nil
        }
    }
}
