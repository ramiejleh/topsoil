import SwiftUI
import TopsoilKit

extension Owner {
    var title: String {
        switch self {
        case .you: "Your files"
        case .apps: "Apps and their data"
        case .caches: "Caches"
        case .system: "macOS"
        }
    }
    var about: String {
        switch self {
        case .you: "Documents, projects, photos and other things you made or saved."
        case .apps: "Apps, developer tools and what they store. This can include content of yours, such as game saves and chats."
        case .caches: "Temporary copies and logs. Apps make them again when they need them."
        case .system: "Settings, services and data that belong to macOS. Best left alone."
        }
    }
    /// Three hues that stay apart for colour-blind readers wherever they touch, and grey for macOS.
    var color: Color {
        switch self {
        case .you: .pair(0x8f6ad6, 0x9472dc)
        case .apps: .pair(0xea9438, 0xdd852e)
        case .caches: .pair(0x2f9360, 0x279070)
        case .system: .pair(0x9aa0a8, 0x868c95)
        }
    }
}

extension Color {
    static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let hex = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    static let unmeasured = pair(0xc6cac8, 0x5f5a57)
    static let free = pair(0xcfe6f1, 0x3b4876)
    static let onBlock = Color(white: 0.08)
}

/// The small colour square that stands for an owner.
struct Swatch: View {
    let owner: Owner
    var body: some View { RoundedRectangle(cornerRadius: 2).fill(owner.color).frame(width: 10, height: 10).help(owner.title).accessibilityLabel(owner.title) }
}

struct DiskPage: View {
    @Environment(AppModel.self) private var model
    @AppStorage("diskAsList") private var asList = false
    @State private var trail: [String] = []
    @State private var again = 0

    private struct Scan: Equatable { let path: String; let again, changes: Int }
    private var place: String { trail.last ?? "" }

    var body: some View {
        @Bindable var model = model
        PageLayout(title: trail.last.map { ($0 as NSString).lastPathComponent } ?? "Disk",
                   about: trail.last.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "What fills your disk, and whose it is. Click a folder to look inside. Nothing can be deleted here.") {
            if !trail.isEmpty { Button("Back", systemImage: "chevron.left") { trail.removeLast() }.keyboardShortcut("[") }
            Choice(value: $asList, options: [("Map", false), ("List", true)])
        } options: {
            Button("Choose Folder…") { pick() }
            Button("Scan Again") { Measurements.forget(); model.disk = [:]; again += 1 }.disabled(model.disk[place] == nil)
            if model.advanced { Button("Mole's Explorer") { model.open("Disk explorer", ["analyze"] + (trail.last.map { [$0] } ?? [])) }
                .help("Opens Mole's own explorer below. It can also move items to the Trash.") }
        } content: {
            if let r = model.disk[place] { report(r) } else {
                Digging(title: "Measuring", text: "This can take a minute or two.")
            }
        }
        .task(id: Scan(path: place, again: again, changes: model.changes)) {
            guard model.disk[place] == nil else { return }
            let place = place
            do {
                let r = try await place.isEmpty ? DiskReport.wholeMac() : DiskReport.folder(place)
                if !Task.isCancelled { model.disk[place] = r }
            } catch {
                if Task.isCancelled { return }
                model.problem = error.localizedDescription
                if trail.isEmpty { model.disk[place] = DiskReport(parts: [], capacity: nil, used: nil) } else { trail.removeLast() }
            }
        }
        .onChange(of: place) { model.diskOnly = nil }
        .onDisappear { model.diskOnly = nil }
    }

    @ViewBuilder private func report(_ r: DiskReport) -> some View {
        @Bindable var model = model
        if r.items.isEmpty { Message("Nothing here", "This folder is empty or could not be read.") } else {
            VStack(alignment: .leading, spacing: 14) {
                OwnerBar(totals: Dictionary(uniqueKeysWithValues: Owner.allCases.map { ($0, r.total($0)) }), capacity: r.capacity, used: r.used, unmeasured: r.unmeasured, only: $model.diskOnly)
                if asList { DiskList(report: r, only: model.diskOnly, open: open) } else { DiskMap(report: r, only: model.diskOnly, open: open) { asList = true } }
            }
            .padding(.top, 14)
        }
    }

    private func open(_ path: String) { trail.append(path) }
    private func pick() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.prompt = "Scan"
        if p.runModal() == .OK, let u = p.url { trail.append(u.path) }
    }
}

/// One bar for the whole disk or folder, with a legend that also filters what is shown below it.
struct OwnerBar: View {
    let totals: [Owner: Int64]
    var capacity: Int64?, used: Int64?, unmeasured: Int64 = 0
    /// Without it the legend does not filter.
    var only: Binding<Owner?>?

