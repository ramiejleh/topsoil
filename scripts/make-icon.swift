// Draws the app icon: the app's own mole looking out of its burrow.
// swiftc -parse-as-library scripts/make-icon.swift Sources/Topsoil/MoleFigure.swift, then run it with <out.iconset>
import SwiftUI

struct Icon: View {
    /// The same layers as the app's Home: grass, soil, your files.
    private func hill(_ top: CGFloat, _ color: Color) -> some View {
        Path { p in
            p.move(to: CGPoint(x: 0, y: 824)); p.addLine(to: CGPoint(x: 0, y: top + 50))
            p.addCurve(to: CGPoint(x: 824, y: top + 50), control1: CGPoint(x: 250, y: top - 50), control2: CGPoint(x: 574, y: top - 50))
            p.addLine(to: CGPoint(x: 824, y: 824)); p.closeSubpath()
        }
        .fill(color)
    }
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.37, green: 0.65, blue: 0.84), Color(red: 0.71, green: 0.85, blue: 0.92)], startPoint: .top, endPoint: .bottom)
            hill(535, Color(red: 0.18, green: 0.58, blue: 0.38))
            hill(580, Color(red: 0.92, green: 0.58, blue: 0.22))
            hill(745, Color(red: 0.56, green: 0.42, blue: 0.84))
            MoleFigure(width: 700).position(x: 412, y: 412)
        }
        .frame(width: 824, height: 824).clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous)).frame(width: 1024, height: 1024)
    }
}

@main struct MakeIcon {
    @MainActor static func main() throws {
        let out = CommandLine.arguments[1]
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        for (points, scale) in [16, 32, 128, 256, 512].flatMap({ p in [(p, 1), (p, 2)] }) {
            let r = ImageRenderer(content: Icon())
            r.scale = CGFloat(points * scale) / 1024
            try NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
        }
    }
}
