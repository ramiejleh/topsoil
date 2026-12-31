import Foundation

/// One of Mole's own lists to choose from, as it stands on a terminal screen.
public struct ChooserScreen: Equatable, Sendable {
    public struct Row: Equatable, Sendable { public let focused, ticked: Bool; public let text: String }
    public let rows: [Row]
    /// How many there are in all, which can be more than fit, and how many are ticked.
    public let total, picked: Int
    /// Where the marker is in the whole list, counted from 0, when Mole says so.
    public let position: Int?
    public var focused: Int? { rows.firstIndex(where: \.focused) }

    private static let titles = ["Select apps to slim", "Select Installers to Remove", "Select Artifacts to Purge"]

    /// Nil when there is no complete list on the screen.
    public init?(_ lines: [String]) {
        guard let top = lines.firstIndex(where: { l in Self.titles.contains { l.hasPrefix($0) } }), let foot = lines.lastIndex(where: { $0.contains("Enter") }), foot > top else { return nil }
        rows = lines[top..<foot].compactMap { l in
            let focused = l.hasPrefix("➤ ")
            guard focused || l.hasPrefix("  "), let box = l.dropFirst(2).first, box == "○" || box == "●", l.dropFirst(3).first == " " else { return nil }
            return Row(focused: focused, ticked: box == "●", text: String(l.dropFirst(4)).trimmingCharacters(in: .whitespaces))
        }
        let head = lines[top] + " " + (top + 1 < lines.count ? lines[top + 1] : "")
        guard rows.count(where: \.focused) == 1, let p = head.firstMatch(of: #/([0-9]+)(?:/([0-9]+))? selected/#), let n = Int(p.1) else { return nil }
        let at = head.firstMatch(of: #/\[([0-9]+)/([0-9]+)\]/#)
        picked = n
        position = at.flatMap { Int($0.1) }.map { $0 - 1 }
        total = at.flatMap { Int($0.2) } ?? p.2.flatMap { Int($0) } ?? rows.count
    }

    /// How many things Mole asks about in its last question, or nil while it does not ask.
    public static func asks(_ text: String) -> Int? {
        guard let last = text.components(separatedBy: "\n").last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }), last.contains("Enter confirm"),
              let m = last.firstMatch(of: #/(?:Slim|Delete|Remove) ([0-9]+) [a-z]/#) else { return nil }
        return Int(m.1)
    }
    public static func foundNothing(_ text: String) -> Bool {
        ["No apps with Intel code", "No installer files", "No old project artifacts", "No artifacts found"].contains { text.contains($0) }
    }
    public static func freed(_ text: String) -> Int64? { text.firstMatch(of: /(?:freed:?|free|approximately:) ([0-9.]+[KMGT]?B)/).flatMap { Size.bytes(String($0.1)) } }
}

/// One thing to choose, in words for the user.
public struct Pick: Identifiable, Equatable, Sendable {
    public let id: Int
    /// Mole's row, to find it back.
    public let row: String
    public let name, detail: String
    public let bytes: Int64?
    /// Mole's own advice: it leaves what was used lately unticked.
    public let ticked: Bool
    /// In a synced folder, so deleting it here deletes it on other devices too.
    public let cloud: Bool

    public init(id: Int, row: String, ticked: Bool) {
        self.id = id
        self.row = row
        self.ticked = ticked
        var parts = row.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }
        var first = parts.removeFirst()
        let project = ["─ ", "├ ", "┌ ", "└ "].contains { first.hasPrefix($0) }
        if project { first = String(first.dropFirst(2)) }
        cloud = first.hasPrefix("[cloud]")
        if cloud { first = first.dropFirst(7).trimmingCharacters(in: .whitespaces) }
        let words = first.split(separator: " ")
        let size = words.last.map(String.init) ?? ""
        bytes = Size.bytes(size)
        if words.count > 1, bytes != nil || size == "unknown" { first = first.dropLast(size.count).trimmingCharacters(in: .whitespaces) }
        name = project ? (first as NSString).lastPathComponent : first
        detail = ((project ? [first] : []) + parts.compactMap(Self.age) + (cloud ? ["in a cloud folder"] : [])).joined(separator: ", ")
    }

    /// Mole's short ages, such as 4mo, in words. An unknown age says nothing.
    private static func age(_ s: String) -> String? {
        switch s {
        case "unknown": return nil
        case "<1d": return "used today"
        case "<7d": return "used this week"
        default: break
        }
        guard let m = s.wholeMatch(of: /([0-9]+)(d|mo|y)/), let unit = ["d": "day", "mo": "month", "y": "year"][String(m.2)] else { return s }
        return "not used for \(m.1) \(unit)\(m.1 == "1" ? "" : "s")"
    }
}