    private struct Part: Identifiable { let id, title, about: String; let size: Int64; let color: Color; let owner: Owner? }
    private var parts: [Part] {
        var p = Owner.allCases.map { Part(id: $0.rawValue, title: $0.title, about: $0.about, size: totals[$0] ?? 0, color: $0.color, owner: $0) }.filter { $0.size > 0 }
        if unmeasured > 0 { p.append(Part(id: "rest", title: "Not measured", about: "macOS itself, snapshots and folders Mole cannot open.", size: unmeasured, color: .unmeasured, owner: nil)) }
        if let c = capacity, let u = used { p.append(Part(id: "free", title: "Free", about: "Space you can use.", size: max(c - u, 0), color: .free, owner: nil)) }
        return p
    }

    var body: some View {
        let picked = only?.wrappedValue
        let parts = parts, sum = Double(max(parts.reduce(0) { $0 + $1.size }, 1))
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    let room = g.size.width - 2 * CGFloat(parts.count - 1)
                    ForEach(parts) { p in
                        Rectangle().fill(p.color).opacity(picked == nil || picked == p.owner ? 1 : 0.3)
                            .frame(width: max(room * Double(p.size) / sum, 1)).help("\(p.title): \(Size.text(p.size))")
                    }
                }
            }
            .frame(height: 18).clipShape(Capsule()).accessibilityHidden(true)
            HStack(alignment: .top, spacing: 6) {
                ForEach(parts) { p in
                    if let o = p.owner, let only {
                        Button { only.wrappedValue = picked == o ? nil : o } label: { key(p) }.buttonStyle(.plain)
                            .accessibilityAddTraits(picked == o ? .isSelected : []).help(p.about + (picked == o ? " Click to show everything." : " Click to show only these."))
                    } else { key(p).help(p.about) }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 28)
    }

    private func key(_ p: Part) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(p.color).frame(width: 11, height: 11)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).fontWeight(.medium).lineLimit(1)
                Text(Size.text(p.size)).monospacedDigit().foregroundStyle(Color.inkSoft).lineLimit(1)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(only?.wrappedValue != nil && only?.wrappedValue == p.owner ? AnyShapeStyle(Color.ink.opacity(0.1)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }
}

/// Every block's area is its size. Blocks of one owner sit together.
private struct DiskMap: View {
    let report: DiskReport
    let only: Owner?
    let open: (String) -> Void
    let showList: () -> Void
    @State private var hovered: String?

    private struct Tile: Identifiable { let id: String; let item: DiskItem?; let owner: Owner; let name: String; let size: Int64; let rect: CGRect }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                let tiles = tiles(in: CGRect(origin: .zero, size: g.size))
                ZStack(alignment: .topLeading) {
                    ForEach(tiles) { t in
                        Button { if let i = t.item { if i.isFolder { open(i.path) } } else { showList() } } label: { block(t) }
                            .buttonStyle(.plain)
                            .frame(width: max(t.rect.width - 2, 0), height: max(t.rect.height - 2, 0))
                            .onHover { inside in if inside { hovered = t.id } else if hovered == t.id { hovered = nil } }
                            .contextMenu { if let i = t.item { PathMenu(path: i.path) } }
                            .accessibilityLabel("\(t.name), \(t.owner.title), \(Size.text(t.size))")
                            .offset(x: t.rect.minX + 1, y: t.rect.minY + 1)
                    }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                .onChange(of: report.items.first?.path) { hovered = nil }
            }
            .padding(.horizontal, 27)
            CaptionLine(report: report, hovered: hovered, only: only)
        }
        .padding(.bottom, 10)
    }

    private func block(_ t: Tile) -> some View {
        RoundedRectangle(cornerRadius: min(8, t.rect.width / 5, t.rect.height / 5)).fill(t.owner.color)
            .overlay { if hovered == t.id { RoundedRectangle(cornerRadius: min(8, t.rect.width / 5, t.rect.height / 5)).fill(.white.opacity(0.25)) } }
            .overlay(alignment: .topLeading) {
                // Whole if it fits, else over two lines; the line below the map names the smallest blocks.
                ViewThatFits(in: [.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 1) { Text(t.name).fontWeight(.semibold); Text(Size.text(t.size)).monospacedDigit() }.fixedSize().padding(6)
                    Text(t.name).fontWeight(.semibold).fixedSize().padding(.horizontal, 6).padding(.vertical, 3)
                    if t.rect.width >= 58, t.rect.height >= 44 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.name).fontWeight(.semibold).lineLimit(2)
                            if t.rect.height >= 62 { Text(Size.text(t.size)).monospacedDigit().lineLimit(1) }
                        }
                        .frame(width: t.rect.width - 12, alignment: .leading).padding(5)
                    }
                    Color.clear.frame(width: 0, height: 0)
                }
                .font(.callout).foregroundStyle(Color.onBlock)
            }
            .contentShape(Rectangle())
    }

    private func tiles(in box: CGRect) -> [Tile] {
        let groups = Owner.allCases.filter { only == nil || only == $0 }.map { o in (o, report.items.filter { $0.owner == o }) }
            .filter { !$0.1.isEmpty }.map { ($0.0, $0.1, $0.1.reduce(Int64(0)) { $0 + $1.size }) }.sorted { $0.2 > $1.2 }
        let all = groups.reduce(0) { $0 + $1.2 }
        let areas = Treemap.layout(groups.map { Double($0.2) }, in: box)
        return zip(groups, areas).flatMap { group, area -> [Tile] in
            let (owner, items, _) = group
            // Blocks too small to click are gathered into one.
            let big = items.prefix(60).filter { Double($0.size) >= Double(all) * 0.002 }
            let small = items.count - big.count, rest = items.reduce(0) { $0 + $1.size } - big.reduce(0) { $0 + $1.size }
            var entries: [(DiskItem?, String, Int64)] = big.map { ($0, $0.name, $0.size) }
            if small > 0 { entries.append((nil, small == 1 ? "1 smaller item" : "\(small) smaller items", rest)) }
            entries.sort { $0.2 > $1.2 }
            return zip(entries, Treemap.layout(entries.map { Double($0.2) }, in: area)).map { e, r in
                Tile(id: e.0?.path ?? "rest-\(owner.rawValue)", item: e.0, owner: owner, name: e.1, size: e.2, rect: r)
            }
        }
    }
}

