import AppKit

let folder = "../build/Monitor.iconset"
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
for d in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let size = d * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let tr = NSAffineTransform()
    tr.scale(by: CGFloat(size) / 1024)
    tr.concat()
    let box = NSBezierPath(
      roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 195, yRadius: 195)
    NSGradient(
      starting: NSColor(srgbRed: 0.02, green: 0.22, blue: 0.42, alpha: 1),
      ending: NSColor(srgbRed: 0.04, green: 0.60, blue: 0.62, alpha: 1))!.draw(in: box, angle: 62)
    let wave = NSBezierPath()
    wave.move(to: NSPoint(x: 209, y: 484))
    for (x, y) in [(361, 484), (447, 742), (563, 295), (648, 537), (805, 537)] {
      wave.line(to: NSPoint(x: x, y: y))
    }
    wave.lineWidth = 68
    wave.lineJoinStyle = .round
    wave.lineCapStyle = .round
    NSColor.white.setStroke()
    wave.stroke()
    let file = "\(folder)/icon_\(d)x\(d)" + (scale == 1 ? "" : "@2x") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    NSGraphicsContext.current = nil
  }
}
