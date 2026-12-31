import CoreGraphics
import Foundation

/// Whose a file or folder is, decided only by where it sits on the disk.
public enum Owner: String, CaseIterable, Sendable, Identifiable {
    case you, apps, caches, system
    public var id: String { rawValue }

    /// Folders in ~/Library that hold things you made or saved yourself.
    private static let yours: Set = ["Mobile Documents", "CloudStorage", "Mail", "Messages", "Photos", "Fonts", "Shortcuts", "Calendars", "Contacts", "Keychains", "Reminders"]
    /// Folders in ~/Library where apps keep their data. Apart from these and `yours`, it is macOS's own.
    private static let appPlaces: Set = ["Application Support", "Containers", "Group Containers", "Application Scripts", "Android", "Developer", "pnpm", "Python", "HTTPStorages",
                                         "WebKit", "Preferences", "Saved Application State", "LaunchAgents", "Services", "Java", "PreferencePanes", "Internet Plug-Ins"]
    private static let cacheNames: Set = ["Caches", "Cache", ".cache", "Logs", "DerivedData", "CachedData", "Code Cache", "GPUCache", "_cacache"]
    /// Hidden, but written by you or worth as much as your files.
    private static let yourHidden: Set = [".Trash", ".ssh", ".gnupg", ".secrets", ".gitconfig", ".zshrc", ".zprofile", ".bashrc", ".bash_profile"]

    /// Strict on purpose: only true when the path itself says it is a cache, a log or temporary.
    /// Whatever Mole wants to clean beyond that is shown to the user first.
    public static func isClearlyCache(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        let inHome = path.hasPrefix(home + "/")
        // Never judged by the user's own name, or by a word inside a longer one: "Geocaching" is no cache.
        let parts = (inHome ? path.dropFirst(home.count) : path[...]).split(separator: "/")
        if parts.contains(where: { $0.lowercased().hasPrefix(".trash") }) { return false }
        // In your own folders, only what tools write under names of their own.
        if Owner(path: path, home: home) == .you { return parts.contains { toolCaches.contains($0.lowercased()) || $0.hasPrefix(".zcompdump") } || path.hasSuffix(".pyc") }
        let temp = parts.first == "private" ? parts.dropFirst() : parts[...]
        if temp.count > 5, temp.starts(with: ["var", "folders"]), ["C", "T"].contains(temp[temp.startIndex + 4]) { return true }
        return parts.contains(where: isCacheName)
    }

    private static let toolCaches: Set = ["__pycache__", ".pytest_cache", ".ruff_cache", ".mypy_cache"]
    private static let plainCaches: Set = ["cache", "caches", "cacache", "_cacache", "cacheddata", "cachedextensions", "cachedextensionvsixs", "cachedprofiles", "cachedprofilesdata", "cachedconfigurations",
                                           "log", "logs", "tmp", "temp", "temporaryitems", "crashreporter", "crashreports", "crash reports", "diagnosticreports", "deriveddata", "crashpad"]

    /// Plain string work, not a regular expression: this runs for a thousand files at a time.
    private static func isCacheName(_ name: Substring) -> Bool {
        let low = name.lowercased()
        if plainCaches.contains(low) || low.hasPrefix(".zcompdump") || low.hasSuffix(".pyc") || low.hasSuffix(".log") || low.contains(".log.") { return true }
        // "GPUCache", "component_crx_cache" and "Code Cache", but not "geocache".
        for ending in ["cache", "caches"] where low.hasSuffix(ending) && name.count > ending.count {
            let word = name.suffix(ending.count), before = name.dropLast(ending.count).last!
            if " ._-".contains(before) || word.first == "C" { return true }
        }
        return false
    }

    public init(path: String, cleanable: Bool = false, home: String = NSHomeDirectory()) {
        let inHome = path.hasPrefix(home + "/")
        let parts = (inHome ? String(path.dropFirst(home.count)) : path).split(separator: "/").map(String.init)
        guard let first = parts.first else { self = inHome || path == home ? .you : .system; return }

        if inHome {
            let library = first == "Library"
            if Self.yourHidden.contains(first) || library && parts.count > 1 && Self.yours.contains(parts[1]) { self = .you; return }
            if cleanable || parts.contains(where: { Self.cacheNames.contains($0) }) && (library || first.hasPrefix(".")) { self = .caches; return }
            if library {
                guard parts.count > 1 else { self = .apps; return }
                if parts.dropFirst().contains(where: { $0.hasPrefix("com.apple.") || $0.hasPrefix("group.com.apple.") }) { self = .system; return }
                self = Self.appPlaces.contains(parts[1]) || parts[1].hasPrefix("org.") ? .apps : .system
                return
            }
            if first == "Applications" || first.hasPrefix(".") { self = .apps; return }
            self = .you
            return
        }
        if cleanable { self = .caches; return }
        switch first {
        case "Applications", "opt": self = .apps
        case "Users", "Volumes": self = .you
        case "usr": self = parts.count > 1 && parts[1] == "local" ? .apps : .system
        case "Library": self = parts.count > 1 && ["Application Support", "Java", "Fonts"].contains(parts[1]) ? .apps : parts.count > 1 && Self.cacheNames.contains(parts[1]) ? .caches : .system
        default: self = .system
        }
    }
}

