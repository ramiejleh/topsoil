import Foundation
import Testing
@testable import TopsoilKit

@Suite struct PreviewTests {
    @Test func clean() {
        let p = DryRun("""

        Clean Your Mac

        Dry Run Mode, Preview only, no deletions

        ◎ System caches need sudo, run sudo -v && mo clean --dry-run for full preview

        ⚙ Apple Silicon | Free space: 151.24GB

        ➤ User essentials
          → User app cache · 15 items, 246.1MB dry
          ◎ Trash · skipped, grant Full Disk Access to your terminal

        ➤ Browsers
          ✓ Nothing to clean

        ➤ Developer tools
          → npm cache · would clean
          → Python bytecode cache · strain · 3 dirs, 934KB dry, 2 skipped
          → Homebrew cleanup · would free 383.3MB
            lz4 1.10.0 · 768.9KB
            ruby 4.0.6_1 · 59.4MB

        ➤ Large files
          ⊙ OrbStack data · 50.14GB · ~/Library/data
          ⊙ Docker storage · Images 37.68GB, 31.15GB reclaimable
          Kept for you to review · mo analyze <path>

        ======================================================================
        Dry run complete - no changes made
        Potential space: 3.46GB · 125 items
        ======================================================================
        """)
        #expect(p.sections.map(\.title) == ["User essentials", "Browsers", "Developer tools", "Large files"])
        #expect(p.notes == ["System caches are not in this scan. They need your admin password.", "Apple Silicon | Free space: 151.24GB"])
        let user = p.sections[0].rows
        #expect(user[0].name == "User app cache" && user[0].size == "246.1MB" && user[0].detail == "15 items")
        #expect(user[1].kind == .notice && user[1].size == nil && user[1].detail == "skipped, needs Full Disk Access, see Settings")
        let dev = p.sections[2].rows
        #expect(dev[1].size == "934KB" && dev[1].detail == "strain · 3 dirs, 2 skipped")
        #expect(dev[2].size == "383.3MB" && dev[2].children.count == 2)
        #expect(p.sections[3].rows[0].size == "50.14GB" && p.sections[3].rows[0].kind == .review)
        // A total inside a sentence is not the row's size.
        #expect(p.sections[3].rows[1].size == nil)
        #expect(p.summary == ["Dry run complete - no changes made", "Potential space: 3.46GB · 125 items"])
    }

    @Test func columns() {
        let slim = DryRun("○ DRY RUN MODE, No apps will be changed\n\n  UTM                  499.5MB\n  Brave Browser         10.3MB\n\n15 apps, 1.05GB of Intel code\n")
        #expect(slim.sections[0].rows.map(\.name) == ["UTM", "Brave Browser"])
        #expect(slim.sections[0].rows[1].size == "10.3MB")
        #expect(slim.summary == ["15 apps, 1.05GB of Intel code"])
        let installers = DryRun("  Mole.dmg                                   29.9MB | Downloads \n")
        #expect(installers.sections[0].rows[0].detail == "Downloads" && installers.sections[0].rows[0].size == "29.9MB")
    }

    @Test func uninstall() {
        let p = DryRun("\u{1B}[2J\u{1B}[H◎ Matched 1 app(s):\n1. Applite           16.5MB  |  Last: 3m ago\n\n\nFiles to be removed:\n◎ Applite [Brew] · 17.1MB\n  ✓ /Applications/Applite.app · 16.5MB\n\nPersonal data to remove:\n  ✓ ~/Library/Preferences/dev.aerolite.Applite.plist · 4KB\n\nDry run complete; the list above is the plan and no apps were removed.")
        #expect(p.sections.map(\.title).suffix(2) == ["Files to be removed", "Personal data to remove"])
        #expect(p.sections.last?.rows.first?.size == "4KB")
        #expect(!p.raw.contains("\u{1B}"))
    }

    @Test func nothingToDo() {
        let p = DryRun("○ DRY RUN MODE, No project artifacts will be removed\n\nPurge Project Artifacts\n\n✓ No old project artifacts to clean\n")
        #expect(p.sections.isEmpty && p.notes == ["No old project artifacts to clean"])
    }

    @Test func candidates() {
        let c = Candidate.read("# x\n\n=== User ===\n/Users/me/Library/Caches/a  # 3.4MB\n/Users/me/b # c  # 0B\n/Users/me/b # c  # 0B\n")
        #expect(c.map(\.path) == ["/Users/me/Library/Caches/a", "/Users/me/b # c"])
        #expect(c[0].size == "3.4MB")
    }

