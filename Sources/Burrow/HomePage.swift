import SwiftUI
import BurrowKit

/// The disk as a cut through the ground. Free space is the sky, and every layer below is as thick as it is big.
struct HomePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still

    private struct Layer: Identifiable { let id, title, about: String; let size: Int64; let color: Color; let owner: Owner; var top: CGFloat = 0, thick: CGFloat = 0, sign: CGFloat = 0 }

    var body: some View {
        GeometryReader { g in
            // Keeps its shape when the terminal takes half the window.
            let size = CGSize(width: g.size.width, height: max(g.size.height, 540))
            let horizon = (size.height * 0.34).rounded()
            let layers = layers(horizon, size)
            ZStack(alignment: .topLeading) {
                Sky(stars: true).frame(height: horizon + 24)
                // The earth Mole has dug out so far: it grows with the real progress of the search.
                Heap().fill(LinearGradient(colors: [Owner.apps.color, Color.pair(0xb86a1e, 0xa3601c)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 60 + 90 * model.lookProgress, height: 70 * model.lookProgress)
                    .position(x: size.width - 206, y: horizon + Ground.hill(size.width - 206, in: size.width, 14) + 8 - 35 * model.lookProgress)
                    .opacity(model.looking ? 1 : 0).animation(still ? nil : .smooth(duration: 1.2), value: model.lookProgress).animation(.easeOut(duration: 0.6), value: model.looking).accessibilityHidden(true)
                ForEach(layers) { l in
                    // The label on it does the same, and is the one keyboards and VoiceOver find.
                    Button { show(l) } label: {
                        Hover { over in
                            Ground(top: l.top).fill(l.color)
                                .overlay { if over { Ground(top: l.top).fill(.white.opacity(0.14)) } }
                                .overlay { Ground(top: l.top).stroke(Color.hollow.opacity(0.22), lineWidth: 1.5) }
                                .contentShape(Ground(top: l.top))
                        }
                    }
                    .buttonStyle(.plain).focusable(false).accessibilityHidden(true)
                }
                // Darker with depth.
                Ground(top: horizon).fill(LinearGradient(stops: [.init(color: .black.opacity(0), location: horizon / size.height), .init(color: .black.opacity(0.16), location: 1)], startPoint: .top, endPoint: .bottom)).allowsHitTesting(false)
                stones(horizon, size)
                burrow(horizon, size)
                if model.disk[""] != nil {
                    ForEach(layers) { l in
                        Button { show(l) } label: { Hover { over in sign(l).overlay { if over { Capsule().fill(Color.ink.opacity(0.1)) } } } }.buttonStyle(.plain).help(l.about + " Click to see what is in it.")
                            .fixedSize().frame(height: 34).offset(x: 28, y: l.sign - 17)
                    }
                } else {
                    HStack(spacing: 10) { ProgressView().controlSize(.small).environment(\.colorScheme, .dark); Text("Measuring what fills your disk") }
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.hollowInk)
                        .padding(.horizontal, 14).frame(height: 34).background(Color.hollow, in: Capsule()).offset(x: 28, y: horizon + 60)
                }
                headline.padding(.leading, 28).padding(.top, 64)
                health.position(x: size.width - 92, y: 122)
            }
            .frame(width: size.width, height: size.height)
            .animation(still ? nil : .smooth(duration: 0.9), value: model.disk[""] != nil)
        }
        .foregroundStyle(Color.ink)
        .task(id: model.changes) { await model.measureMac() }
    }

    private func show(_ l: Layer) { model.diskOnly = l.owner; model.page = .disk }

    // MARK: Sky

    @ViewBuilder private var headline: some View {
        if let d = model.status?.disks?.first(where: { $0.mount == "/" }) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Self.round(d.total - d.used)) free").font(.wide(46))
                Text("\(Self.round(d.used)) of \(Self.round(d.total)) is in use").font(.system(size: 15)).foregroundStyle(Color.ink.opacity(0.8))
            }
            .accessibilityElement(children: .combine)
        }
    }

    private static func round(_ bytes: Int64) -> String { bytes >= 10_000_000_000 ? "\(bytes / 1_000_000_000) GB" : Size.text(bytes) }

    /// The sun, or the moon at night, carries this Mac's health.
    @ViewBuilder private var health: some View {
        if let s = model.status {
            Button { model.page = .health } label: {
                VStack(spacing: 4) {
                    Text("\(s.healthScore)").font(.wide(24)).monospacedDigit().foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.09))
                        .frame(width: 72, height: 72).background(Color.pair(0xffd769, 0xefe9d6), in: Circle())
                    Text("Health\(s.healthScoreMsg.map { ": \($0.lowercased())" } ?? "")").font(.system(size: 13, weight: .medium)).lineLimit(1)
                }
                .frame(width: 160).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("How this Mac is doing, out of 100. Click for details.").accessibilityLabel("Health \(s.healthScore) out of 100")
        }
    }

    // MARK: Ground

    private func layers(_ horizon: CGFloat, _ size: CGSize) -> [Layer] {
        let r = model.disk[""]
        var all = [
            Layer(id: "caches", title: "Caches", about: Owner.caches.about, size: r?.total(.caches) ?? 0, color: Owner.caches.color, owner: .caches),
            Layer(id: "apps", title: "Apps and their data", about: Owner.apps.about, size: r?.total(.apps) ?? 0, color: Owner.apps.color, owner: .apps),
            Layer(id: "you", title: "Your files", about: Owner.you.about, size: r?.total(.you) ?? 0, color: Owner.you.color, owner: .you),
            Layer(id: "rock", title: "macOS and what Mole can't see", about: "macOS itself, its snapshots and closed folders.", size: (r?.total(.system) ?? 0) + (r?.unmeasured ?? 0), color: Owner.system.color, owner: .system),
        ]
        let deep = size.height - horizon, sum = Double(max(all.reduce(0) { $0 + $1.size }, 1))
        var y = horizon
        for i in all.indices {
            // Before the measuring is done: a strip of grass on plain soil.
            all[i].thick = r == nil ? [8, deep, 0, 0][i] : max(deep * Double(all[i].size) / sum, 3)
            all[i].top = min(y, size.height)
            y += all[i].thick
            all[i].sign = all[i].top + min(all[i].thick, size.height - all[i].top) / 2 + Ground.hill(110, in: size.width, 14)
        }
        // Signs of thin layers make room for each other.
        for i in all.indices.dropFirst() { all[i].sign = max(all[i].sign, all[i - 1].sign + 42) }
        var floor = size.height - 28
        for i in all.indices.reversed() { all[i].sign = min(all[i].sign, floor); floor = all[i].sign - 42 }
        return all
    }

    private func sign(_ l: Layer) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3).fill(l.color).frame(width: 11, height: 11)
            Text(l.title).fontWeight(.semibold)
            Text(Size.text(l.size)).monospacedDigit().foregroundStyle(Color.inkSoft)
        }
        .font(.system(size: 13)).padding(.horizontal, 13).frame(height: 32).background(Color.surface, in: Capsule()).contentShape(Capsule())
    }

    private func stones(_ horizon: CGFloat, _ size: CGSize) -> some View {
        Canvas { c, s in
            var r = Scatter(21)
            for _ in 0..<46 {
                let w = 5 + r.next() * 15, x = r.next() * s.width, y = horizon + 34 + r.next() * (s.height - horizon - 34)
                c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: w * (0.55 + r.next() * 0.25))), with: .color(.black.opacity(0.05 + r.next() * 0.06)))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Burrow

    private func burrow(_ horizon: CGFloat, _ size: CGSize) -> some View {
        let wide = 372.0, room = CGRect(x: size.width - wide - 28, y: horizon + 74, width: wide, height: 0)
        let hole = CGPoint(x: room.minX + 84, y: horizon + Ground.hill(room.minX + 84, in: size.width, 14))
        return ZStack(alignment: .topLeading) {
            if model.looking { Dirt().frame(width: 220, height: 110).offset(x: hole.x - 110, y: hole.y - 104).allowsHitTesting(false).accessibilityHidden(true) }
            // Open at the grass, so nothing of the tunnel shows in the sky.
            Path { p in
                p.move(to: CGPoint(x: hole.x, y: hole.y - 30))
                p.addLine(to: CGPoint(x: hole.x, y: hole.y + 8))
                p.addCurve(to: CGPoint(x: room.minX + 150, y: room.minY + 40), control1: CGPoint(x: hole.x, y: hole.y + 50), control2: CGPoint(x: room.minX + 140, y: hole.y + 40))
            }
            .stroke(Color.hollow, style: StrokeStyle(lineWidth: 62, lineCap: .butt))
            .clipShape(Ground(top: horizon))
            .allowsHitTesting(false)
            MoleFigure(digging: model.looking).offset(x: hole.x - (model.looking ? 2 : 26), y: hole.y - (model.looking ? -32 : 30))
                .animation(still ? nil : .spring(duration: 0.5, bounce: 0.25), value: model.looking)
                .allowsHitTesting(false).accessibilityHidden(true)
            Finds().frame(width: wide).background(Color.hollow, in: RoundedRectangle(cornerRadius: 34)).offset(x: room.minX, y: room.minY)
        }
    }
}