public struct DiskItem: Sendable, Identifiable {
    public let name, path: String
    public let size: Int64
    public let isFolder, partial: Bool
    public let owner: Owner
    public var id: String { path }

    public init(_ e: Analysis.Entry) {
        // "HUAQ24HBR6.dev.orbstack": the first part is only the developer's number.
        name = e.name.wholeMatch(of: /(?:[A-Z0-9]{10}|group)\.(.+)/).map { String($0.1) } ?? (e.name.hasSuffix(".app") ? String(e.name.dropLast(4)) : e.name)
        path = e.path
        size = max(e.size, 0)
        isFolder = e.isDir == true
        partial = e.scanStatus != nil && e.scanStatus != "complete"
        owner = Owner(path: e.path, cleanable: e.cleanable == true)
    }
}

/// One place, measured: the whole Mac, or a folder.
public struct DiskReport: Sendable {
    public let items: [DiskItem]
    public let files: [Analysis.File]
    /// Only for the whole Mac.
    public var capacity: Int64?
    public var used: Int64?

    public var total: Int64 { items.reduce(0) { $0 + $1.size } }
    public func total(_ o: Owner) -> Int64 { items.reduce(0) { $1.owner == o ? $0 + $1.size : $0 } }
    /// Used space that no measured folder accounts for: macOS itself, snapshots, closed folders.
    public var unmeasured: Int64 { max((used ?? 0) - total, 0) }

    public init(_ a: Analysis) {
        items = (a.entries ?? []).map(DiskItem.init).filter { $0.size > 0 }.sorted { $0.size > $1.size }
        files = a.largeFiles ?? []
    }

    /// The whole Mac, from separate scans. A folder that was itself scanned is replaced by what is in it.
    public init(parts: [Analysis], capacity: Int64?, used: Int64?) {
        let opened = Set(parts.map(\.path))
        items = parts.flatMap { $0.entries ?? [] }.filter { !opened.contains($0.path) }.map(DiskItem.init).filter { $0.size > 0 }.sorted { $0.size > $1.size }
        var seen = Set<String>()
        files = Array(parts.flatMap { $0.largeFiles ?? [] }.sorted { $0.size > $1.size }.filter { seen.insert($0.path).inserted }.prefix(20))
        self.capacity = capacity
        self.used = used
    }

    public static func wholeMac() async throws -> DiskReport {
        let home = NSHomeDirectory(), library = home + "/Library"
        let places = [home, library, library + "/Application Support", library + "/Group Containers", library + "/Containers", "/Applications", "/Library", "/opt", "/usr/local", "/Users/Shared"]
        async let status = Mole.json(Status.self, ["status", "--json"])
        let parts = try await Mole.jsonLines(Analysis.self, ["analyze", "--json"] + places.filter { FileManager.default.fileExists(atPath: $0) })
        let disk = try? await status.disks?.first { $0.mount == "/" }
        return DiskReport(parts: parts, capacity: disk?.total, used: disk?.used)
    }

    public static func folder(_ path: String) async throws -> DiskReport {
        DiskReport(try await Mole.json(Analysis.self, ["analyze", "--json", path]))
    }
}

/// Rectangles whose areas match the values, kept as close to square as possible
/// (Bruls, Huizing and van Wijk's "squarified" layout). Values must be sorted, largest first.
public enum Treemap {
    public static func layout(_ values: [Double], in rect: CGRect) -> [CGRect] {
        let sum = values.reduce(0, +)
        guard sum > 0, rect.width > 0, rect.height > 0 else { return values.map { _ in .zero } }
        let scale = rect.width * rect.height / sum
        let areas = values.map { $0 * scale }
        var out: [CGRect] = [], free = rect, i = 0

        func worst(_ row: ArraySlice<Double>, _ side: Double) -> Double {
            let s = row.reduce(0, +)
            guard s > 0, let big = row.first, let small = row.last, small > 0 else { return .infinity }
            return max(side * side * big / (s * s), s * s / (side * side * small))
        }
        while i < areas.count {
            let side = min(free.width, free.height)
            var end = i + 1
            while end < areas.count, worst(areas[i...end], side) <= worst(areas[i..<end], side) { end += 1 }
            let row = areas[i..<end], s = row.reduce(0, +)
            let thick = side > 0 ? s / side : 0
            var at = 0.0
            for a in row {
                let long = thick > 0 ? a / thick : 0
                out.append(free.width >= free.height
                    ? CGRect(x: free.minX, y: free.minY + at, width: thick, height: long)
                    : CGRect(x: free.minX + at, y: free.minY, width: long, height: thick))
                at += long
            }
            if free.width >= free.height { free.origin.x += thick; free.size.width = max(free.width - thick, 0) }
            else { free.origin.y += thick; free.size.height = max(free.height - thick, 0) }
            i = end
        }
        return out
    }
}
