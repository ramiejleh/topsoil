import SwiftUI
import BurrowKit

@main
struct BurrowApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Burrow", id: "main") {
            RootView().environment(model).tint(.moss)
                .frame(minWidth: 960, minHeight: 600)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.checkAccess() }
                .task { delegate.model = model; model.checkAccess(); await model.start(); await Snapshots.runIfAsked(model) }
        }
        .defaultSize(width: 1080, height: 740)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    @MainActor weak var model: AppModel?
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    @MainActor func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        guard let run = model?.run, run.running else { return .terminateNow }
        let a = NSAlert()
        a.messageText = "\(run.title) is still running"
        a.informativeText = "Quitting now stops Mole partway through."
        a.addButton(withTitle: "Keep Running")
        a.addButton(withTitle: "Stop and Quit")
        guard a.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        run.stop()
        return .terminateNow
    }
}

extension Color {
    static let moss = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.38, green: 0.60, blue: 0.32, alpha: 1) : NSColor(srgbRed: 0.24, green: 0.44, blue: 0.20, alpha: 1)
    })
}

enum Page: String, CaseIterable, Identifiable {
    case health = "Health", disk = "Disk Usage", history = "History"
    case clean = "Clean", uninstall = "Uninstall", purge = "Project Files", installers = "Installers", slim = "Intel Code", optimize = "Optimize"
    case protected = "Protected", settings = "Mole Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .health: "waveform.path.ecg"
        case .disk: "internaldrive"
        case .history: "clock"
        case .clean: "trash"
        case .uninstall: "xmark.app"
        case .purge: "folder"
        case .installers: "shippingbox"
        case .slim: "cpu"
        case .optimize: "wrench.adjustable"
        case .protected: "lock"
        case .settings: "gearshape"
        }
    }
    static let groups: [(String, [Page])] = [
        ("Look", [.health, .disk, .history]),
        ("Free up space", [.clean, .uninstall, .purge, .installers, .slim]),
        ("Maintain", [.optimize, .protected, .settings]),
    ]
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.page) {
                ForEach(Page.groups, id: \.0) { title, pages in
                    Section(title) { ForEach(pages) { Label($0.rawValue, systemImage: $0.icon).tag($0) } }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            if Mole.path == nil {
                ContentUnavailableView("Mole is not installed", systemImage: "terminal", description: Text("Run \"brew install mole\" in Terminal, then open Burrow again."))
            } else {
                VStack(spacing: 0) {
                    // No minimum, so a tall page cannot push the terminal out of the window.
                    detail.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).clipped()
                    if let run = model.run {
                        Divider()
                        TerminalPanel(run: run).id(run.id).layoutPriority(1)
                    }
                }
                .navigationTitle(model.page.rawValue)
            }
        }
        .alert("That did not work", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") {}
        } message: { Text(model.problem ?? "") }
    }

    @ViewBuilder private var detail: some View {
        switch model.page {
        case .health: HealthPage()
        case .disk: DiskPage()
        case .history: HistoryPage()
        case .clean: CleanPage()
        case .uninstall: UninstallPage()
        case .purge: PurgePage()
        case .installers:
            TaskPage(tool: "installer", about: "Finds .dmg, .pkg, .iso, .xip and .zip installers you no longer need. Mole lets you pick which ones to delete. Deleted installers do not go to the Trash.",
                     verb: "Choose Installers…")
        case .slim:
            TaskPage(tool: "slim", about: "Removes Intel code that this Mac cannot use from universal apps. Mole lets you pick the apps, checks each copy still opens, and moves the original to the Trash. An app update brings the Intel code back.",
                     verb: "Choose Apps…")
        case .optimize:
            TaskPage(tool: "optimize", about: "Refreshes system caches and repairs common maintenance problems. Some tasks need your admin password; Mole asks for it below and skips them if you cancel.",
                     verb: "Optimize Now", look: "Check", confirm: "Mole starts as soon as the admin question is answered. Removed cache files cannot be restored.")
        case .protected: ProtectedPage()
        case .settings: SettingsPage()
        }
    }
}