/// Names what the pointer is on, in a fixed place so it never covers the map.
private struct CaptionLine: View {
    let report: DiskReport
    let hovered: String?
    let only: Owner?
    var body: some View {
        HStack(spacing: 8) {
            if let i = report.items.first(where: { $0.path == hovered }) {
                RoundedRectangle(cornerRadius: 2).fill(i.owner.color).frame(width: 10, height: 10)
                Text(i.name).fontWeight(.medium)
                Text((i.partial ? "at least " : "") + Size.text(i.size)).monospacedDigit()
                Text(i.owner.title).foregroundStyle(Color.inkSoft)
                Text((i.path as NSString).abbreviatingWithTildeInPath).foregroundStyle(Color.inkSoft).truncationMode(.middle)
            } else if let hovered, let o = Owner(rawValue: String(hovered.dropFirst(5))), hovered.hasPrefix("rest-") {
                Text("Small items in \(o.title). Click to see them in the list.").foregroundStyle(Color.inkSoft)
            } else {
                Text(only?.about ?? "Point at a block to see what it is. Click a folder to look inside.").foregroundStyle(Color.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1).frame(height: 18).padding(.horizontal, 28)
    }
}

private struct DiskList: View {
    @Environment(AppModel.self) private var model
    let report: DiskReport
    let only: Owner?
    let open: (String) -> Void

    var body: some View {
        let top = Double(max(report.items.first?.size ?? 1, 1))
        List {
            if report.items.contains(where: \.partial) {
                Label(model.access == .on
                    ? "Sizes marked \"at least\" are a little low. They contain folders that macOS keeps closed even with Full Disk Access."
                    : "Some folders could not be read, so sizes marked \"at least\" are low. Turning on Full Disk Access helps: see Settings.", systemImage: "info.circle").foregroundStyle(Color.inkSoft)
            }
            ForEach(Owner.allCases.filter { only == nil || only == $0 }) { o in
                let items = report.items.filter { $0.owner == o }
                if !items.isEmpty {
                    Section {
                        ForEach(items) { row($0, top) }
                    } header: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(o.title), \(Size.text(report.total(o)))")
                            Text(o.about).fontWeight(.regular)
                        }
                    }
                }
            }
            let files = report.files.filter { only == nil || Owner(path: $0.path) == only }
            if !files.isEmpty {
                Section("Largest single files") {
                    ForEach(files) { f in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 2).fill(Owner(path: f.path).color).frame(width: 10, height: 10).help(Owner(path: f.path).title)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(f.name).lineLimit(1).truncationMode(.middle)
                                Text((f.path as NSString).abbreviatingWithTildeInPath).font(.callout).foregroundStyle(Color.inkSoft).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            Text(Size.text(f.size)).monospacedDigit()
                        }
                        .contextMenu { PathMenu(path: f.path) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).contentMargins(.horizontal, 20, for: .scrollContent)
    }

    private func row(_ i: DiskItem, _ top: Double) -> some View {
        HStack(spacing: 12) {
            Text(i.name).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(i.path)
            UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4).fill(i.owner.color).frame(width: max(160 * Double(i.size) / top, 2), height: 10)
                .frame(width: 160, alignment: .leading)
            Text((i.partial ? "at least " : "") + Size.text(i.size)).monospacedDigit().frame(width: 130, alignment: .trailing)
            Button("Look inside", systemImage: "chevron.right") { open(i.path) }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(!i.isFolder).opacity(i.isFolder ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if i.isFolder { open(i.path) } }
        .contextMenu { PathMenu(path: i.path) }
    }
}

private struct PathMenu: View {
    let path: String
    var body: some View {
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
        Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string) }
    }
}
