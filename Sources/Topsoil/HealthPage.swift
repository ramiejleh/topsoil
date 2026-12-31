import SwiftUI
import TopsoilKit

/// This Mac's health as a garden: the sun is the score, every plant is a processor core, and memory, disk and
/// battery lie underground. It only moves briefly when a new reading comes in: drawing it all the time would make the Mac busy.
struct HealthPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var status: Status?
    @State private var failure: String?
    /// Goes up with every reading, and moves the water.
    @State private var tick = 0.0

    private static let horizon: CGFloat = 268
    private static let soil = Color.pair(0x6b4226, 0x3d2a1e), deepSoil = Color.pair(0x4d2e1a, 0x281b13)

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Sky(stars: true, from: 134).frame(height: Self.horizon + 20)
                if let s = status { sun(s, g.size.width) }
                if let s = status { garden(s.cpu, g.size.width) }
                Ground(top: Self.horizon, hills: 8).fill(Color.grass).allowsHitTesting(false)
                Ground(top: Self.horizon + 9, hills: 8).fill(LinearGradient(colors: [Self.soil, Self.deepSoil], startPoint: UnitPoint(x: 0, y: min(Self.horizon / max(g.size.height, 1), 1)), endPoint: .bottom)).allowsHitTesting(false)
                stones
                VStack(alignment: .leading, spacing: 8) {
                    PlaceNames().frame(height: 36)
                    if let h = status?.hardware { Text([h.model, h.cpuModel, h.totalRam.map { "\($0) memory" }, h.osVersion, status?.uptime.map { "on for \($0)" }].compactMap { $0 }.joined(separator: ", ")).foregroundStyle(Color.ink.opacity(0.88)) }
                }
                .padding(.leading, 28).padding(.top, 62).frame(maxWidth: g.size.width - 190, alignment: .leading)
                Group {
                    if let s = status { ScrollView { underground(s) }.scrollBounceBehavior(.basedOnSize) }
                    else if let failure { Message("Mole could not read this Mac's health", failure) }
                    else { Message("Reading", busy: true).environment(\.colorScheme, .dark) }
                }
                .foregroundStyle(Color.hollowInk).padding(.top, Self.horizon + 20)
            }
        }
        .foregroundStyle(Color.ink)
        .task {
            status = model.status
            do {
                for try await s in Mole.watch() {
                    withAnimation(still ? nil : .easeOut(duration: 0.4)) { status = s; tick += 1 }
                    model.status = s
                }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    // MARK: Above

    /// High in the sky when all is well, lower when it is not. The moon does the same at night.
    private func sun(_ s: Status, _ width: CGFloat) -> some View {
        let light = Color.pair(0xffd769, 0xefe9d6)
        return VStack(spacing: 8) {
            Text("\(s.healthScore)").font(.wide(30)).monospacedDigit().contentTransition(.numericText()).foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.09))
                .frame(width: 88, height: 88).background(light, in: Circle())
                .background { ForEach([116.0, 148], id: \.self) { d in Circle().fill(light.opacity(0.2)).frame(width: d, height: d) } }
            Text(s.healthScoreMsg ?? "").transaction { $0.animation = nil }.font(.system(size: 13, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2).padding(.top, 8)
        }
        .frame(width: 170).position(x: width - 108, y: 136 + CGFloat(100 - min(max(s.healthScore, 0), 100)) * 0.35)
        .help("Mole's score for this Mac, out of 100").accessibilityElement().accessibilityLabel("Health \(s.healthScore) out of 100. \(s.healthScoreMsg ?? "")")
    }

    private func garden(_ cpu: Status.CPU, _ width: CGFloat) -> some View {
        let cores = cpu.perCore.flatMap { $0.isEmpty ? nil : $0 } ?? [cpu.usage]
        let room = width - 28 - 210, step = min(room / CGFloat(cores.count), 78)
        return ForEach(Array(cores.enumerated()), id: \.offset) { i, load in
            let x = 28 + step * (CGFloat(i) + 0.5)
            Plant(load: load, kind: i, narrow: step < 36).position(x: x, y: Self.horizon + Ground.hill(x, in: width, 8) + 3 - Plant.box / 2)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var stones: some View {
        Canvas { c, s in
            var r = Scatter(33)
            for _ in 0..<40 {
                let w = 5 + r.next() * 14, x = r.next() * s.width, y = Self.horizon + 30 + r.next() * max(s.height - Self.horizon - 30, 0)
                c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: w * (0.55 + r.next() * 0.25))), with: .color(.white.opacity(0.03 + r.next() * 0.04)))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Below

    private func underground(_ s: Status) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                percent(s.cpu.usage)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Processor").fontWeight(.semibold)
                    Text(s.cpu.perCore.map { $0.count > 1 ? "Each of the \($0.count) plants is a core. The taller, the busier." : "" } ?? "").foregroundStyle(Color.hollowSoft)
                }
            }
            .accessibilityElement(children: .combine)
            HStack(alignment: .top, spacing: 24) {
                pocket("Memory", s.memory.usedPercent, "\(Size.text(s.memory.used)) of \(Size.text(s.memory.total))" + (s.memory.pressure.map { ", pressure \($0)" } ?? "")) { Water(level: s.memory.usedPercent / 100, phase: tick) }
                ForEach(s.disks ?? [], id: \.mount) { d in
                    pocket(d.mount == "/" ? "Disk" : (d.mount as NSString).lastPathComponent, d.usedPercent, "\(Size.text(d.total - d.used)) free") { Layers(level: d.usedPercent / 100, layers: d.mount == "/" ? owners : []) }
                }
                ForEach(Array((s.batteries ?? []).enumerated()), id: \.offset) { _, b in
                    pocket("Battery", b.percent, [b.status, b.capacity.map { "holds \($0)% of new" }, b.cycleCount.map { "\($0) cycles" }].compactMap { $0 }.joined(separator: ", ")) { Seeds(percent: b.percent) }
                }
            }
            HStack(alignment: .top, spacing: 48) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Busiest right now").font(.wide(15, .semibold))
                    Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 7) {
                        ForEach(s.topProcesses ?? []) { p in
                            GridRow {
                                Text(p.name).lineLimit(1).gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                Text(p.memoryBytes.map(Size.text) ?? "").foregroundStyle(Color.hollowSoft)
                                Text("\(p.cpu.formatted(.number.precision(.fractionLength(1))))%")
                            }
                            .monospacedDigit()
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Traffic").font(.wide(15, .semibold))
                    let net = s.network ?? []
                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 7) {
                        fact("Download", rate(net.reduce(0) { $0 + $1.rxRateMbs }))
                        fact("Upload", rate(net.reduce(0) { $0 + $1.txRateMbs }))
                        if let io = s.diskIo { fact("Disk read", rate(io.readRate)); fact("Disk write", rate(io.writeRate)) }
                        if let swap = s.memory.swapUsed { fact("Swap", Size.text(swap)) }
                    }
                }
                .frame(width: 240, alignment: .leading)
            }
            // New names take the place of old ones at once, instead of sliding over each other.
            .transaction { $0.animation = nil }
        }
        .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The disk in Home's layers and colours, once Home has measured it. The deepest comes first.
    private var owners: [(Color, Double)] {
        guard let r = model.disk[""] else { return [] }
        return [(Owner.system.color, Double(r.total(.system) + r.unmeasured)), (Owner.you.color, Double(r.total(.you))), (Owner.apps.color, Double(r.total(.apps))), (Owner.caches.color, Double(r.total(.caches)))]
    }

    private func percent(_ p: Double) -> some View { Text("\(Int(p.rounded()))%").font(.wide(28)).monospacedDigit().contentTransition(.numericText()) }

    /// A hollow in the ground, filled as far as the number says.
    private func pocket(_ name: String, _ value: Double, _ detail: String, @ViewBuilder fill: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack { Color.hollow; fill() }.frame(height: 104).clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(.black.opacity(0.25), lineWidth: 2) }.accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 10) { percent(value); Text(name).fontWeight(.semibold).lineLimit(1) }
            Text(detail).foregroundStyle(Color.hollowSoft).monospacedDigit().lineLimit(2).padding(.top, -6)
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private func fact(_ name: String, _ value: String) -> some View {
        GridRow { Text(name).foregroundStyle(Color.hollowSoft); Text(value).monospacedDigit().gridColumnAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing) }
    }
    private func rate(_ mb: Double) -> String { "\(mb.formatted(.number.precision(.fractionLength(1)))) MB/s" }
}

