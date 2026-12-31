import SwiftUI
import BurrowKit

@main
struct BurrowApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Burrow", id: "main") {
            RootView().environment(model).tint(.grass)
                .frame(minWidth: 960, minHeight: 660)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.checkAccess() }
                .task {
                    delegate.model = model
                    model.checkAccess()
                    await model.start()
                    #if DEBUG
                    await Snapshots.runIfAsked(model)
                    #endif
                }
        }
        .defaultSize(width: 1080, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) { Button("Settings…") { model.page = .settings }.keyboardShortcut(",") }
            CommandMenu("Go") {
                ForEach(Array(Page.places(model.advanced).enumerated()), id: \.offset) { i, place in
                    Button(place.0) { model.page = place.1[0] }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
            }
        }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    @MainActor weak var model: AppModel?
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    @MainActor func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.busy else { return .terminateNow }
        let run = model.run?.running == true ? model.run : nil
        let a = NSAlert()
        a.messageText = "\(run?.title ?? model.chore?.title ?? "Mole") is still running"
        a.informativeText = "Quitting now stops Mole partway through."
        a.addButton(withTitle: "Keep Running")
        a.addButton(withTitle: "Stop and Quit")
        guard a.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        run?.stop()
        model.chore?.stop()
        return .terminateNow
    }
}

/// Every page. Pages of one place are shown side by side as its title.
enum Page: String, CaseIterable, Identifiable {
    case home = "Home"
    case clean = "Caches", purge = "Project files", installers = "Installers", slim = "Intel code"
    case uninstall = "Apps"
    case disk = "Disk"
    case health = "Health", optimize = "Tune-up"
    case history = "History"
    case settings = "Settings", protected = "Protected"
    var id: String { rawValue }

    static func places(_ advanced: Bool) -> [(String, [Page])] {
        [("Home", [.home])] + (advanced ? [("Clean", [.clean, .purge, .installers, .slim])] : []) + [("Apps", [.uninstall]), ("Disk", [.disk]), ("Health", [.health, .optimize])]
    }
    static func aside(_ advanced: Bool) -> [(String, [Page])] { advanced ? [("History", [.history]), ("Settings", [.settings, .protected])] : [("Settings", [.settings])] }
    func neighbours(_ advanced: Bool) -> [Page] { (Self.places(advanced) + Self.aside(advanced)).first { $0.1.contains(self) }?.1 ?? [self] }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if Mole.path == nil {
                Message("Mole is not installed", "Run \"brew install mole\" in Terminal, then open Burrow again.").background(Color.surface)
            } else {
                VStack(spacing: 0) {
                    // No minimum, so a tall page cannot push the terminal out of the window.
                    detail.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
                    if let run = model.run, !run.hidden { TerminalPanel(run: run).id(run.id).layoutPriority(1) }
                }
            }
        }
        .background(Color.surface)
        .ignoresSafeArea(.container, edges: .top)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .navigation) { tabs(Page.places(model.advanced)) }.sharedBackgroundVisibility(.hidden)
            ToolbarSpacer(.flexible)
            ToolbarItem(placement: .primaryAction) { tabs(Page.aside(model.advanced)) }.sharedBackgroundVisibility(.hidden)
        }
        .alert("That did not work", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") {}
        } message: { Text(model.problem ?? "") }
    }

    private func tabs(_ places: [(String, [Page])]) -> some View {
        HStack(spacing: 2) {
            ForEach(places, id: \.0) { title, pages in
                let here = pages.contains(model.page)
                Button { if !here { model.page = pages[0] } } label: {
                    Hover { over in
                        Text(title).font(.system(size: 13, weight: here ? .semibold : .medium)).foregroundStyle(here ? Color.surface : .ink)
                            .padding(.horizontal, 13).frame(height: 28).background(here ? Color.ink : .ink.opacity(over ? 0.16 : 0), in: Capsule()).contentShape(Capsule())
                    }
                }
                .buttonStyle(.plain).accessibilityAddTraits(here ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var detail: some View {
        switch model.page {
        case .home: HomePage()
        case .health: HealthPage()
        case .disk: DiskPage()
        case .history: HistoryPage()
        case .clean: CleanPage()
        case .uninstall: UninstallPage()
        case .purge: PurgePage()
        case .installers:
            TaskPage(tool: "installer", about: "Finds downloaded installers you no longer need. You pick which ones go. They are deleted for good, not moved to the Trash.",
                     verb: "Choose Installers…")
        case .slim:
            TaskPage(tool: "slim", about: "Some apps carry a second copy of themselves for older Intel Macs. This removes it from the apps you pick and moves the originals to the Trash. An app update brings it back.",
                     verb: "Choose Apps…")
        case .optimize where !model.advanced: SimpleTuneUp()
        case .optimize:
            TaskPage(tool: "optimize", about: "Refreshes system caches and repairs common problems. Some tasks need your admin password. Mole asks for it below and skips them if you cancel.",
                     verb: "Tune Up Now", look: "Check", confirm: "Mole starts as soon as the admin question is answered. Removed cache files cannot be restored.")
        case .protected: ProtectedPage()
        case .settings: SettingsPage()
        }
    }
}
