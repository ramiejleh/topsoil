import SwiftUI
import SwiftTerm
import BurrowKit

/// One `mo` command in a real terminal. Mole's own questions, and the admin password, are
/// answered there; Burrow never sees the password.
@MainActor @Observable final class TerminalRun: Identifiable {
    let id = UUID()
    let title: String
    let command: String
    private(set) var running = true
    private(set) var code: Int32?
    @ObservationIgnored let view: LocalProcessTerminalView
    @ObservationIgnored private var watcher: Watcher?

    init(title: String, executable: String, args: [String], ended: @escaping @MainActor () -> Void) {
        self.title = title
        command = (["mo"] + args).joined(separator: " ")
        view = LocalProcessTerminalView(frame: CGRect(x: 0, y: 0, width: 860, height: 300))
        try? view.setUseMetal(false)
        view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        view.nativeBackgroundColor = NSColor(white: 0.09, alpha: 1)
        view.nativeForegroundColor = NSColor(white: 0.92, alpha: 1)
        let w = Watcher { [weak self] code in
            guard let self, running else { return }
            running = false
            self.code = code
            ended()
        }
        watcher = w
        view.processDelegate = w
        var env = Mole.environment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["NO_COLOR"] = nil
        view.startProcess(executable: executable, args: args, environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: NSHomeDirectory())
    }

    /// What is on the screen now, for checks.
    var text: String { String(decoding: view.getBufferAsData(), as: UTF8.self) }

    /// Control-C first, so Mole can tidy up after itself; then ended for good.
    func stop() {
        guard running else { return }
        view.send(txt: "\u{03}")
        let view = view
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if self?.running == true { view.terminate() } }
    }

    private final class Watcher: LocalProcessTerminalViewDelegate {
        let done: @MainActor (Int32?) -> Void
        init(_ done: @escaping @MainActor (Int32?) -> Void) { self.done = done }
        func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
        func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func processTerminated(source: TerminalView, exitCode: Int32?) { let done = done; Task { @MainActor in done(exitCode) } }
        func processFailedToStart(source: TerminalView, error: LocalProcessError) { let done = done; Task { @MainActor in done(-1) } }
    }
}

struct TerminalPanel: View {
    @Environment(AppModel.self) private var model
    let run: TerminalRun
    @AppStorage("panelHeight") private var height = 320.0
    @State private var dragged: Double?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if run.running { ProgressView().controlSize(.small) }
                Text(run.title).fontWeight(.semibold)
                Text(run.command).font(.callout.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer()
                if run.running {
                    Text("Answer Mole's questions here").foregroundStyle(.secondary)
                    Button("Stop") { run.stop() }
                } else {
                    Text(run.code == 0 ? "Finished" : "Ended without finishing").foregroundStyle(.secondary)
                    Button("Close") { model.run = nil }.keyboardShortcut(.cancelAction)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.bar)
            // A grip, not a resize pointer: macOS left that pointer stuck after the panel moved or closed.
            .overlay(alignment: .top) { Capsule().fill(.tertiary).frame(width: 36, height: 4).padding(.top, 3) }
            .contentShape(Rectangle())
            .gesture(DragGesture(coordinateSpace: .global).onChanged { g in
                let start = dragged ?? height
                dragged = start
                height = min(max(start - g.translation.height, 160), 700)
            }.onEnded { _ in dragged = nil })
            .help("Drag to resize")
            Divider()
            Screen(view: run.view).padding(.leading, 8).background(Color(white: 0.09))
        }
        .frame(height: height)
    }

    private struct Screen: NSViewRepresentable {
        let view: LocalProcessTerminalView
        func makeNSView(context: Context) -> LocalProcessTerminalView {
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
            return view
        }
        func updateNSView(_ v: LocalProcessTerminalView, context: Context) {}
    }
}
