// Draws the app icon: a mound of earth with a burrow in it. Usage: swift make-icon.swift <out.iconset>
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
    color(0.80, 0.86, 0.72).setFill(); tile.fill()
    tile.addClip()
    let hill = NSBezierPath()
    hill.move(to: NSPoint(x: 60 * s, y: 60 * s)); hill.line(to: NSPoint(x: 60 * s, y: 330 * s))
    hill.curve(to: NSPoint(x: 964 * s, y: 330 * s), controlPoint1: NSPoint(x: 330 * s, y: 860 * s), controlPoint2: NSPoint(x: 694 * s, y: 860 * s))
    hill.line(to: NSPoint(x: 964 * s, y: 60 * s)); hill.close()
    color(0.24, 0.44, 0.20).setFill(); hill.fill()
    let hole = NSBezierPath()
    hole.move(to: NSPoint(x: 340 * s, y: 60 * s)); hole.line(to: NSPoint(x: 340 * s, y: 330 * s))
    hole.appendArc(withCenter: NSPoint(x: 512 * s, y: 330 * s), radius: 172 * s, startAngle: 180, endAngle: 0, clockwise: true)
    hole.line(to: NSPoint(x: 684 * s, y: 60 * s)); hole.close()
    color(0.13, 0.10, 0.08).setFill(); hole.fill()
    NSGraphicsContext.current?.flushGraphics()
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
}
