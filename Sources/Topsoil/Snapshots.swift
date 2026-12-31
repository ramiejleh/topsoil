// Only in debug builds: the installed app must not be steered from outside.
#if DEBUG
import SwiftUI
import TopsoilKit

/// TOPSOIL_SNAPSHOT=<folder> draws each page to a PNG and quits, to check the look without clicking.
/// TOPSOIL_PAGES="Clean,Health" limits it to those. It only runs previews and other commands that change nothing.
@MainActor enum Snapshots {
    static func runIfAsked(_ model: AppModel) async {
        let env = ProcessInfo.processInfo.environment
        if env["TOPSOIL_LAYOUT"] != nil { await checkLayout(model) }
        if let folder = env["TOPSOIL_STORY"] { await story(model, folder) }
        if let folder = env["TOPSOIL_INSTALL"] { await install(model, folder) }
        if let list = env["TOPSOIL_STALLS"] { await stalls(model, list) }
        if let clicks = env["TOPSOIL_CLICKS"] { await click(clicks, model) }
        if let points = env["TOPSOIL_HOVER"], let folder = env["TOPSOIL_SNAPSHOT"] { await point(points, folder, model) }
        guard let folder = env["TOPSOIL_SNAPSHOT"] else { return }
        if let look = env["TOPSOIL_APPEARANCE"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        // The terminal stops drawing while its window is covered, so the window is kept on top.
        if let w = NSApp.windows.first(where: { $0.isVisible }) {
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.orderFrontRegardless()
            if env["TOPSOIL_SMALL"] != nil { w.setContentSize(NSSize(width: 960, height: 660)) }
        }
        let only = env["TOPSOIL_PAGES"]?.components(separatedBy: ",")
        let pages = Page.allCases.filter { only?.contains($0.rawValue) ?? true }
        let tools: [Page: String] = [.clean: "clean", .optimize: "optimize"], lists: [Page: String] = [.installers: "installer", .slim: "slim", .purge: "purge"]
        if env["TOPSOIL_LOOK"] != nil { model.lookForSpace() } else { for tool in pages.compactMap({ tools[$0] }) { model.job(tool).start([tool, "--dry-run"]) }; pages.compactMap { lists[$0] }.forEach(model.find) }
        if pages.contains(.uninstall), let app = env["TOPSOIL_APP"] { model.job("uninstall").start(["uninstall", "--dry-run", app]) }
        // TOPSOIL_DURING=1 also draws the first page while its scan is still running.
        if env["TOPSOIL_DURING"] != nil, let first = pages.first {
            model.page = first
            for second in [5, 30] {
                try? await Task.sleep(for: .seconds(second == 5 ? 5 : 25))
                hover(at: second == 5 ? NSPoint(x: 192, y: 26) : NSPoint(x: 300, y: 380))
                try? await Task.sleep(for: .milliseconds(400))
                save("\(folder)/\(first.rawValue) after \(second)s.png")
            }
        }
        for page in pages {
            model.page = page
            let tool = tools[page]
            for _ in 0..<120 {
                try? await Task.sleep(for: .milliseconds(500))
                if let tool, model.job(tool).working { continue }
                if let list = lists[page], model.chooser(list).working { continue }
                if page == .uninstall, model.apps.isEmpty || model.job("uninstall").working { continue }
                if page == .disk || page == .home, model.disk.isEmpty || model.looking { continue }
                break
            }
            try? await Task.sleep(for: .seconds(page == .health ? 3 : 1.5))
            save("\(folder)/\(page.rawValue).png")
        }
        if env["TOPSOIL_PAGES_ONLY"] != nil { NSApp.terminate(nil); return }
        model.page = .settings
        model.open("Preview tab completion", ["completion", "--dry-run"])
        try? await Task.sleep(for: .seconds(4))
        save("\(folder)/Terminal finished.png")
        print(model.run?.text ?? "")
        model.run = nil
        // An interactive screen: opened, looked at, then stopped without choosing anything.
        model.page = .slim
        model.open("Mole", [])
        try? await Task.sleep(for: .seconds(4))
        save("\(folder)/Terminal interactive.png")
        // The window capture leaves out the terminal's background, so the terminal is also drawn by itself.
        if let v = model.run?.view, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/Terminal alone.png"))
            print("terminal background:", rep.colorAt(x: rep.pixelsWide - 40, y: rep.pixelsHigh / 2)?.description ?? "none", "layer:", v.layer?.backgroundColor.map { "\($0)" } ?? "none")
        }
        print(model.run?.text ?? "")
        model.run?.stop()
        try? await Task.sleep(for: .seconds(4))
        save("\(folder)/Terminal stopped.png")
        print("stopped:", model.run?.running == false, "code:", model.run?.code ?? -99)
        NSApp.terminate(nil)
    }

