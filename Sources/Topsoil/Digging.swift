import SwiftUI

/// Earth thrown out of the hole, from the bottom centre of its frame.
struct Dirt: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if !still {
            TimelineView(.animation(minimumInterval: 1 / 30)) { time in
                Canvas { c, size in
                    var r = Scatter(5)
                    let now = time.date.timeIntervalSinceReferenceDate
                    for i in 0..<14 {
                        let far = 22 + r.next() * (size.width / 2 - 30), up = size.height * (0.45 + r.next() * 0.5), w = 4 + r.next() * 6
                        let p = (now * 0.95 + Double(i) / 14 + r.next()).truncatingRemainder(dividingBy: 1)
                        // Most of it lands on the heap, to the right.
                        let x = size.width / 2 + (i % 4 == 0 ? -1 : 1) * far * p, y = size.height - up * 4 * p * (1 - p)
                        c.fill(Path(roundedRect: CGRect(x: x - w / 2, y: y - w / 2, width: w, height: w * 0.8), cornerRadius: w * 0.35), with: .color(i % 3 == 0 ? .pair(0x8a4f16, 0x8f5518) : .pair(0xc97a28, 0xb86d22)))
                    }
                }
            }
        }
    }
}

struct Heap: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.minX + r.width * 0.22, y: r.maxY), control2: CGPoint(x: r.minX + r.width * 0.28, y: r.minY))
            p.addCurve(to: CGPoint(x: r.maxX, y: r.maxY), control1: CGPoint(x: r.maxX - r.width * 0.28, y: r.minY), control2: CGPoint(x: r.maxX - r.width * 0.22, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// How far the search is. Without a number it only shows that something is happening.
struct DigBar: View {
    let value: Double?
    var dark = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        GeometryReader { g in
            let track = Capsule().fill(dark ? Color.white.opacity(0.14) : Color.line)
            let fill = dark ? Color(red: 0.48, green: 0.82, blue: 0.64) : Color.grass
            if let value {
                track.overlay(alignment: .leading) { Capsule().fill(fill).frame(width: max(g.size.width * value, 8)) }.animation(still ? nil : .smooth(duration: 1.2), value: value)
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { time in
                    let t = still ? 0.5 : (sin(time.date.timeIntervalSinceReferenceDate * 1.8) + 1) / 2
                    track.overlay(alignment: .leading) { Capsule().fill(fill).frame(width: g.size.width * 0.3).offset(x: g.size.width * 0.7 * t) }
                }
            }
        }
        .frame(height: 8).accessibilityElement().accessibilityLabel("Progress").accessibilityValue(value.map { "\(Int($0 * 100)) percent" } ?? "Working")
    }
}

/// A page that is waiting for Mole: the mole at work, where it is, and how far.
struct Digging: View {
    let title, text: String
    var value: Double?
    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottom) {
                Dirt().frame(width: 240, height: 110).padding(.bottom, 22)
                MoleFigure(mood: .digging, width: 150)
            }
            .accessibilityHidden(true)
            Text(title).font(.wide(20)).monospacedDigit().contentTransition(.numericText()).animation(.smooth, value: title)
            Text(text).foregroundStyle(Color.inkSoft).multilineTextAlignment(.center)
            DigBar(value: value).frame(width: 280).padding(.top, 4)
        }
        .padding(24).frame(minHeight: 0, maxHeight: .infinity).frame(maxWidth: .infinity).clipped()
    }
}
