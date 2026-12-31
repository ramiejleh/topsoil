import SwiftUI

/// Topsoil's mole: velvet fur, a big pink nose, digging hands and a miner's helmet. It looks out of its hole.
/// Drawn in a box of 200 by 190 and scaled from there. The app icon is made from this file too, so it stands alone.
struct MoleFigure: View {
    enum Mood { case calm, digging, happy }
    var mood = Mood.calm
    var width: CGFloat = 200
    var earth = Color(red: 0.86, green: 0.53, blue: 0.20)
    var hole = true
    /// Behind a solid heap that grows out of the ground, for a place where the ground is drawn. The ground is at y 161, and slopes this much.
    var mound: Angle?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var blink = false
    @State private var sniff = false
    @State private var petted = false

    private static let fur = rgb(0x7d6675), furDeep = rgb(0x57434f), furLight = rgb(0x9a8291), cream = rgb(0xf3ddcf), pink = rgb(0xf7a3ac), rose = rgb(0xee7f90), dark = rgb(0x2a1a22), yellow = rgb(0xffc83d), amber = rgb(0xe79a1c)
    private static func rgb(_ v: Int) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }

    private var now: Mood { mood == .calm && petted ? .happy : mood }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mood != .digging || still)) { time in
            let t = mood == .digging && !still ? time.date.timeIntervalSinceReferenceDate * 10 : 0
            figure(t)
        }
        .frame(width: 200, height: 190).scaleEffect(width / 200).frame(width: width, height: width * 0.95)
        .contentShape(Rectangle()).onHover { over in withAnimation(.spring(duration: 0.35, bounce: 0.45)) { petted = over } }
        .animation(still ? nil : .spring(duration: 0.5, bounce: 0.4), value: mood)
        .task(id: mood) {
            guard mood == .calm, !still else { blink = false; return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.4))
                withAnimation(.easeOut(duration: 0.07)) { blink = true }
                try? await Task.sleep(for: .milliseconds(130))
                withAnimation(.easeOut(duration: 0.1)) { blink = false }
                for _ in 0..<2 {
                    withAnimation(.easeInOut(duration: 0.12)) { sniff = true }
                    try? await Task.sleep(for: .milliseconds(140))
                    withAnimation(.easeInOut(duration: 0.12)) { sniff = false }
                    try? await Task.sleep(for: .milliseconds(140))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func figure(_ t: Double) -> some View {
        let happy = now == .happy, up: CGFloat = happy ? -8 : 0
        return ZStack {
            if hole, mound == nil { Ellipse().fill(Self.rgb(0x2b2019)).frame(width: 176, height: 46).position(x: 100, y: 156) }
            ZStack {
                if happy {
                    ForEach([-1.0, 1], id: \.self) { side in
                        Path { p in p.move(to: CGPoint(x: 100 + side * 44, y: 146)); p.addQuadCurve(to: CGPoint(x: 100 + side * 80, y: 116), control: CGPoint(x: 100 + side * 76, y: 142)) }
                            .stroke(Self.furDeep, style: StrokeStyle(lineWidth: 24, lineCap: .round))
                    }
                }
                body(happy)
                head(happy)
            }
            .rotationEffect(.degrees(sin(t) * 3.5), anchor: UnitPoint(x: 0.5, y: 0.9))
            .offset(y: up + (t == 0 ? 0 : abs(cos(t)) * -5))
            // The front of the hole hides the rest of it.
            .mask { Rectangle().frame(width: 200, height: 260).position(x: 100, y: 34) }
            if let mound { heap.rotationEffect(mound, anchor: UnitPoint(x: 0.5, y: 161.0 / 190)) } else if hole { rim }
            paw(-1, t, happy)
            paw(1, t, happy)
        }
    }

    private func body(_ happy: Bool) -> some View {
        ZStack {
            Ellipse().fill(LinearGradient(colors: [Self.fur, Self.furDeep], startPoint: .top, endPoint: .bottom)).frame(width: 132, height: 160).position(x: 100, y: 118)
            Ellipse().fill(Self.cream.opacity(0.85)).frame(width: 78, height: 80).position(x: 100, y: 160)
        }
    }

    private func head(_ happy: Bool) -> some View {
        ZStack {
            ForEach([-1.0, 1], id: \.self) { side in
                ZStack { Circle().fill(Self.furDeep).frame(width: 28); Circle().fill(Self.pink).frame(width: 15) }.position(x: 100 + side * 60, y: 66)
            }
            // The head, and a soft light on it from above.
            Ellipse().fill(Self.fur).overlay { Ellipse().fill(RadialGradient(colors: [Self.furLight, Self.furLight.opacity(0)], center: UnitPoint(x: 0.42, y: 0.2), startRadius: 2, endRadius: 70)) }
                .frame(width: 136, height: 112).position(x: 100, y: 84)
            ForEach([-1.0, 1], id: \.self) { side in
                Ellipse().fill(Self.rose.opacity(0.5)).frame(width: 23, height: 14).position(x: 100 + side * 50, y: 103)
                eye(happy).position(x: 100 + side * 33, y: 84)
                Path { p in
                    for i in 0..<2 {
                        let y = 109 + Double(i) * 8
                        p.move(to: CGPoint(x: 100 + side * 38, y: y)); p.addQuadCurve(to: CGPoint(x: 100 + side * 70, y: y - 3 + Double(i) * 8), control: CGPoint(x: 100 + side * 56, y: y - 3))
                    }
                }
                .stroke(Self.cream.opacity(0.75), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
            Ellipse().fill(Self.cream).frame(width: 66, height: 46).position(x: 100, y: 112)
            mouth(happy)
            nose.scaleEffect(sniff ? 1.09 : 1, anchor: .bottom).position(x: 100, y: 98)
            helmet.position(x: 100, y: 38)
        }
    }

    @ViewBuilder private func eye(_ happy: Bool) -> some View {
        if happy {
            Path { p in p.move(to: CGPoint(x: 1, y: 14)); p.addQuadCurve(to: CGPoint(x: 21, y: 14), control: CGPoint(x: 11, y: -3)) }
                .stroke(Self.dark, style: StrokeStyle(lineWidth: 4.5, lineCap: .round)).frame(width: 22, height: 20)
        } else {
            ZStack {
                Ellipse().fill(Self.dark).frame(width: 19, height: 22)
                Circle().fill(.white).frame(width: 7).offset(x: -3, y: -5)
                Circle().fill(.white.opacity(0.7)).frame(width: 3).offset(x: 4, y: 5)
            }
            .scaleEffect(y: blink ? 0.1 : mood == .digging ? 0.72 : 1).frame(width: 22, height: 22)
        }
    }

    private var nose: some View {
        Ellipse().fill(LinearGradient(colors: [Self.pink, Self.rose], startPoint: .top, endPoint: .bottom)).frame(width: 36, height: 26)
            .overlay { Ellipse().fill(.white.opacity(0.75)).frame(width: 11, height: 6).rotationEffect(.degrees(-14)).offset(x: -6, y: -6) }
    }

    @ViewBuilder private func mouth(_ happy: Bool) -> some View {
        if happy {
            Path { p in p.move(to: CGPoint(x: 86, y: 116)); p.addLine(to: CGPoint(x: 114, y: 116)); p.addQuadCurve(to: CGPoint(x: 86, y: 116), control: CGPoint(x: 100, y: 144)) }.fill(Self.dark)
            Ellipse().fill(Self.rose).frame(width: 12, height: 6).position(x: 100, y: 126)
        } else {
            Path { p in
                p.move(to: CGPoint(x: 100, y: 110)); p.addLine(to: CGPoint(x: 100, y: 117))
                p.move(to: CGPoint(x: 86, y: 117)); p.addQuadCurve(to: CGPoint(x: 100, y: 117), control: CGPoint(x: 93, y: 126)); p.addQuadCurve(to: CGPoint(x: 114, y: 117), control: CGPoint(x: 107, y: 126))
            }
            .stroke(Self.dark, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
        }
    }

    private var helmet: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Self.rgb(0xfff3b8).opacity(0.55), Self.rgb(0xfff3b8).opacity(0)], center: .center, startRadius: 8, endRadius: 44)).frame(width: 90).offset(y: -4)
            UnevenRoundedRectangle(topLeadingRadius: 46, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 46).fill(LinearGradient(colors: [Self.rgb(0xffdb6b), Self.yellow], startPoint: .top, endPoint: .bottom)).frame(width: 94, height: 46)
            Capsule().fill(.white.opacity(0.5)).frame(width: 22, height: 7).rotationEffect(.degrees(-34)).offset(x: -30, y: -8)
            Capsule().fill(Self.amber).frame(width: 118, height: 12).offset(y: 22)
            Circle().fill(Self.rgb(0x6d5a63)).frame(width: 30).offset(y: -2)
            Circle().fill(RadialGradient(colors: [.white, Self.rgb(0xffeb9a)], center: .center, startRadius: 2, endRadius: 12)).frame(width: 21).offset(y: -2)
        }
    }

    /// Earth thrown up around the hole.
    private var rim: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 2, y: 174))
                p.addCurve(to: CGPoint(x: 42, y: 156), control1: CGPoint(x: 6, y: 163), control2: CGPoint(x: 22, y: 156))
                p.addCurve(to: CGPoint(x: 100, y: 164), control1: CGPoint(x: 62, y: 156), control2: CGPoint(x: 76, y: 164))
                p.addCurve(to: CGPoint(x: 158, y: 156), control1: CGPoint(x: 124, y: 164), control2: CGPoint(x: 138, y: 156))
                p.addCurve(to: CGPoint(x: 198, y: 174), control1: CGPoint(x: 178, y: 156), control2: CGPoint(x: 194, y: 163))
                p.addCurve(to: CGPoint(x: 100, y: 193), control1: CGPoint(x: 202, y: 188), control2: CGPoint(x: 150, y: 193))
                p.addCurve(to: CGPoint(x: 2, y: 174), control1: CGPoint(x: 50, y: 193), control2: CGPoint(x: -2, y: 188))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [earth, Color(red: 0.76, green: 0.45, blue: 0.15)], startPoint: .top, endPoint: .bottom))
            ForEach(Array([(30.0, 172.0, 9.0), (74, 179, 7), (124, 176, 10), (166, 172, 8), (100, 186, 6)].enumerated()), id: \.offset) { _, s in
                Ellipse().fill(.black.opacity(0.14)).frame(width: s.2, height: s.2 * 0.7).position(x: s.0, y: s.1)
            }
        }
    }

    /// The same earth as the ground, so it has no edge at the bottom.
    private var heap: some View {
        let top = Path { p in
            p.move(to: CGPoint(x: -36, y: 171))
            p.addCurve(to: CGPoint(x: 50, y: 147), control1: CGPoint(x: -4, y: 169), control2: CGPoint(x: 8, y: 148))
            p.addCurve(to: CGPoint(x: 150, y: 147), control1: CGPoint(x: 82, y: 145), control2: CGPoint(x: 118, y: 145))
            p.addCurve(to: CGPoint(x: 236, y: 171), control1: CGPoint(x: 192, y: 148), control2: CGPoint(x: 204, y: 169))
        }
        return ZStack {
            Path { p in p.addPath(top); p.addQuadCurve(to: CGPoint(x: -36, y: 171), control: CGPoint(x: 100, y: 196)) }.fill(earth)
            top.stroke(Self.rgb(0x2b2019).opacity(0.22), lineWidth: 1.9)
            ForEach(Array([(14.0, 164.0, 8.0), (78, 160, 7), (118, 166, 10), (184, 163, 9)].enumerated()), id: \.offset) { _, s in
                Ellipse().fill(.black.opacity(0.14)).frame(width: s.2, height: s.2 * 0.7).position(x: s.0, y: s.1)
            }
        }
    }

    /// Broad hands made for digging, holding on to the edge.
    private func paw(_ side: Double, _ t: Double, _ happy: Bool) -> some View {
        ZStack {
            ForEach(0..<4) { i in
                let a = Double(i) - 1.5
                ZStack(alignment: .bottom) {
                    Capsule().fill(Self.pink).frame(width: 10, height: 20)
                    Capsule().fill(Self.cream).frame(width: 6, height: 8).offset(y: 3)
                }
                .offset(y: 11).rotationEffect(.degrees(-a * 19)).offset(x: a * 7.5)
            }
            Ellipse().fill(LinearGradient(colors: [Self.pink, Self.rose], startPoint: .top, endPoint: .bottom)).frame(width: 39, height: 27)
        }
        .rotationEffect(.degrees(happy ? 180 + side * 20 : side * -8 + sin(t) * 16))
        .position(x: 100 + side * (happy ? 82 : 57), y: (happy ? 104 : 153) + side * sin(t) * 13)
    }
}