    @Test func sizes() {
        #expect(Size.bytes("752.0MB") == 752_000_000)
        #expect(Size.bytes("0B") == 0)
        #expect(Size.bytes("--") == nil)
    }
}

@Suite struct ProgressTests {
    /// The scan is read again each time Mole prints more, so half an answer must already make sense.
    @Test func halfAScanCounts() {
        let p = DryRun("Clean Your Mac\n\n➤ User essentials\n  → User app cache · 15 items, 246.1MB dry\n\n➤ App caches\n  → Wallpaper cache · 1.5MB dry\n  → Broken li")
        #expect(p.sections.last?.title == "App caches" && p.space == 247_600_000)
    }
    @Test func saysWhatWasInUse() {
        #expect(DryRun("➤ A\n  → x · 1MB dry\n=====\nPotential space: 1MB · 1 items\nSkipped in this preview · Gradle, Xcode\n=====").skipped == "Gradle, Xcode")
    }
    @Test func progressNeverStartsFinished() { #expect(DryRun.cleanProgress(nil) < 0.1 && DryRun.cleanProgress("Something new") < 0.1 && DryRun.cleanProgress("Large files") < 1) }
    @Test func outputArrivesInParts() async throws {
        guard Mole.path != nil else { return }
        let box = Box()
        let out = try await Mole.run(["purge", "--dry-run"]) { box.set($0) }
        #expect(out.code == 0 && box.text == out.text && !out.text.isEmpty)
    }
    private final class Box: @unchecked Sendable { private let lock = NSLock(); private var t = ""; func set(_ s: String) { lock.withLock { t = s } }; var text: String { lock.withLock { t } } }
}

@Suite struct ListFileTests {
    private func file(_ text: String?) throws -> ListFile {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("topsoil-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("list")
        if let text { try Data(text.utf8).write(to: url) }
        return ListFile(url)
    }

    @Test func keepsCommentsAndOrder() throws {
        let f = try file("# Mole\n# format: 2\n/a/*\n~/b")
        try f.add("/c d")
        try f.add("/c d")
        #expect(try f.entries() == ["/a/*", "~/b", "/c d"])
        try f.remove("/a/*")
        #expect(try String(contentsOf: f.url, encoding: .utf8) == "# Mole\n# format: 2\n~/b\n/c d\n")
    }

    @Test func neverCreatesACleanListOnItsOwn() throws {
        let f = try file(nil)
        #expect(throws: MoleError.self) { try f.add("/a") }
        #expect(!f.exists)
        try f.add("/a", creating: true)
        #expect(try f.entries() == ["/a"])
    }

    @Test func refusesBadPaths() throws {
        let f = try file("")
        for bad in ["a", "/a/../b", "/a\n/b", "/a/b..c", "/a//b", "/a/b ", "/a/\u{7}b", "/a/[x]", "/a\\b", "/System/x", "/"] { #expect(throws: MoleError.self) { try f.add(bad) } }
    }

    @Test func followsALink() throws {
        let f = try file("/a\n")
        let link = f.url.deletingLastPathComponent().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: f.url)
        try ListFile(link).add("/b")
        #expect(try f.entries() == ["/a", "/b"])
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != nil)
    }
}

@Suite struct DiskTests {
    @Test(arguments: [
        ("/Users/me/Personal", Owner.you), ("/Users/me/Documents/Library/Caches", .you), ("/Users/me/.ssh", .you), ("/Users/me/Library/Mobile Documents", .you),
        ("/Users/me/.android", .apps), ("/Users/me/Applications", .apps), ("/Applications/Xcode.app", .apps), ("/opt/homebrew", .apps),
        ("/Users/me/Library/Application Support/Steam", .apps), ("/Users/me/Library/Group Containers/HUAQ24HBR6.dev.orbstack", .apps),
        ("/Users/me/Library/Caches/zen", .caches), ("/Users/me/.cache", .caches), ("/Library/Caches", .caches),
        ("/Users/me/Library/Group Containers/group.com.apple.SiriTTS", .system), ("/Users/me/Library/Biome", .system), ("/Library/Updates", .system), ("/System", .system), ("/usr/bin", .system),
        ("/Users/meow/x", .you),
    ])
    func owner(path: String, expected: Owner) { #expect(Owner(path: path, home: "/Users/me") == expected) }

    @Test(arguments: [
        ("/Users/me/Library/Caches/zen", true), ("/Users/me/Library/Application Support/Notion/Partitions/notion/Cache/Cache_Data", true),
        ("/Users/me/.npm/_cacache/content-v2", true), ("/Users/me/Library/Logs/Claude/main.log", true), ("/var/folders/9/C/clang/ModuleCache", true),
        ("/Users/me/Personal/game/__pycache__", true), ("/Users/me/.zcompdump", true),
        ("/Users/me/.Trash/cache", false), ("/Users/me/Documents/Caches", false), ("/Users/me/Documents/logs/diary.log", false),
        ("/Users/me/Library/Application Support/OldApp", false), ("/Users/me/Library/Developer/Xcode/Products/com.me.app", false),
        ("/Users/me/Library/Application Support/Blog/posts", false), ("/Users/me/Library/Application Support/Templates", false),
        ("/Users/me/Library/Application Support/Geocaching/finds", false), ("/Users/me/Library/Application Support/geocache", false), ("/Users/me/.ssh/cache", false),
        ("/Users/me/Library/Mail/Caches", false), ("/Users/me/Library/Application Support/Code/CachedExtensionVSIXs/x", true), ("/Users/me/Library/Application Support/B/GPUCache", true),
        ("/Users/me/Library/Application Support/B/component_crx_cache/6bf", true), ("/private/var/folders/98/ab/C/com.x", true),
    ])
    func strictCacheRule(path: String, expected: Bool) { #expect(Owner.isClearlyCache(path, home: "/Users/me") == expected) }

    /// This once took 5 seconds for a real scan, on every click.
    @Test func judgingAThousandFilesIsQuick() {
        let text = (0..<1200).map { "/Users/me/Library/Application Support/BraveSoftware/Brave-Browser/component_crx_cache/part\($0)/data  # 1.2MB" }.joined(separator: "\n")
        let time = ContinuousClock().measure { #expect(Candidate.read(text).count == 1200) }
        #expect(time < .milliseconds(500))
    }

    @Test func aUserNamedCacheIsNotACache() { #expect(!Owner.isClearlyCache("/Users/cache/Library/Application Support/OldApp", home: "/Users/cache")) }

    @Test func leftoversAreAlwaysLookedAt() {
        let c = Candidate.read("=== App leftovers ===\n/Users/me/Library/Caches/com.old.app  # 2KB\n=== Browsers ===\n/x/Library/Caches/b  # 1KB\n")
        #expect(!c[0].isClearlyCache)
    }

    @Test func anIncompleteListIsNotTrusted() {
        let c = Candidate.read("/a/Cache  # 3MB\n")
        #expect(Candidate.covers(c, 3_000_000) && Candidate.covers([], 0) && !Candidate.covers([], 5_000) && !Candidate.covers(c, 3_000_000_000))
    }

    @Test func candidatesKeepTheirSection() {
        let c = Candidate.read("=== Developer tools ===\n/a/Caches/x  # 199.7MB, counted under /a\n/b  # 2KB\n")
        #expect(c.map(\.section) == ["Developer tools", "Developer tools"] && c[0].bytes == nil && c[1].bytes == 2000)
    }

    @Test func moleDecidesWhatIsACache() { #expect(Owner(path: "/Users/me/.gradle", cleanable: true, home: "/Users/me") == .caches) }

    @Test func openedFoldersAreNotCountedTwice() throws {
        let parts = try [
            #"{"path":"/h","entries":[{"name":"Library","path":"/h/Library","size":90},{"name":"a","path":"/h/a","size":10}]}"#,
            #"{"path":"/h/Library","entries":[{"name":"HUAQ24HBR6.dev.orbstack","path":"/h/Library/x","size":80,"is_dir":true,"scan_status":"partial"}]}"#,
        ].map { try Mole.decode(Analysis.self, Data($0.utf8)) }
        let r = DiskReport(parts: parts, capacity: 200, used: 120)
        #expect(r.items.map(\.name) == ["dev.orbstack", "a"] && r.items[0].partial)
        #expect(r.total == 90 && r.unmeasured == 30)
    }

    @Test func treemapFillsTheSpace() {
        let values = [49.0, 29, 23, 9, 8, 4, 3, 2, 2, 1, 0.5], box = CGRect(x: 10, y: 20, width: 700, height: 400)
        let r = Treemap.layout(values, in: box)
        let unit = 700.0 * 400 / values.reduce(0, +)
        #expect(r.count == values.count)
        for (v, t) in zip(values, r) {
            #expect(abs(t.width * t.height - v * unit) < 0.01)
            #expect(box.insetBy(dx: -0.01, dy: -0.01).contains(t))
        }
        for i in r.indices { for j in r.indices where j > i { let x = r[i].intersection(r[j]); #expect(x.isNull || x.width * x.height < 0.01) } }
        #expect(Treemap.layout([], in: box).isEmpty)
    }
}

@Suite struct DiskAccessTests {
    private func home() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("topsoil-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(".Trash"), withIntermediateDirectories: true)
        return dir
    }

    @Test func readsTheState() throws {
        let h = try home(), trash = h.appendingPathComponent(".Trash").path
        #expect(DiskAccess.check(home: h) == .on)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: trash)
        #expect(DiskAccess.check(home: h) == .off)
        #expect(DiskAccess.check(home: h.appendingPathComponent("missing")) == .unknown)
    }

    @Test func forgetsOnlyMeasurements() throws {
        let h = try home()
        for f in ["overview_sizes.json", "abc.cache", "overview_sizes.json.lock"] { try Data().write(to: h.appendingPathComponent(f)) }
        Measurements.forget(in: h)
        #expect(try FileManager.default.contentsOfDirectory(atPath: h.path).sorted() == [".Trash", "overview_sizes.json.lock"])
    }
}

/// Against the installed Mole. Read-only commands only.
@Suite(.enabled(if: Mole.path != nil)) struct LiveTests {
    @Test func apps() async throws { #expect(try await !Mole.json([InstalledApp].self, ["uninstall", "--list"]).isEmpty) }
    @Test func history() async throws { _ = try await Mole.json(History.self, ["history", "--json", "--limit", "5"]) }
    @Test func watch() async throws {
        for try await s in Mole.watch() { #expect(s.memory.total > 0); break }
    }
    @Test func cancelReturnsQuickly() async throws {
        let started = Date()
        let t = Task { try await Mole.run(["analyze", "--json", NSHomeDirectory()]) }
        try await Task.sleep(for: .seconds(2))
        t.cancel()
        _ = await t.result
        #expect(Date().timeIntervalSince(started) < 8)
    }
}

@Suite struct SimpleCleanTests {
    private func keep(_ before: String?) throws -> (KeepList, ListFile) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = ListFile(folder.appendingPathComponent("whitelist"))
        if let before { try list.write(before) }
        return (KeepList(list: list, note: folder.appendingPathComponent("note.json"), defaults: { ["/Users/me/default*", "DS_STORE"] }), list)
    }

    @Test func theListComesBackAsItWas() throws {
        for before in [nil, "", "# mine\n~/Keep\n", "/no/newline"] as [String?] {
            let (k, list) = try keep(before)
            try k.lend(["/Users/me/Library/Old App"])
            let lent = try list.entries()
            #expect(lent.contains("/Users/me/Library/Old App") && lent.contains(KeepList.always[0]))
            #expect(lent.contains("DS_STORE") == (before == nil))
            // Twice, as after a crash: the second must not take the lent list for the user's own.
            try k.lend(["/Users/me/Other"])
            try k.giveBack()
            #expect(list.exists == (before != nil))
            if let before { #expect(try String(contentsOf: list.url, encoding: .utf8) == before) }
            try k.giveBack()
        }
    }
    @Test func someoneElsesChangeStays() throws {
        let (k, list) = try keep("~/Keep\n")
        try k.lend(["/a/b"])
        try list.add("/Users/me/New")
        try k.giveBack()
        #expect(try list.entries().contains("/Users/me/New"))
    }
    @Test func keepsTheFolderWhenThePathCannotBeListed() throws {
        #expect(try KeepList.accepted("/Users/me/Old [1]/data") == "/Users/me")
        #expect(try KeepList.accepted("/Users/me/Old App") == "/Users/me/Old App")
        #expect(throws: MoleError.self) { try KeepList.accepted("/etc/thing") }
    }
    @Test func onlyPlainJunkCounts() {
        let home = NSHomeDirectory()
        let j = Junk(Candidate.read("""
        === Browsers ===
        \(home)/Library/Caches/Firefox  # 2MB
        === App leftovers ===
        \(home)/Library/Application Support/OldApp  # 9MB
        === User essentials ===
        \(home)/.Trash/holiday.mov  # 5MB
        """))
        #expect(j.bytes == 2_000_000 && j.trash == 5_000_000 && j.groups.map(\.name) == ["Web browsers"])
        #expect(j.kept == ["\(home)/Library/Application Support/OldApp"])
    }
    @Test func readsWhatWasRemoved() { #expect(Junk.removed("Removed: 3.46GB · 125 items") == 3_460_000_000 && Junk.removed("System was already clean") == nil) }
    @Test(.enabled(if: Mole.path != nil)) func moleTellsItsDefaults() throws { #expect(try Mole.defaultKeeps().contains { $0.hasSuffix("/.ollama/models/*") }) }
}

@Suite struct ChooserTests {
    private let purge = """
    Select Artifacts to Purge [2/3]
    1.2GB, 1 selected
      ● ┌ ~/code/old site       1.2GB | node_modules | 4mo
    ➤ ○ └ ~/code/old site     unknown | dist | today
      ○ ─ ~/code/game          80KB | build

    Project: ~/code/old site · 1.2GB · 1/2 selected
    Path: ~/code/old site/dist

    ↑↓ | Space Select | Enter Confirm
    """.components(separatedBy: "\n")

    @Test func readsMolesList() throws {
        let s = try #require(ChooserScreen(purge))
        #expect(s.total == 3 && s.picked == 1 && s.position == 1 && s.focused == 1 && s.rows.map(\.ticked) == [true, false, false])
        let p = s.rows.enumerated().map { Pick(id: $0, row: $1.text, ticked: $1.ticked) }
        #expect(p.map(\.name) == ["old site", "old site", "game"] && p[0].bytes == 1_200_000_000 && p[1].bytes == nil)
        #expect(p[0].detail == "~/code/old site, node_modules, not used for 4 months")
    }
    @Test func knowsCloudFolders() {
        let p = Pick(id: 0, row: "─ [cloud] ~/Dropbox/site      12MB | node_modules | 1y", ticked: true)
        #expect(p.cloud && p.name == "site" && p.detail == "~/Dropbox/site, node_modules, not used for 1 year, in a cloud folder" && p.bytes == 12_000_000)
    }
    @Test func aHalfDrawnListIsNoList() {
        #expect(ChooserScreen(Array(purge.prefix(4))) == nil)
        #expect(ChooserScreen(["Scanning apps..."]) == nil)
    }
    @Test func readsAppsAndInstallers() throws {
        let slim = try #require(ChooserScreen(["Select apps to slim  0/15 selected", "", "➤ ○ Brave Browser          10.3MB", "", "Enter Save"]))
        #expect(slim.total == 15 && slim.picked == 0 && slim.position == nil)
        #expect(Pick(id: 0, row: slim.rows[0].text, ticked: false).name == "Brave Browser")
        let i = Pick(id: 0, row: "My App 2.dmg      29.9MB | Downloads", ticked: false)
        #expect(i.name == "My App 2.dmg" && i.detail == "Downloads" && i.bytes == 29_900_000)
    }
    @Test func readsTheLastQuestion() {
        #expect(ChooserScreen.asks("x\n➤ Delete 2 installers, 30MB  Enter confirm, ESC cancel: \n\n") == 2)
        #expect(ChooserScreen.asks("➤ Remove 12 artifacts, 1GB, 1 unknown size  Enter confirm, ESC cancel:") == 12)
        #expect(ChooserScreen.asks("➤ Slim 1 app, 5MB  Enter confirm, ESC cancel: \nSlimming Zen...") == nil)
    }
    @Test func readsWhatWasFreed() {
        #expect(ChooserScreen.freed("Removed 2 installers, freed 30MB") == 30_000_000)
        #expect(ChooserScreen.freed("Estimated space freed: 1.2GB | Items: 3 | Free: 150GB") == 1_200_000_000)
        #expect(ChooserScreen.freed("No installers were removed") == nil)
    }
}

@Suite struct InstallTests {
    @Test func homebrewComesFirst() { #expect(Mole.installCommand(brew: "/opt/homebrew/bin/brew") == ["/opt/homebrew/bin/brew", "install", "mole"]) }

    /// Really downloads Mole, into a home folder of its own: TOPSOIL_TEST_INSTALL=1 swift test --filter InstallTests
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TOPSOIL_TEST_INSTALL"] != nil)) func withoutHomebrew() throws {
        // Mole refuses a path through a symlink, and /var is one.
        let home = URL(fileURLWithPath: "/private" + NSTemporaryDirectory() + "topsoil-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        func run(_ command: [String]) throws -> (String, Int32) {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: command[0])
            p.arguments = Array(command.dropFirst())
            p.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "NO_COLOR": "1"]
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = out
            p.standardError = out
            try p.run()
            let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            p.waitUntilExit()
            return (text, p.terminationStatus)
        }
        let (refused, stopped) = try run(Mole.installCommand(brew: nil, sha256: String(repeating: "0", count: 64)))
        #expect(stopped != 0 && refused.contains("was not run") && !FileManager.default.fileExists(atPath: home.path + "/.local"), "\(refused)")
        let (said, code) = try run(Mole.installCommand(brew: nil))
        #expect(code == 0, "\(said)")
        let (version, works) = try run([home.path + "/.local/bin/mo", "--version"])
        #expect(works == 0 && version.contains("Mole version \(Mole.script.version)"), "\(version)")
        print(said, version)
    }
}