    /// TOPSOIL_INSTALL=<folder> presses Install Mole and draws what follows. TOPSOIL_MO names a file that is not there yet.
    private static func install(_ model: AppModel, _ folder: String) async {
        guard !model.hasMole else { print("needs TOPSOIL_MO to name a missing file"); return NSApp.terminate(nil) }
        try? await Task.sleep(for: .seconds(1))
        save("\(folder)/Install 1.png")
        model.installMole()
        try? await Task.sleep(for: .seconds(1))
        save("\(folder)/Install 2.png")
        for _ in 0..<600 where model.install == .working { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .seconds(2))
        save("\(folder)/Install 3.png")
        print("has Mole:", model.hasMole, "install:", model.install)
        NSApp.terminate(nil)
    }

    /// TOPSOIL_STORY=<folder> goes through simple mode from scan to clean, tune-up and uninstall, and draws each step.
    /// It really runs those commands, so it refuses to start without a stand-in for Mole (scripts/pretend-mo).
    private static func story(_ model: AppModel, _ folder: String) async {
        let env = ProcessInfo.processInfo.environment
        guard env["TOPSOIL_MO"] != nil, env["TOPSOIL_CONFIG"] != nil else { print("needs TOPSOIL_MO and TOPSOIL_CONFIG"); return NSApp.terminate(nil) }
        if let look = env["TOPSOIL_APPEARANCE"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        if let w = NSApp.windows.first(where: { $0.isVisible }) { w.setContentSize(env["TOPSOIL_SMALL"] == nil ? NSSize(width: 1080, height: 740) : NSSize(width: 960, height: 660)) }
        func shot(_ name: String, _ wait: Double = 0.9) async { try? await Task.sleep(for: .seconds(wait)); save("\(folder)/\(name).png") }
        func wait(_ most: Double = 20, _ until: () -> Bool) async { for _ in 0..<Int(most * 10) where !until() { try? await Task.sleep(for: .milliseconds(100)) } }
        setlinebuf(stdout)
        model.advanced = false
        if env["TOPSOIL_PAGES"] != "Apps" {
        model.page = .home
        await wait { model.disk[""] != nil && model.status != nil }
        await shot("1 start")
        model.lookForSpace()
        await shot("2 looking", 1.6)
        await wait(40) { !model.looking }
        await shot("3 found")
        let before = ListFile.clean.exists
        model.cleanJunk(emptyTrash: false)
        await shot("4 cleaning", 1.6)
        await wait { model.chore?.working == false }
        print("clean:", model.chore.map { "\($0.state)" } ?? "none", "own list before:", before, "after:", ListFile.clean.exists)
        await shot("5 clean")
        model.chore = nil
        // Every list: chosen in Topsoil, done by the Mole that made it.
        for (page, tool, wanted) in [(Page.slim, "slim", Set([1, 4, 11])), (.purge, "purge", Set([0, 30, 62])), (.installers, "installer", Set([0]))] {
            let list = model.chooser(tool)
            model.page = page
            await wait(20) { !list.working }
            if case .ready = list.state {} else { print(tool, "not ready:", list.state); continue }
            print(tool, "found", list.picks.count, "ticked", list.chosen.count, "cloud ticked", list.picks.contains { $0.cloud && list.chosen.contains($0.id) }, list.picks.first.map { "\($0.name) / \($0.detail) / \($0.bytes ?? -1)" } ?? "")
            list.chosen = wanted
            await shot("5 \(tool)")
            let from = ContinuousClock.now
            model.take(tool, "Working", after: "After.")
            await wait(40) { model.chore?.working == false }
            print(tool, "->", model.chore.map { "\($0.state)" } ?? "none", from.duration(to: .now))
            model.chore = nil
        }
        // Something protected while a list waits must stop that list.
        let list = model.chooser("purge")
        model.find("purge")
        await list.finished()
        try? ListFile.protect("/tmp/topsoil-example")
        list.chosen = [0]
        model.take("purge", "Working", after: "After.")
        await wait(20) { model.chore?.working == false }
        print("purge after protecting ->", model.chore.map { "\($0.state)" } ?? "none")
        model.chore = nil
        model.page = .clean
        model.findJunk()
        await wait { !model.job("clean").working }
        await shot("5 junk page")
        model.page = .protected
        await shot("5 protected")
        model.page = .optimize
        await shot("6 tune-up")
        model.tuneUp()
        await wait { model.chore?.working == false }
        print("tune-up:", model.chore.map { "\($0.state)" } ?? "none")
        await shot("7 tuned")
        model.chore = nil
        }
        model.page = .uninstall
        await wait(40) { !model.apps.isEmpty && !model.readingApps }
        await shot("8 apps")
        // The real button: picks an app, looks up what belongs to it, and stops at the question.
        for (x, y) in [(300.0, 428.0), ((NSApp.windows.first { $0.isVisible }?.frame.width ?? 0) - 80, 80)] {
            guard let w = NSApp.windows.first(where: { $0.isVisible }) else { break }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: w.frame.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(e, atStart: false) }
            }
            await shot("8 picked", 0.8)
        }
        await wait(45) { model.problem != nil || NSApp.windows.contains { $0.attachedSheet != nil } }
        if let sheet = NSApp.windows.compactMap(\.attachedSheet).first {
            func texts(_ v: NSView) -> [String] { ((v as? NSTextField).map { [$0.stringValue] } ?? []) + ((v as? NSButton).map { ["[\($0.title)]"] } ?? []) + v.subviews.flatMap(texts) }
            print("asked:", sheet.contentView.map(texts) ?? [])
            sheet.sheetParent?.endSheet(sheet, returnCode: .cancel)
        } else { print("not asked, problem:", model.problem ?? "none") }
        model.problem = nil
        for (name, count) in [("Pretend", 1), ("Wrong", 1), ("Secret", 1)] {
            model.uninstall("Removing \(name)", Array(repeating: name, count: count), undo: true)
            await shot("9 \(name)", 1)
            await wait(8) { model.chore?.working == false || model.run?.hidden == false }
            print("uninstall \(name):", model.chore.map { "\($0.state)" } ?? "none", "terminal shown:", model.run.map { !$0.hidden } ?? false)
            if name == "Pretend" { print("Pretend still offered:", model.apps.contains { $0.name == name }, "apps:", model.apps.count) }
            await shot("10 \(name)")
            model.run?.stop()
            await wait(5) { model.chore?.working == false }
            model.run = nil
            model.chore = nil
        }
        model.page = .settings
        await shot("11 settings")
        NSApp.terminate(nil)
    }

    /// TOPSOIL_STALLS=<a clean-list.txt> goes through the app with that scan loaded, and prints the longest
    /// time the window could not answer during each step. Above 100 ms feels slow.
    private static func stalls(_ model: AppModel, _ list: String) async {
        guard let w = NSApp.windows.first(where: { $0.isVisible }), let text = try? String(contentsOfFile: list, encoding: .utf8) else { return }
        w.setContentSize(NSSize(width: 1080, height: 740))
        let longest = Longest()
        Thread.detachNewThread {
            while true {
                let sent = ContinuousClock.now, back = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { back.signal() }
                back.wait()
                longest.add(sent.duration(to: .now))
                usleep(4000)
            }
        }
        func step(_ name: String, _ wait: Double = 0.8, _ work: () -> Void) async {
            _ = longest.take()
            work()
            try? await Task.sleep(for: .seconds(wait))
            print(String(format: "%6.0f ms  %@", longest.take(), name))
        }
        func click(_ x: Double, _ y: Double) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: w.frame.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(e, atStart: false) }
            }
        }
        model.advanced = ProcessInfo.processInfo.environment["TOPSOIL_SIMPLE"] == nil
        while model.disk[""] == nil { try? await Task.sleep(for: .milliseconds(300)) }
        await model.readApps()
        let job = model.job("clean"), found = Candidate.read(text), sum = found.reduce(Int64(0)) { $0 + ($1.bytes ?? 0) }
        let rows = Dictionary(grouping: found) { $0.section }.map { "➤ \($0.key)\n" + $0.value.prefix(40).map { "  → \(($0.path as NSString).lastPathComponent) · 1MB dry" }.joined(separator: "\n") }.joined(separator: "\n")
        await step("scan finishes on Home") { job.finish(.done(DryRun(rows + "\n=====\nPotential space: \(Double(sum) / 1e9)GB · \(found.count) items\n=====")), found) }
        print("files:", job.candidates.count, "to check:", job.toCheck.count)
        for page in Page.allCases + [.home] { await step("open \(page.rawValue)") { model.page = page } }
        await step("open Caches again") { model.page = .clean }
        await step("tick the box") { job.checked = true }
        await step("untick the box") { job.checked = false }
        await step("click the box") { click(54, 525) }
        print("ticked by the click:", job.checked)
        await step("open a group") { click(300, 585) }
        await step("Mole's text") { click(1003, 200) }
        await step("Every file") { click(905, 200) }
        if let folder = ProcessInfo.processInfo.environment["TOPSOIL_SNAPSHOT"] { save("\(folder)/Every file.png") }
        await step("back to the list") { click(832, 200) }
        await step("Disk") { model.page = .disk }
        await step("Disk as a list") { click(1026, 80) }
        await step("Disk as a map") { click(975, 80) }
        await step("Disk, only apps") { model.diskOnly = .apps }
        await step("pointer over the map") { for x in stride(from: 60.0, to: 900, by: 60) { hover(at: NSPoint(x: x, y: 450)) } }
        await step("Apps") { model.page = .uninstall }
        await step("pick an app") { click(300, 245) }
        await step("look for space, first 6 seconds", 6) { model.page = .home; model.lookForSpace() }
        NSApp.terminate(nil)
    }
    private final class Longest: @unchecked Sendable {
        private let lock = NSLock()
        private var most = Duration.zero
        func add(_ d: Duration) { lock.withLock { most = max(most, d) } }
        func take() -> Double { lock.withLock { defer { most = .zero }; return Double(most.components.attoseconds) / 1e15 + Double(most.components.seconds) * 1000 } }
    }

    /// Tells the views under a point, measured from the top left, that the pointer is on them.
    private static func hover(at p: NSPoint) {
        guard let w = NSApp.windows.first(where: { $0.isVisible }), let root = w.contentView?.superview else { return }
        let at = NSPoint(x: p.x, y: w.frame.height - p.y)
        var v = root.hitTest(at)
        while let view = v {
            for a in view.trackingAreas {
                if let e = NSEvent.enterExitEvent(with: .mouseEntered, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, trackingNumber: Int(bitPattern: Unmanaged.passUnretained(a).toOpaque()), userData: nil) {
                    (a.owner as? NSResponder)?.mouseEntered(with: e)
                }
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) {
                    (a.owner as? NSResponder)?.mouseMoved(with: e)
                }
            }
            v = view.superview
        }
    }

    /// TOPSOIL_HOVER="700,200 300,400" with TOPSOIL_SNAPSHOT puts the pointer on these points of Home, and draws what lights up.
    private static func point(_ points: String, _ folder: String, _ model: AppModel) async {
        NSApp.windows.first { $0.isVisible }?.setContentSize(NSSize(width: 1080, height: 740))
        while model.disk[""] == nil || model.status == nil { try? await Task.sleep(for: .milliseconds(200)) }
        try? await Task.sleep(for: .seconds(2))
        NSApp.activate()
        for p in points.split(separator: " ") {
            let xy = p.split(separator: ",").compactMap { Double($0) }
            guard let w = NSApp.windows.first(where: { $0.isVisible }) else { continue }
            func all(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(all) }
            func tell(_ kind: NSEvent.EventType, _ at: NSPoint) {
                for v in all(w.contentView!) { for t in v.trackingAreas {
                    let e = kind == .mouseMoved ? NSEvent.mouseEvent(with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)
                        : NSEvent.enterExitEvent(with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, trackingNumber: Int(bitPattern: Unmanaged.passUnretained(t).toOpaque()), userData: nil)
                    guard let e, let r = t.owner as? NSResponder else { continue }
                    switch kind { case .mouseEntered: r.mouseEntered(with: e); case .mouseExited: r.mouseExited(with: e); default: r.mouseMoved(with: e) }
                } }
            }
            let at = NSPoint(x: xy[0], y: w.frame.height - xy[1])
            tell(.mouseExited, NSPoint(x: -50, y: -50))
            try? await Task.sleep(for: .milliseconds(200))
            tell(.mouseEntered, at)
            for step in 1..<4 { try? await Task.sleep(for: .milliseconds(60)); tell(.mouseMoved, NSPoint(x: at.x + Double(step), y: at.y)) }
            try? await Task.sleep(for: .milliseconds(700))
            save("\(folder)/hover \(p).png")
        }
        NSApp.terminate(nil)
    }

    /// TOPSOIL_CLICKS="192,26 700,400" clicks these points, measured from the top left, and says which page each one led to.
    private static func click(_ points: String, _ model: AppModel) async {
        guard let w = NSApp.windows.first(where: { $0.isVisible }) else { return }
        w.setContentSize(NSSize(width: 1080, height: 740))
        while model.disk[""] == nil { try? await Task.sleep(for: .milliseconds(200)) }
        try? await Task.sleep(for: .seconds(2))
        for point in points.split(separator: " ") {
            let xy = point.split(separator: ",").compactMap { Double($0) }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: xy[0], y: w.frame.height - xy[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
                NSApp.postEvent(e, atStart: false)
            }
            try? await Task.sleep(for: .milliseconds(700))
            print(point, "->", model.page.rawValue, model.diskOnly?.rawValue ?? "", model.looking ? "(looking)" : "")
        }
        NSApp.terminate(nil)
    }

    /// TOPSOIL_LAYOUT=1 opens the terminal on every page, at two window sizes, and reports any page
    /// where part of it lands outside the window.
    private static func checkLayout(_ model: AppModel) async {
        model.advanced = true
        var bad = 0
        for size in [NSSize(width: 960, height: 660), NSSize(width: 1080, height: 740)] {
            for page in Page.allCases {
                model.run = nil
                model.page = page
                model.open("Layout", ["completion", "--dry-run"])
                guard let w = NSApp.windows.first(where: { $0.isVisible }) else { continue }
                w.setContentSize(size)
                try? await Task.sleep(for: .milliseconds(900))
                guard let v = model.run?.view, let content = w.contentView else { continue }
                let f = v.convert(v.bounds, to: nil)
                let ok = v.window === w && content.frame.insetBy(dx: -1, dy: -1).contains(f) && f.height > 100
                if !ok { bad += 1 }
                print(ok ? "ok  " : "BAD ", page.rawValue, "window", content.frame.size, "terminal", f)
            }
        }
        print("pages with a misplaced terminal:", bad)
        NSApp.terminate(nil)
    }

    private static func save(_ path: String) {
        guard let v = NSApp.windows.first(where: { $0.isVisible })?.contentView?.superview, let layer = v.layer,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width), pixelsHigh: Int(v.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return }
        v.layoutSubtreeIfNeeded()
        v.window?.displayIfNeeded()
        if v.window?.occlusionState.contains(.visible) != true { print("covered, so the terminal may be blank:", (path as NSString).lastPathComponent) }
        layer.render(in: context)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
