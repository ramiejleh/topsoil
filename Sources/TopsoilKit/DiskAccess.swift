import Foundation

/// Whether macOS lets Topsoil, and so the Mole commands it starts, read protected folders.
/// macOS has no question for this, so a few folders it always protects are tried. Trying does not prompt.
public enum DiskAccess: Sendable {
    case on, off, unknown

    private static let folders = [".Trash", "Library/Safari", "Library/Mail", "Library/Messages"]

    public static func check(home: URL = URL(fileURLWithPath: NSHomeDirectory())) -> DiskAccess {
        var blocked = false
        for f in folders {
            guard let dir = opendir(home.appendingPathComponent(f).path) else {
                if errno == EPERM || errno == EACCES { blocked = true }
                continue
            }
            closedir(dir)
            return .on
        }
        return blocked ? .off : .unknown
    }
}

/// Mole remembers folder sizes for a week. These files hold nothing else, so removing them
/// only makes Mole measure again.
public enum Measurements {
    public static let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".cache/mole/analyzer")

    public static func forget(in folder: URL = folder) {
        let fm = FileManager.default
        for f in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        where f.pathExtension != "lock" && (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            try? fm.removeItem(at: f)
        }
    }
}
