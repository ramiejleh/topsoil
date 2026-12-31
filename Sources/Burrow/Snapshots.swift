// Only in debug builds: the installed app must not be steered from outside.
#if DEBUG
import SwiftUI
import BurrowKit

/// BURROW_SNAPSHOT=<folder> draws each page to a PNG and quits, to check the look without clicking.
/// BURROW_PAGES="Clean,Health" limits it to those. It only runs previews and other commands that change nothing.
@MainActor enum Snapshots {
    static func runIfAsked(_ model: AppModel) async {
        let env = ProcessInfo.processInfo.environment
        if env["BURROW_LAYOUT"] != nil { await checkLayout(model) }
        if let clicks = env["BURROW_CLICKS"] { await click(clicks, model) }
        guard let folder = env["BURROW_SNAPSHOT"] else { return }
        if let look = env["BURROW_APPEARANCE"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        // The terminal stops drawing while its window is covered, so the window is kept on top.
        if let w = NSApp.windows.first(where: { $0.isVisible }) {
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.orderFrontRegardless()
            if env["BURROW_SMALL"] != nil { w.setContentSize(NSSize(width: 960, height: 600)) }
        }
        let only = env["BURROW_PAGES"]?.components(separatedBy: ",")
        let pages = Page.allCases.filter { only?.contains($0.rawValue) ?? true }
        let tools: [Page: String] = [.clean: "clean", .installers: "installer", .slim: "slim", .optimize: "optimize", .purge: "purge"]
        if env["BURROW_LOOK"] != nil { model.lookForSpace() } else { for tool in pages.compactMap({ tools[$0] }) { model.job(tool).start([tool, "--dry-run"]) } }
        if pages.contains(.uninstall), let app = env["BURROW_APP"] { model.job("uninstall").start(["uninstall", "--dry-run", app]) }
        // BURROW_DURING=1 also draws the first page while its scan is still running.
        if env["BURROW_DURING"] != nil, let first = pages.first {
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
                if page == .uninstall, model.apps.isEmpty || model.job("uninstall").working { continue }
                if page == .disk || page == .home, model.disk.isEmpty || model.looking { continue }
                break
            }
            try? await Task.sleep(for: .seconds(page == .health ? 3 : 1.5))
            save("\(folder)/\(page.rawValue).png")
        }
        if env["BURROW_PAGES_ONLY"] != nil { NSApp.terminate(nil); return }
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

    /// BURROW_CLICKS="192,26 700,400" clicks these points, measured from the top left, and says which page each one led to.
    private static func click(_ points: String, _ model: AppModel) async {
        guard let w = NSApp.windows.first(where: { $0.isVisible }) else { return }
        w.setContentSize(NSSize(width: 1080, height: 740))
        try? await Task.sleep(for: .seconds(1))
        for point in points.split(separator: " ") {
            let xy = point.split(separator: ",").compactMap { Double($0) }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: xy[0], y: w.frame.height - xy[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
                NSApp.postEvent(e, atStart: false)
            }
            try? await Task.sleep(for: .milliseconds(700))
            print(point, "->", model.page.rawValue, model.looking ? "(looking)" : "")
        }
        NSApp.terminate(nil)
    }

    /// BURROW_LAYOUT=1 opens the terminal on every page, at two window sizes, and reports any page
    /// where part of it lands outside the window.
    private static func checkLayout(_ model: AppModel) async {
        var bad = 0
        for size in [NSSize(width: 960, height: 600), NSSize(width: 1080, height: 740)] {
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
