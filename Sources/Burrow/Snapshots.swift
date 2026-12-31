import SwiftUI
import BurrowKit

/// BURROW_SNAPSHOT=<folder> draws each page to a PNG and quits, to check the look without clicking.
/// BURROW_PAGES="Clean,Health" limits it to those. It only runs previews and other commands that change nothing.
@MainActor enum Snapshots {
    static func runIfAsked(_ model: AppModel) async {
        let env = ProcessInfo.processInfo.environment
        if env["BURROW_LAYOUT"] != nil { await checkLayout(model) }
        guard let folder = env["BURROW_SNAPSHOT"] else { return }
        if env["BURROW_DARK"] != nil { NSApp.appearance = NSAppearance(named: .darkAqua) }
        // The terminal stops drawing while its window is covered, so the window is kept on top.
        if let w = NSApp.windows.first(where: { $0.isVisible }) {
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.orderFrontRegardless()
        }
        let only = env["BURROW_PAGES"]?.components(separatedBy: ",")
        let pages = Page.allCases.filter { only?.contains($0.rawValue) ?? true }
        let tools: [Page: String] = [.clean: "clean", .installers: "installer", .slim: "slim", .optimize: "optimize", .purge: "purge"]
        for tool in pages.compactMap({ tools[$0] }) { model.job(tool).start([tool, "--dry-run"]) }
        if pages.contains(.uninstall), let app = env["BURROW_APP"] { model.job("uninstall").start(["uninstall", "--dry-run", app]) }
        for page in pages {
            model.page = page
            let tool = tools[page]
            for _ in 0..<120 {
                try? await Task.sleep(for: .milliseconds(500))
                if let tool, model.job(tool).working { continue }
                if page == .uninstall, model.apps.isEmpty || model.job("uninstall").working { continue }
                if page == .disk, model.disk.isEmpty { continue }
                break
            }
            try? await Task.sleep(for: .seconds(page == .health ? 3 : 1.5))
            save("\(folder)/\(page.rawValue).png")
        }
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
        print(model.run?.text ?? "")
        model.run?.stop()
        try? await Task.sleep(for: .seconds(4))
        save("\(folder)/Terminal stopped.png")
        print("stopped:", model.run?.running == false, "code:", model.run?.code ?? -99)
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
