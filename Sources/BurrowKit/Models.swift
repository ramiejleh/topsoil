import Foundation

public struct Status: Decodable, Sendable {
    public struct Hardware: Decodable, Sendable { public let model, cpuModel, totalRam, diskSize, osVersion: String? }
    public struct CPU: Decodable, Sendable { public let usage: Double; public let perCore: [Double]?; public let load1: Double? }
    public struct Memory: Decodable, Sendable { public let used, total: Int64; public let usedPercent: Double; public let swapUsed: Int64?; public let pressure: String? }
    public struct Disk: Decodable, Sendable { public let mount: String; public let used, total: Int64; public let usedPercent: Double; public let external: Bool? }
    public struct DiskIO: Decodable, Sendable { public let readRate, writeRate: Double }
    public struct Network: Decodable, Sendable { public let name: String; public let rxRateMbs, txRateMbs: Double; public let ip: String? }
    public struct Battery: Decodable, Sendable { public let percent: Double; public let status, timeLeft, health: String?; public let cycleCount, capacity: Int? }
    public struct Proc: Decodable, Sendable, Identifiable { public let pid: Int; public let name: String; public let cpu: Double; public let memoryBytes: Int64?; public var id: Int { pid } }

    public let uptime: String?
    public let healthScore: Int
    public let healthScoreMsg: String?
    public let hardware: Hardware?
    public let cpu: CPU
    public let memory: Memory
    public let disks: [Disk]?
    public let diskIo: DiskIO?
    public let network: [Network]?
    public let batteries: [Battery]?
    public let topProcesses: [Proc]?
    public let trashSize: Int64?
    public let trashApprox: Bool?
}

public struct InstalledApp: Decodable, Sendable, Identifiable, Hashable {
    public let name, bundleId, source, uninstallName, path, size: String
    public var id: String { path }
    public var bytes: Int64 { Size.bytes(size) ?? 0 }
    public var maker: String { bundleId.hasPrefix("com.apple.") ? "Apple" : source }
}

public struct Analysis: Decodable, Sendable {
    public struct Entry: Decodable, Sendable, Identifiable {
        public let scanStatus: String?
        public let name, path: String
        public let size: Int64
        public let isDir: Bool?
        public let insight, cleanable: Bool?
        public var id: String { path }
    }
    public struct File: Decodable, Sendable, Identifiable { public let name, path: String; public let size: Int64; public var id: String { path } }
    public let scanStatus: String?
    public let path: String
    public let totalSize: Int64?
    public let entries: [Entry]?
    public let largeFiles: [File]?
}

public struct History: Decodable, Sendable {
    public struct Session: Decodable, Sendable { public let command, startedAt, endedAt, size: String?; public let items: Count? }
    public struct Deletion: Decodable, Sendable { public let timestamp, mode, status, path: String?; public let sizeKb: Count? }
    /// Mole writes some counts as numbers and may write others as text.
    public struct Count: Decodable, Sendable {
        public let value: Int64
        public init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let n = try? c.decode(Int64.self) { value = n } else { value = Int64((try? c.decode(String.self)) ?? "") ?? 0 }
        }
    }
    public let sessions: [Session]
    public let deletions: [Deletion]
}

public enum Size {
    /// Reads Mole's own sizes, such as "752.0MB". Mole counts in thousands.
    public static func bytes(_ text: String) -> Int64? {
        let number = text.prefix { $0.isASCII && $0.isNumber || $0 == "." }
        let unit: Double
        switch text.dropFirst(number.count).trimmingCharacters(in: .whitespaces) {
        case "B": unit = 1
        case "KB": unit = 1e3
        case "MB": unit = 1e6
        case "GB": unit = 1e9
        case "TB": unit = 1e12
        default: return nil
        }
        guard number.first != ".", number.last != ".", let n = Double(number) else { return nil }
        return Int64(n * unit)
    }
    /// Mole's own size, written the way the rest of the app writes sizes.
    public static func text(_ mole: String) -> String { bytes(mole).map(text) ?? mole }
    public static func text(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
}
