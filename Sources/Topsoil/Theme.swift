import SwiftUI
import TopsoilKit

/// Topsoil is drawn as a piece of ground: sky above, earth below. Day in light mode, night in dark.
extension Color {
    static let skyTop = pair(0x5ea6d6, 0x1b2446)
    static let skyLow = pair(0xb4d9ea, 0x3b4876)
    static let surface = pair(0xf3f6ee, 0x2a231e)
    static let raised = pair(0xffffff, 0x3a3029)
    static let ink = pair(0x231c17, 0xf4eee6)
    static let inkSoft = pair(0x5b544c, 0xc3b8ab)
    static let line = pair(0xdde3d5, 0x453a32)
    static let grass = pair(0x2f9360, 0x279070)
    /// Inside a burrow it is dark, whatever the time of day.
    static let hollow = pair(0x2b2019, 0x17110d)
    static let hollowInk = Color(white: 0.96)
    static let hollowSoft = Color(red: 0.80, green: 0.74, blue: 0.68)
    static let action = pair(0x1f6b44, 0x7ad0a4)
    static let actionInk = pair(0xffffff, 0x10261b)
}

extension Font {
    /// Wide letters, low and broad like the ground, for titles and the numbers that matter.
    static func wide(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight).width(.expanded) }
}

/// Tells its content whether the pointer is on it.
struct Hover<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var over = false
    var body: some View { content(over).onHover { over = $0 }.animation(.easeOut(duration: 0.12), value: over) }
}

struct Pill: ButtonStyle {
    var main = false
    var dark = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        Hover { over in c.label
            .font(.system(size: 13, weight: main ? .semibold : .medium)).lineLimit(1)
            .padding(.horizontal, main ? 16 : 13).frame(height: 32)
            .foregroundStyle(main ? Color.actionInk : dark ? .hollowInk : .ink)
            .background { Capsule().fill(main ? Color.action : dark ? .white.opacity(over && enabled ? 0.24 : 0.12) : .raised).overlay { if over, enabled, !dark { Capsule().fill((main ? Color.actionInk : .ink).opacity(main ? 0.16 : 0.10)) } } }
            .opacity(enabled ? (c.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Capsule())
        }
    }
}

/// A row that answers to the pointer.
struct RowButton: ButtonStyle {
    var on = false
    func makeBody(configuration c: Configuration) -> some View {
        Hover { over in c.label.contentShape(Rectangle())
            .background(on ? AnyShapeStyle(Color.grass.opacity(0.18)) : AnyShapeStyle(Color.ink.opacity(over ? 0.06 : 0)), in: RoundedRectangle(cornerRadius: 10))
            .opacity(c.isPressed ? 0.75 : 1) }
    }
}

/// Two or three ways to see the same thing.
struct Choice<Value: Hashable>: View {
    @Binding var value: Value
    let options: [(String, Value)]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.1) { title, v in
                Button { value = v } label: {
                    Hover { over in
                        Text(title).font(.system(size: 13, weight: value == v ? .semibold : .regular)).foregroundStyle(value == v ? Color.surface : .ink)
                            .padding(.horizontal, 12).frame(height: 28).background(value == v ? Color.ink : .ink.opacity(over ? 0.1 : 0), in: Capsule()).contentShape(Capsule())
                    }
                }
                .buttonStyle(.plain).accessibilityAddTraits(value == v ? .isSelected : [])
            }
        }
        .padding(2).background(Color.raised, in: Capsule())
    }
}

/// The ground from one depth down. Every layer has the same hills, so a layer is equally thick everywhere.
struct Ground: Shape {
    var top: CGFloat
    var hills: CGFloat = 14
    var animatableData: CGFloat { get { top } set { top = newValue } }

