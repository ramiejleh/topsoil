// Draws the app icon: a mole looking out of its burrow. Usage: swift make-icon.swift <out.iconset>
import AppKit

let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (points, scale) in [16, 32, 128, 256, 512].flatMap({ p in [(p, 1), (p, 2)] }) {
    let px = points * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    let tile = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: color(0.89, 0.95, 0.96), ending: color(0.66, 0.83, 0.93))!.draw(in: tile, angle: 90)
    tile.addClip()
    // The same layers as the app's Home: grass, soil, your files.
    func hill(_ top: CGFloat, _ c: NSColor) {
        let h = NSBezierPath()
        h.move(to: NSPoint(x: 60 * s, y: 60 * s)); h.line(to: NSPoint(x: 60 * s, y: (top - 60) * s))
        h.curve(to: NSPoint(x: 964 * s, y: (top - 60) * s), controlPoint1: NSPoint(x: 330 * s, y: (top + 50) * s), controlPoint2: NSPoint(x: 694 * s, y: (top + 50) * s))
        h.line(to: NSPoint(x: 964 * s, y: 60 * s)); h.close(); c.setFill(); h.fill()
    }
    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(ovalIn: NSRect(x: (x - w / 2) * s, y: (y - h / 2) * s, width: w * s, height: h * s)).fill() }
    func post(_ w: CGFloat, _ from: CGFloat, _ to: CGFloat, _ c: NSColor) {
        let p = NSBezierPath(); p.move(to: NSPoint(x: (512 - w / 2) * s, y: from * s)); p.line(to: NSPoint(x: (512 - w / 2) * s, y: (to - w / 2) * s))
        p.appendArc(withCenter: NSPoint(x: 512 * s, y: (to - w / 2) * s), radius: w / 2 * s, startAngle: 180, endAngle: 0, clockwise: true)
        p.line(to: NSPoint(x: (512 + w / 2) * s, y: from * s)); p.close(); c.setFill(); p.fill()
    }
    hill(520, color(0.18, 0.58, 0.38)); hill(470, color(0.92, 0.58, 0.22)); hill(250, color(0.56, 0.42, 0.84))
    let tunnel = NSBezierPath(rect: NSRect(x: 322 * s, y: 60 * s, width: 380 * s, height: 480 * s))
    color(0.17, 0.125, 0.10).setFill(); tunnel.fill()
    post(320, 60, 750, color(0.42, 0.34, 0.29))
    oval(436, 622, 30, 30, color(0.10, 0.07, 0.05)); oval(588, 622, 30, 30, color(0.10, 0.07, 0.05))
    oval(512, 560, 156, 104, color(0.86, 0.70, 0.62)); oval(512, 588, 66, 46, color(0.84, 0.42, 0.44))
    oval(372, 500, 112, 74, color(0.86, 0.70, 0.62)); oval(652, 500, 112, 74, color(0.86, 0.70, 0.62))
    NSGraphicsContext.current?.flushGraphics()
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
}
