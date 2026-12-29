import AppKit

let path = "build/Island.iconset"
try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = base * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 84, y: 84, width: 856, height: 856), xRadius: 196, yRadius: 196)
    NSGradient(
      starting: NSColor(calibratedRed: 0.07, green: 0.1, blue: 0.17, alpha: 1),
      ending: NSColor(calibratedRed: 0.18, green: 0.29, blue: 0.34, alpha: 1))!.draw(
        in: tile, angle: 55)
    let pill = NSBezierPath(
      roundedRect: NSRect(x: 166, y: 356, width: 692, height: 312), xRadius: 156, yRadius: 156)
    NSColor.black.setFill()
    pill.fill()
    NSColor.white.withAlphaComponent(0.22).setStroke()
    pill.lineWidth = 6
    pill.stroke()
    NSColor(calibratedRed: 0.4, green: 0.92, blue: 0.73, alpha: 1).setFill()
    for (i, h) in [64, 124, 188, 114, 54].enumerated() {
      NSBezierPath(
        roundedRect: NSRect(x: 280 + i * 50, y: 512 - h / 2, width: 30, height: h), xRadius: 15,
        yRadius: 15
      ).fill()
    }
    NSBezierPath(ovalIn: NSRect(x: 670, y: 470, width: 84, height: 84)).fill()
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: path + "/" + name))
  }
}
