import SwiftUI
import TopsoilKit

/// Find junk, see in plain words what it is, take it away. On Home it looks with every tool, and points to what the others found.
struct JunkCard: View {
    var home = false
    @Environment(AppModel.self) private var model
    @State private var trash = false
    @State private var asking = false

    var body: some View {
        let job = model.job("clean"), chore = model.chore?.kind == .clean ? model.chore : nil
        VStack(alignment: .leading, spacing: 14) {
            if let chore { cleaning(chore) } else {
                switch job.state {
                case .idle:
                    words("Is there junk on your Mac?", "Apps leave temporary files behind. Topsoil finds them and shows you what they are before anything goes.")
                    Button("Find Junk") { look() }.buttonStyle(BigPill()).disabled(model.busy)
                case .working:
                    words(job.soFar > 0 ? "\(Size.text(job.soFar)) so far" : "Looking around", model.again ? "That was a while ago, so Topsoil looks again first." : "This takes a minute or two. Nothing is deleted.")
                    DigBar(value: job.progress, dark: true).padding(.vertical, 6)
                    Button("Stop") { if home { model.stopLooking() } else { job.reset() } }.buttonStyle(Pill(dark: true))
                case .failed(let why):
                    words("That did not work", "Topsoil could not finish looking. Nothing was deleted.")
                    HStack { Button("Try Again") { look() }.buttonStyle(BigPill()); Details(text: why) }
                    if home { others }
                case .done where job.stale:
                    words("Something was protected", "Look again to see what can go now.")
                    Button("Look Again") { look() }.buttonStyle(BigPill())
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
            if home { others }
            Button("Look Again") { look() }.buttonStyle(Pill(dark: true)).disabled(model.looking)
        } else {
            words("\(Size.text(j.bytes)) of junk", "Your apps make these files again if they need them.")
            VStack(spacing: 9) {
                if !home { ForEach(j.groups) { g in line(g.name, g.bytes) } }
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
            if home { others }
            if !home, !j.kept.isEmpty { Text("Topsoil leaves \(j.kept.count == 1 ? "1 other thing" : "\(j.kept.count) other things") alone, because they might matter to you.").font(.system(size: 12)).foregroundStyle(Color.hollowSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func look() { if home { model.lookForSpace() } else { model.findJunk() } }

    /// What the other tools found. Each opens its own page, where the user picks.
    @ViewBuilder private var others: some View {
        let more = AppModel.finders.dropFirst().filter { switch model.look($0.tool) { case .working, .failed: true; case .done(let n): n > 0 || !model.chooser($0.tool).picks.isEmpty; case .idle: model.looking } }
        if !more.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("You may not need these either").font(.system(size: 12)).foregroundStyle(Color.hollowSoft).padding(.horizontal, 10).padding(.bottom, 2)
                ForEach(more, id: \.tool) { f in
                    Button { model.page = f.page } label: {
                        HStack(spacing: 8) {
                            Text(f.title).fontWeight(.medium)
                            Spacer()
                            switch model.look(f.tool) {
                            case .done(let n): Text(n > 0 ? Size.text(n) : "Have a look").monospacedDigit().foregroundStyle(Color.hollowSoft)
                            case .failed: Text("Did not work").foregroundStyle(Color.hollowSoft)
                            default: ProgressView().controlSize(.small).environment(\.colorScheme, .dark)
                            }
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.hollowSoft)
                        }
                        .font(.system(size: 13)).padding(.horizontal, 10).frame(height: 30)
                    }
                    .buttonStyle(HollowRow())
                }
            }
            .padding(.horizontal, -10)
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
            guard case .done(let p) = job.state else { model.problem = "Topsoil could not find out what belongs to \(who). Nothing was removed."; return }
            let rows = p.sections.flatMap(\.rows).filter { $0.kind != .review && ($0.name.hasPrefix("/") || $0.name.hasPrefix("~")) }
            guard !rows.isEmpty else { model.problem = "Topsoil could not find out what belongs to \(who). Nothing was removed."; return }
            let size = rows.reduce(Int64(0)) { $0 + ($1.size.flatMap(Size.bytes) ?? 0) }, more = max(rows.count - apps.count, 0)
            let brew = apps.contains { $0.source == "Homebrew" }
            plan = "This frees about \(Size.text(size))" + (more > 0 ? ", with \(more == 1 ? "1 file or folder" : "\(more) files and folders") that \(apps.count == 1 ? "it" : "they") left around your Mac. " : ". ")
                + (brew ? "Apps from Homebrew are deleted right away. The rest goes to the Trash." : "Everything goes to the Trash, so you can still change your mind.")
            asking = true
        }
    }
}

/// Junk on a page of its own, with what it is made of.
struct SimpleJunk: View {
    var body: some View {
        PageLayout(about: "Temporary files that apps leave behind. They make them again when they need them.") {} options: {} content: {
            ScrollView {
                VStack(spacing: -14) {
                    JunkMole().zIndex(1)
                    JunkCard().frame(width: 420).background(Color.hollow, in: RoundedRectangle(cornerRadius: 34))
                }
                .padding(.vertical, 20).frame(maxWidth: .infinity)
            }
        }
    }
    private struct JunkMole: View {
        @Environment(AppModel.self) private var model
        var body: some View { MoleFigure(mood: model.digging ? .digging : model.chore?.happy == true ? .happy : .calm, width: 160) }
    }
}

/// Project files, installers and Intel code: look, tick what may go, done.
struct PickPage: View {
    enum Tool: String { case purge, installer, slim }
    @Environment(AppModel.self) private var model
    @AppStorage("includeEmpty") private var includeEmpty = false
    let tool: Tool
    @State private var asking = false

    var body: some View {
        let list = model.chooser(tool.rawValue), here = model.chore?.kind == .pick(tool.rawValue) ? model.chore : nil
        PageLayout(about: about) {
            if here == nil {
                switch list.state {
                case .scanning: Button("Stop") { list.reset() }
                case .ready:
                    Button("Look Again") { model.find(tool.rawValue) }.disabled(model.busy)
                    Button(verb + sum(list)) { ask(list) }.buttonStyle(Pill(main: true)).monospacedDigit().disabled(list.chosen.isEmpty || model.busy)
                        .confirmationDialog("\(verb) \(count(list.chosen.count))?", isPresented: $asking) {
                            Button(verb, role: tool == .slim ? nil : .destructive) { model.take(tool.rawValue, working, after: after) }
                            Button("Cancel", role: .cancel) {}
                        } message: { Text(warning + cloud(list)) }
                default: EmptyView()
                }
            }
        } options: {
            if model.advanced {
                if tool == .purge { Toggle("Include empty folders", isOn: $includeEmpty).toggleStyle(.checkbox).onChange(of: includeEmpty) { list.reset() } }
                Button("Use the Terminal") { model.open(model.page.rawValue, [tool.rawValue] + (tool == .purge && includeEmpty ? ["--include-empty"] : [])) }.disabled(model.busy).help("Opens Mole's own list below. It scans by itself first.")
            }
        } content: {
            HStack(spacing: 0) {
                Group {
                    if let here { ChoreView(chore: here) } else {
                        switch list.state {
                        case .idle: start("Nothing is removed until you say so.", find)
                        case .scanning: Digging(title: "Looking around", text: "This can take a minute.")
                        case .empty: start(nothing, "Look Again", title: "Nice and clean")
                        case .failed(let why):
                            Message(title: "That did not work", text: "Nothing was removed.") { HStack { Button("Try Again") { model.find(tool.rawValue) }.buttonStyle(Pill(main: true)); Details(text: why) } }
                        case .ready: rows(list)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if tool == .purge {
                    Color.line.frame(width: 1)
                    PathListView(title: "Where to look", file: .purge, creating: true, empty: "Topsoil looks in the usual places, such as Projects and Developer in your home folder. Add a folder to look there instead.") { list.reset() }.frame(width: 280)
                }
            }
        }
    }

    private func start(_ text: String, _ button: String, title: String? = nil) -> some View {
        VStack(spacing: 12) {
            MoleFigure(mood: title == nil ? .calm : .happy, width: 180)
            Text(title ?? question).font(.wide(22)).multilineTextAlignment(.center)
            Text(text).foregroundStyle(Color.inkSoft).multilineTextAlignment(.center).frame(maxWidth: 420)
            Button(button) { model.find(tool.rawValue) }.buttonStyle(Pill(main: true)).disabled(model.busy)
        }
        .padding(24)
    }

    private func rows(_ list: Chooser) -> some View {
        let all = list.chosen.count == list.picks.count
        return VStack(spacing: 0) {
            HStack {
                Text(count(list.picks.count, found: true)).font(.wide(16, .semibold))
                Spacer()
                Button(all ? "Select None" : "Select All") { list.chosen = all ? [] : Set(list.picks.map(\.id)) }
            }
            .padding(.horizontal, 28).padding(.vertical, 12)
            ScrollView { LazyVStack(spacing: 2) { ForEach(list.picks) { row($0, list) } }.padding(.horizontal, 18).padding(.bottom, 20) }
        }
    }

    private func row(_ p: Pick, _ list: Chooser) -> some View {
        let on = list.chosen.contains(p.id)
        return Button { list.chosen.formSymmetricDifference([p.id]) } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 17)).foregroundStyle(on ? Color.grass : Color.inkSoft.opacity(0.6))
                icon(p).frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    if !p.detail.isEmpty { Text(p.detail).font(.callout).foregroundStyle(Color.inkSoft).lineLimit(1).truncationMode(.middle) }
                }
                Spacer()
                Text(p.bytes.map(Size.text) ?? "Unknown size").monospacedDigit()
            }
            .padding(.horizontal, 10).frame(height: 48)
        }
        .buttonStyle(RowButton(on: on)).accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func icon(_ p: Pick) -> some View {
        switch tool {
        case .slim: Image(nsImage: Icons.of("/Applications/\(p.name).app")).resizable()
        case .installer: Image(systemName: "shippingbox.fill").font(.system(size: 22)).foregroundStyle(Owner.apps.color)
        case .purge: Image(systemName: "folder.fill").font(.system(size: 22)).foregroundStyle(Owner.caches.color)
        }
    }

    private func ask(_ list: Chooser) {
        if tool == .slim {
            let names = Set(list.picks.filter { list.chosen.contains($0.id) }.map(\.name))
            let open = NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.deletingPathExtension().lastPathComponent }.filter(names.contains)
            if !open.isEmpty { model.problem = "\(Set(open).sorted().formatted(.list(type: .and))) must be closed first."; return }
        }
        asking = true
    }

    private func sum(_ list: Chooser) -> String {
        let n = list.picks.filter { list.chosen.contains($0.id) }.reduce(Int64(0)) { $0 + ($1.bytes ?? 0) }
        return n > 0 ? " \(Size.text(n))" : ""
    }
    private func count(_ n: Int, found: Bool = false) -> String {
        let (one, many) = switch tool { case .purge: ("folder", "folders"); case .installer: ("installer", "installers"); case .slim: ("app", "apps") }
        return "\(n) \(n == 1 ? one : many)" + (found && tool == .slim ? " with Intel code" : "")
    }

    private func cloud(_ list: Chooser) -> String {
        let names = list.picks.filter { $0.cloud && list.chosen.contains($0.id) }.map(\.name)
        return names.isEmpty ? "" : "\n\n\(names.prefix(3).formatted(.list(type: .and)))\(names.count > 3 ? " and \(names.count - 3) more" : "") \(names.count == 1 ? "is" : "are") in a cloud folder, so this also deletes \(names.count == 1 ? "it" : "them") from your other devices."
    }

    // MARK: Words

    private var about: String {
        switch tool {
        case .purge: "Projects you once worked on keep downloaded parts and build files that can be made again. Your own work is never touched."
        case .installer: "Downloads that you needed once to install something. After that they only take up space."
        case .slim: "Some apps carry a second copy of their code for older Intel Macs. This Mac does not use it."
        }
    }
    private var question: String { switch tool { case .purge: "Old projects taking up space?"; case .installer: "Installers you no longer need?"; case .slim: "Apps bigger than they need to be?" } }
    private var find: String { switch tool { case .purge: "Find Project Files"; case .installer: "Find Installers"; case .slim: "Find Intel Code" } }
    private var nothing: String { switch tool { case .purge: "There are no old project files here."; case .installer: "There are no installers left behind."; case .slim: "None of your apps carry Intel code." } }
    private var verb: String { tool == .slim ? "Slim Down" : "Delete" }
    private var working: String { switch tool { case .purge: "Clearing project files"; case .installer: "Deleting installers"; case .slim: "Slimming down" } }
    private var warning: String {
        switch tool {
        case .purge: "They are deleted for good. Your own work stays, and the rest is downloaded or built again when you next need it."
        case .installer: "They are deleted for good, not moved to the Trash."
        case .slim: "The apps work as before. The old versions go to the Trash, so you can put them back. An app update can bring the Intel code back."
        }
    }
    private var after: String { tool == .slim ? "The old versions are in the Trash. Empty it to really get the space back." : "Your Mac has a bit more room to breathe." }
}