/// One processor core: a sprout at rest, tall at work, in flower when it is nearly full.
private struct Plant: View {
    static let box: CGFloat = 136
    let load: Double
    let kind: Int
    let narrow: Bool

    var body: some View {
        let share = min(max(load, 0), 100) / 100, height = 14 + 92 * share, lean = [5.0, -4, 7, -6, 3][kind % 5]
        let bloom = min(max((share - 0.5) / 0.3, 0), 1), size = narrow ? 0.7 : 1
        ZStack(alignment: .bottom) {
            Stem(height: height, lean: lean).stroke(Color.pair(0x2a7d4f, 0x2fa37b), style: StrokeStyle(lineWidth: 4 * size, lineCap: .round))
            Leaves(height: height, lean: lean, size: size).fill(Color.pair(0x3aa866, 0x3cb98c))
            flower.scaleEffect(bloom * size).offset(x: lean, y: 15 - height)
        }
        .frame(width: 70, height: Self.box, alignment: .bottom)
    }

    private var flower: some View {
        let petal = [Color.pair(0xffd045, 0xffd769), .pair(0xf28a9a, 0xf7a3ac), .pair(0xffffff, 0xf4eee6)][kind % 3]
        return ZStack {
            ForEach(0..<8) { i in Ellipse().fill(petal).frame(width: 10, height: 15).offset(y: -9).rotationEffect(.degrees(Double(i) * 45)) }
            Circle().fill(Color.pair(0x8a4f16, 0x7a4514)).frame(width: 12, height: 12)
        }
        .frame(width: 30, height: 30)
    }