/// What can go, from every tool at once.
private struct Finds: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let jobs = AppModel.finders.map { ($0, model.job($0.tool)) }
        let begun = model.looking || jobs.contains { if case .idle = $0.1.state { false } else { true } }
        // Only once every tool has looked can Home say there is nothing.
        let all = jobs.allSatisfy { $0.1.found != nil }, busy = model.looking || jobs.contains { $0.1.working }
        let sum = jobs.reduce(Int64(0)) { $0 + ($1.1.found ?? ($1.1.working ? $1.1.soFar : 0)) }
        let place = jobs.first { $0.1.working && $0.1.step != nil }?.1.step ?? jobs.first { $0.1.working }.map { $0.0.title }
        VStack(alignment: .leading, spacing: 14) {
            if begun {
                VStack(alignment: .leading, spacing: 1) {
                    Text(sum > 0 ? "\(Size.text(sum)) \(busy ? "so far" : "can go")" : busy ? "Looking for space" : all ? "Nothing to clear" : "Not finished looking").font(.wide(22)).monospacedDigit().contentTransition(.numericText()).animation(.smooth, value: sum)
                    Text(busy ? "Looking in \(place ?? "your disk")" : all ? "Nothing is deleted until you open one and say so." : "Some places have not been looked at yet.").font(.system(size: 13)).foregroundStyle(Color.hollowSoft).contentTransition(.opacity).animation(.easeOut, value: place)
                    if busy { DigBar(value: model.looking ? model.lookProgress : nil, dark: true).padding(.top, 10) }
                }
                VStack(spacing: 2) { ForEach(jobs, id: \.0.tool) { f, job in row(f, job) } }.padding(.horizontal, -10)
                if !busy { Button(all ? "Look Again" : "Look Everywhere") { model.lookForSpace() }.buttonStyle(Pill(dark: true)) }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Make some space").font(.wide(22))
                    Text("Mole looks for caches, old project files, installers and unused Intel code. Looking deletes nothing.").font(.system(size: 13)).foregroundStyle(Color.hollowSoft).fixedSize(horizontal: false, vertical: true)
                }
                Button("Look for Space") { model.lookForSpace() }.buttonStyle(Find())
            }
        }
        .foregroundStyle(Color.hollowInk).padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .animation(.smooth(duration: 0.3), value: begun)
    }

    private struct Find: ButtonStyle {
        func makeBody(configuration c: Configuration) -> some View {
            Hover { over in
                c.label.font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(red: 0.06, green: 0.15, blue: 0.10)).padding(.horizontal, 22).frame(height: 42)
                    .background(over ? Color(red: 0.62, green: 0.90, blue: 0.75) : Color(red: 0.48, green: 0.82, blue: 0.64), in: Capsule()).opacity(c.isPressed ? 0.8 : 1)
            }
        }
    }

    private func row(_ f: AppModel.Finder, _ job: PreviewJob) -> some View {
        Button { model.page = f.page } label: {
            HStack(spacing: 8) {
                Text(f.title).fontWeight(.medium)
                Spacer()
                switch job.state {
                case .working:
                    if job.soFar > 0 { Text(Size.text(job.soFar)).monospacedDigit().foregroundStyle(Color.hollowSoft).contentTransition(.numericText()).animation(.smooth, value: job.soFar) }
                    ProgressView().controlSize(.small).environment(\.colorScheme, .dark)
                case .failed: Text("Failed, open to see why").foregroundStyle(Color.hollowSoft)
                case .idle: Text(model.looking ? "Waiting" : "Not looked yet").foregroundStyle(Color.hollowSoft)
                case .done: Text(job.found.map { $0 > 0 ? Size.text($0) : "Nothing" } ?? "Nothing").monospacedDigit().foregroundStyle((job.found ?? 0) > 0 ? Color.hollowInk : .hollowSoft)
                }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.hollowSoft)
            }
            .font(.system(size: 13)).padding(.horizontal, 10).frame(height: 32)
        }
        .buttonStyle(HollowRow())
    }
    private struct HollowRow: ButtonStyle {
        func makeBody(configuration c: Configuration) -> some View {
            Hover { over in c.label.contentShape(Rectangle()).background(.white.opacity(over ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 10)).opacity(c.isPressed ? 0.7 : 1) }
        }
    }
}