    static func hill(_ x: CGFloat, in width: CGFloat, _ hills: CGFloat) -> CGFloat {
        let t = x / max(width, 1) * 2 * .pi
        return hills * (0.6 * sin(t * 0.9 + 0.6) + 0.4 * sin(t * 1.7 + 2.1))
    }
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: r.height))
            for x in stride(from: 0, through: r.width + 8, by: 8) { p.addLine(to: CGPoint(x: x, y: min(top + Self.hill(x, in: r.width, hills), r.height))) }
            p.addLine(to: CGPoint(x: r.width + 8, y: r.height))
            p.closeSubpath()
        }
    }
}

struct Sky: View {
    /// Not behind small text, where they look like specks.
    var stars = false
    var from: CGFloat = 0
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        LinearGradient(colors: [.skyTop, .skyLow], startPoint: .top, endPoint: .bottom)
            .overlay {
                if stars, scheme == .dark {
                    Canvas { c, size in
                        var r = Scatter(7)
                        for _ in 0..<34 {
                            let d = 1 + r.next() * 1.4
                            let at = CGRect(x: r.next() * size.width, y: r.next() * size.height, width: d, height: d), shine = Color.white.opacity(0.25 + r.next() * 0.5)
                            if at.minY >= from { c.fill(Path(ellipseIn: at), with: .color(shine)) }
                        }
                    }
                }
            }
            .gesture(WindowDragGesture())
            .accessibilityHidden(true)
    }
}

/// The same "random" places every time, so stars and stones stay put.
struct Scatter {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> CGFloat {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return CGFloat(s % 10_000) / 10_000
    }
}

/// The frame every page but Home shares: its name under the sky, what it does, its buttons, then the content below ground.
struct PageLayout<Controls: View, Options: View, Content: View>: View {
    var title: String?
    let about: String
    @ViewBuilder var controls: Controls
    @ViewBuilder var options: Options
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if let title { Text(title).font(.wide(22)).lineLimit(1).truncationMode(.head).accessibilityAddTraits(.isHeader) } else { PlaceNames() }
                    Spacer(minLength: 12)
                    controls
                }
                .frame(height: 36)
                HStack(alignment: .top, spacing: 8) {
                    Text(about).foregroundStyle(Color.ink.opacity(0.88)).lineLimit(3).frame(maxWidth: 620, alignment: .leading)
                    Spacer(minLength: 12)
                    options
                }
            }
            .padding(.horizontal, 28).padding(.top, 62).padding(.bottom, 26)
            .background {
                ZStack {
                    Sky()
                    GeometryReader { g in
                        Ground(top: g.size.height - 12, hills: 6).fill(Color.grass)
                        Ground(top: g.size.height - 7, hills: 6).fill(Color.surface)
                    }
                    .allowsHitTesting(false)
                }
            }
            .layoutPriority(1)
            content.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .buttonStyle(Pill()).foregroundStyle(Color.ink)
    }
}

/// The pages of one place stand next to each other as its title.
struct PlaceNames: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 18) {
            ForEach(model.page.neighbours) { p in
                let here = p == model.page
                Button { model.page = p } label: {
                    Hover { over in Text(p.rawValue).font(.wide(20, here ? .bold : .medium)).foregroundStyle(Color.ink.opacity(here || over ? 1 : 0.68)).lineLimit(1).fixedSize().contentShape(Rectangle()) }
                }
                .buttonStyle(.plain).accessibilityAddTraits(here ? [.isSelected, .isHeader] : [])
            }
        }
    }
}

/// What an empty, waiting or failed page says, with the one thing to do about it.
struct Message<Action: View>: View {
    let title: String
    let text: String
    var busy = false
    @ViewBuilder var action: Action
    var body: some View {
        VStack(spacing: 12) {
            if busy { ProgressView().controlSize(.regular) }
            Text(title).font(.wide(18, .semibold))
            if !text.isEmpty { Text(text).foregroundStyle(Color.inkSoft).multilineTextAlignment(.center).frame(maxWidth: 420) }
            action
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
extension Message where Action == EmptyView {
    init(_ title: String, _ text: String = "", busy: Bool = false) { self.init(title: title, text: text, busy: busy) { EmptyView() } }
}
