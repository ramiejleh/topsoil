import SwiftUI
import BurrowKit

/// Home without the tools: find junk, see in plain words what it is, take it away.
struct JunkCard: View {
    @Environment(AppModel.self) private var model
    @State private var trash = false
    @State private var asking = false

    var body: some View {
        let job = model.job("clean"), chore = model.chore?.kind == .clean ? model.chore : nil
        VStack(alignment: .leading, spacing: 14) {
            if let chore { cleaning(chore) } else {
                switch job.state {
                case .idle:
                    words("Is there junk on your Mac?", "Apps leave temporary files behind. Burrow finds them and shows you what they are before anything goes.")
                    Button("Find Junk") { model.findJunk() }.buttonStyle(BigPill()).disabled(model.busy)
                case .working:
                    words(job.soFar > 0 ? "\(Size.text(job.soFar)) so far" : "Looking around", model.again ? "That was a while ago, so Burrow looks again first." : "This takes a minute or two. Nothing is deleted.")
                    DigBar(value: job.progress, dark: true).padding(.vertical, 6)
                    Button("Stop") { job.reset() }.buttonStyle(Pill(dark: true))
                case .failed(let why):
                    words("That did not work", "Burrow could not finish looking. Nothing was deleted.")
                    HStack { Button("Try Again") { model.findJunk() }.buttonStyle(BigPill()); Details(text: why) }
                case .done: found(job.junk)
                }
            }
        }
        .foregroundStyle(Color.hollowInk).padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func found(_ j: Junk) -> some View {
        let sum = j.bytes + (trash ? j.trash : 0)
        if j.bytes + j.trash == 0 {
            words("Nice and clean", "There is no junk worth taking away right now.")
            Button("Look Again") { model.findJunk() }.buttonStyle(Pill(dark: true))
        } else {
            words("\(Size.text(j.bytes)) of junk", "Your apps make these files again if they need them.")
            VStack(spacing: 9) {
                ForEach(j.groups) { g in line(g.name, g.bytes) }
                if j.trash > 0 {
                    Toggle(isOn: $trash) { line("Empty the Trash too", j.trash) }.toggleStyle(Tick())
                }
            }
            Button(sum > 0 ? "Clean \(Size.text(sum))" : "Clean") { if trash { asking = true } else { model.cleanJunk(emptyTrash: false) } }
                .buttonStyle(BigPill()).disabled(model.busy || sum == 0)
                .confirmationDialog("Empty the Trash too?", isPresented: $asking) {
                    Button("Clean and Empty Trash", role: .destructive) { model.cleanJunk(emptyTrash: true) }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("What is in the Trash cannot be put back after this.") }
            if !j.kept.isEmpty { Text("Burrow leaves \(j.kept.count == 1 ? "1 other thing" : "\(j.kept.count) other things") alone, because they might matter to you.").font(.system(size: 12)).foregroundStyle(Color.hollowSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }

    @ViewBuilder private func cleaning(_ c: Chore) -> some View {
        switch c.state {
        case .working:
            words("Cleaning", "You can keep using your Mac.")
            DigBar(value: c.progress, dark: true).padding(.vertical, 6)
            Button("Stop") { c.stop() }.buttonStyle(Pill(dark: true))
        case .done(let title, let text):
            words(title, text)
            Button("Done") { model.chore = nil }.buttonStyle(BigPill())
        case .failed(let why):
            words("Not finished", why)
            HStack { Button("OK") { model.chore = nil }.buttonStyle(BigPill()); if !c.log.isEmpty { Details(text: c.log) } }
        }
    }

    private func words(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.wide(22)).monospacedDigit().contentTransition(.numericText()).animation(.smooth, value: title)
            Text(text).font(.system(size: 13)).foregroundStyle(Color.hollowSoft).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func line(_ name: String, _ bytes: Int64) -> some View {
        HStack { Text(name); Spacer(); Text(Size.text(bytes)).monospacedDigit().foregroundStyle(Color.hollowSoft) }.font(.system(size: 13, weight: .medium))
    }

    private struct Tick: ToggleStyle {
        func makeBody(configuration c: Configuration) -> some View {
            Button { c.isOn.toggle() } label: {
                HStack(spacing: 8) { Image(systemName: c.isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 15)).foregroundStyle(c.isOn ? BigPill.green : .hollowSoft); c.label }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(c.isOn ? .isSelected : [])
        }
    }
}

/// The one button that matters, inside the burrow.
struct BigPill: ButtonStyle {
    static let green = Color(red: 0.48, green: 0.82, blue: 0.64)
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        Hover { over in
            c.label.font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Color(red: 0.06, green: 0.15, blue: 0.10)).padding(.horizontal, 22).frame(height: 42)
                .background(over && enabled ? Color(red: 0.62, green: 0.90, blue: 0.75) : Self.green, in: Capsule()).opacity(enabled ? (c.isPressed ? 0.8 : 1) : 0.45).contentShape(Capsule())
        }
    }
}

/// What Mole printed, only for who asks.
struct Details: View {
    let text: String
    @State private var open = false
    var body: some View {
        Button("Show Details") { open = true }.buttonStyle(.plain).underline().font(.system(size: 13)).padding(.horizontal, 8)
            .popover(isPresented: $open) { ScrollView { Text(text).font(.callout.monospaced()).textSelection(.enabled).padding(16).frame(maxWidth: .infinity, alignment: .leading) }.frame(width: 520, height: 320) }
    }
}

/// A tune-up or uninstall at work, and how it ended.
struct ChoreView: View {
    @Environment(AppModel.self) private var model
    let chore: Chore
    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                if chore.working { Dirt().frame(width: 260, height: 120).padding(.bottom, 26) }
                MoleFigure(mood: chore.working ? .digging : chore.happy ? .happy : .calm, width: 180)
            }
            switch chore.state {
            case .working:
                Text(chore.title).font(.wide(22))
                Text("This can take a minute.").foregroundStyle(Color.inkSoft)
                DigBar(value: nil).frame(width: 280)
                if chore.kind == .uninstall { Button("Show Details") { model.run?.hidden = false } } else { Button("Stop") { chore.stop() } }
            case .done(let title, let text):
                Text(title).font(.wide(22))
                Text(text).foregroundStyle(Color.inkSoft)
                Button("Done") { model.chore = nil }.buttonStyle(Pill(main: true))
            case .failed(let why):
                Text("Not finished").font(.wide(22))
                Text(why).foregroundStyle(Color.inkSoft)
                HStack { Button("OK") { model.chore = nil }.buttonStyle(Pill(main: true)); if !chore.log.isEmpty { Details(text: chore.log) } }
            }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SimpleTuneUp: View {
    @Environment(AppModel.self) private var model
    @State private var asking = false
    var body: some View {
        PageLayout(about: "A quick refresh for when your Mac feels slow or acts up.") {} options: {} content: {
            if let c = model.chore, c.kind == .tuneUp { ChoreView(chore: c) } else {
                VStack(spacing: 12) {
                    MoleFigure(width: 180)
                    Text("Give your Mac a tune-up").font(.wide(22))
                    Text("Refreshes icons, previews and the network's address book, and repairs broken settings. Windows that apps would reopen may start fresh. Your documents are not touched.")
                        .foregroundStyle(Color.inkSoft).multilineTextAlignment(.center).frame(maxWidth: 440)
                    Button("Tune Up") { model.tuneUp() }.buttonStyle(Pill(main: true)).disabled(model.busy)
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// Looks up what belongs to the apps, says it in one sentence, and asks once.
struct RemoveButton: View {
    @Environment(AppModel.self) private var model
    let apps: [InstalledApp]
    let args: [String]
    @State private var checking = false
    @State private var asking = false
    @State private var plan = ""

    private var who: String { apps.count == 1 ? apps[0].name : "\(apps.count) apps" }

    var body: some View {
        Button(checking ? "Checking…" : apps.isEmpty ? "Remove" : "Remove \(who)") { check() }
            .buttonStyle(Pill(main: !apps.isEmpty)).disabled(apps.isEmpty || checking || model.busy)
            .confirmationDialog("Remove \(who)?", isPresented: $asking) {
                Button("Remove", role: .destructive) { model.uninstall("Removing \(who)", Array(args.dropFirst()), undo: !apps.contains { $0.source == "Homebrew" }) }
                Button("Cancel", role: .cancel) {}
            } message: { Text(plan) }
    }

    private func check() {
        let open = apps.filter { a in NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == a.bundleId } }.map(\.name)
        if !open.isEmpty { model.problem = "\(open.formatted(.list(type: .and))) \(open.count == 1 ? "is" : "are") still open. Quit \(open.count == 1 ? "it" : "them") first."; return }
        checking = true
        let job = model.job("uninstall")
        job.start([args[0], "--dry-run"] + args.dropFirst())
        Task {
            await job.finished()
            checking = false
            guard case .done(let p) = job.state else { model.problem = "Burrow could not find out what belongs to \(who). Nothing was removed."; return }
            let rows = p.sections.flatMap(\.rows).filter { $0.kind != .review && ($0.name.hasPrefix("/") || $0.name.hasPrefix("~")) }
            guard !rows.isEmpty else { model.problem = "Burrow could not find out what belongs to \(who). Nothing was removed."; return }
            let size = rows.reduce(Int64(0)) { $0 + ($1.size.flatMap(Size.bytes) ?? 0) }, more = max(rows.count - apps.count, 0)
            let brew = apps.contains { $0.source == "Homebrew" }
            plan = "This frees about \(Size.text(size))" + (more > 0 ? ", with \(more == 1 ? "1 file or folder" : "\(more) files and folders") that \(apps.count == 1 ? "it" : "they") left around your Mac. " : ". ")
                + (brew ? "Apps from Homebrew are deleted right away. The rest goes to the Trash." : "Everything goes to the Trash, so you can still change your mind.")
            asking = true
        }
    }
}
