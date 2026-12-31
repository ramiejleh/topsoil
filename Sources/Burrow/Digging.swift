import SwiftUI

/// Looks out of its hole. While Mole is looking for space it digs.
struct MoleFigure: View {
    var digging = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !digging || still)) { time in
            let t = digging && !still ? time.date.timeIntervalSinceReferenceDate * 11 : 0
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 26)
                    .fill(LinearGradient(stops: [.init(color: .pair(0x6a564b, 0x7d685c), location: 0.5), .init(color: .hollow, location: 0.8)], startPoint: .top, endPoint: .bottom)).frame(width: 52, height: 72)
                HStack(spacing: 17) { eye; eye }.foregroundStyle(Color(red: 0.1, green: 0.07, blue: 0.05)).padding(.top, 15)
                Ellipse().fill(Self.skin).frame(width: 24, height: 16).padding(.top, 19)
                Ellipse().fill(Color(red: 0.84, green: 0.42, blue: 0.44)).frame(width: 10, height: 7).padding(.top, 19)
                HStack(spacing: 28) { paw.offset(y: sin(t) * 6); paw.offset(y: -sin(t) * 6) }.padding(.top, 33)
            }
            .frame(width: 52, height: 72, alignment: .top)
            .rotationEffect(.degrees(sin(t) * 3), anchor: .bottom).offset(y: abs(cos(t)) * -2 * (t == 0 ? 0 : 1))
        }
    }
    private static let skin = Color(red: 0.86, green: 0.70, blue: 0.62)
    private var eye: some View { Circle().frame(width: 4, height: 4) }
    private var paw: some View { Capsule().fill(Self.skin).frame(width: 15, height: 10) }
}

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
                Dirt().frame(width: 200, height: 90).padding(.bottom, 26)
                MoleFigure(digging: true).padding(.bottom, 6)
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 14, bottomTrailingRadius: 14, topTrailingRadius: 16).fill(Color.pair(0xea9438, 0xdd852e)).frame(width: 190, height: 30)
                    .overlay(alignment: .top) { Capsule().fill(Color.grass).frame(height: 7) }
            }
            .frame(height: 122).accessibilityHidden(true)
            Text(title).font(.wide(20)).monospacedDigit().contentTransition(.numericText()).animation(.smooth, value: title)
            Text(text).foregroundStyle(Color.inkSoft).multilineTextAlignment(.center)
            DigBar(value: value).frame(width: 280).padding(.top, 4)
        }
        .padding(24).frame(minHeight: 0, maxHeight: .infinity).frame(maxWidth: .infinity).clipped()
    }
}