    private struct Stem: Shape {
        var height, lean: CGFloat
        var animatableData: CGFloat { get { height } set { height = newValue } }
        func path(in r: CGRect) -> Path {
            Path { p in p.move(to: CGPoint(x: r.midX, y: r.maxY)); p.addQuadCurve(to: CGPoint(x: r.midX + lean, y: r.maxY - height), control: CGPoint(x: r.midX - lean, y: r.maxY - height * 0.55)) }
        }
    }
    /// Two at the bottom, and another pair for every stretch the plant has grown.
    private struct Leaves: Shape {
        var height, lean, size: CGFloat
        var animatableData: CGFloat { get { height } set { height = newValue } }
        func path(in r: CGRect) -> Path {
            Path { p in
                for (i, at) in [10.0, 34, 58, 80].enumerated() {
                    let grown = min(max((height - at + 2) / 16, 0), 1) * size * (1 - CGFloat(i) * 0.14)
                    guard grown > 0.05 else { continue }
                    let t = at / height, x = r.midX + lean * (t * t - 2 * t * (1 - t)), y = r.maxY - (1.1 * t * (1 - t) + t * t) * height
                    for side in [-1.0, 1] {
                        let tip = CGPoint(x: x + side * 21 * grown, y: y - 13 * grown)
                        p.move(to: CGPoint(x: x, y: y))
                        p.addQuadCurve(to: tip, control: CGPoint(x: x + side * 7 * grown, y: y - 16 * grown))
                        p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x + side * 17 * grown, y: y + 2 * grown))
                    }
                }
            }
        }
    }
}

/// Memory: water that stands as high as it is full.
private struct Water: View {
    let level, phase: Double
    var body: some View {
        ZStack {
            Wave(level: level + 0.03, phase: 0.4 - phase * 0.6).fill(Color.pair(0x7cc4e8, 0x5b8fc9).opacity(0.55))
            Wave(level: level, phase: phase).fill(LinearGradient(colors: [.pair(0x4aa3d6, 0x3f74b8), .pair(0x23699c, 0x22457c)], startPoint: .top, endPoint: .bottom))
        }
    }
    private struct Wave: Shape {
        var level, phase: Double
        var animatableData: AnimatablePair<Double, Double> { get { AnimatablePair(level, phase) } set { level = newValue.first; phase = newValue.second } }
        func path(in r: CGRect) -> Path {
            Path { p in
                let top = r.maxY - r.height * min(max(level, 0), 1)
                p.move(to: CGPoint(x: r.minX, y: r.maxY))
                for x in stride(from: r.minX, through: r.maxX + 4, by: 4) { p.addLine(to: CGPoint(x: x, y: top + sin(x / 34 + phase * 1.6) * 3.5)) }
                p.addLine(to: CGPoint(x: r.maxX + 4, y: r.maxY)); p.closeSubpath()
            }
        }
    }
}

/// A disk: what is on it, layer on layer.
private struct Layers: View {
    let level: Double
    let layers: [(Color, Double)]
    var body: some View {
        GeometryReader { g in
            let all = layers.isEmpty ? [(Owner.system.color, 1.0)] : layers, sum = max(all.reduce(0) { $0 + $1.1 }, 1), full = g.size.height * min(max(level, 0), 1)
            ForEach(Array(all.enumerated()).reversed(), id: \.offset) { i, layer in
                let below = all[...i].reduce(0) { $0 + $1.1 } / sum
                Ground(top: g.size.height - full * below, hills: 7).fill(layer.0)
                    .overlay { Ground(top: g.size.height - full * below, hills: 7).stroke(Color.hollow.opacity(0.25), lineWidth: 1.5) }
            }
        }
    }
}

/// The battery: a store of twenty glowing seeds, one for every five percent.
private struct Seeds: View {
    let percent: Double
    var body: some View {
        let left = Int((min(max(percent, 0), 100) / 5).rounded()), low = percent < 20
        let glow = low ? Color(red: 0.96, green: 0.48, blue: 0.36) : Color(red: 1, green: 0.80, blue: 0.36)
        VStack(spacing: 5) {
            // Filled from the bottom, like a heap.
            ForEach([15, 10, 5, 0], id: \.self) { first in
                HStack(spacing: 14) {
                    ForEach(first..<first + 5, id: \.self) { i in
                        let on = i < left
                        Ellipse().fill(on ? AnyShapeStyle(RadialGradient(colors: [.white, glow], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 11)) : AnyShapeStyle(Color.white.opacity(0.09)))
                            .frame(width: 21, height: 16).rotationEffect(.degrees(i % 2 == 0 ? -14 : 12)).shadow(color: on ? glow.opacity(0.7) : .clear, radius: 5)
                    }
                }
                .offset(x: first % 10 == 0 ? -5 : 5)
            }
        }
    }
}
