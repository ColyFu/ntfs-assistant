import AppKit

let dir = URL(fileURLWithPath: ".build/Drive.iconset")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for sz in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = sz * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    func color(_ c: Int) -> NSColor {
      NSColor(
        srgbRed: CGFloat(c >> 16) / 255, green: CGFloat((c >> 8) & 255) / 255,
        blue: CGFloat(c & 255) / 255, alpha: 1)
    }
    func box(
      _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ a: Int, _ b: Int
    ) {
      let p = NSBezierPath(
        roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
      NSGradient(starting: color(a), ending: color(b))!.draw(in: p, angle: 90)
    }
    box(100, 90, 824, 824, 185, 0x073762, 0x18a8b5)
    box(206, 244, 612, 476, 85, 0x092d4b, 0x49778b)
    box(206, 322, 612, 430, 85, 0xb9d9e2, 0xf8fcff)
    box(252, 274, 328, 23, 10, 0x638da0, 0x9ab6c1)
    box(697, 267, 54, 42, 21, 0x30e6b4, 0xabffda)
    let arrows = NSBezierPath()
    arrows.lineWidth = 42
    arrows.lineCapStyle = .round
    arrows.lineJoinStyle = .round
    for i in [0, 1] {
      func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        i == 0 ? NSPoint(x: x, y: y) : NSPoint(x: 1024 - x, y: 1074 - y)
      }
      arrows.move(to: pt(424, 422))
      arrows.line(to: pt(424, 652))
      arrows.move(to: pt(350, 578))
      arrows.line(to: pt(424, 652))
      arrows.line(to: pt(498, 578))
    }
    color(0x116a85).setStroke()
    arrows.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let file = "icon_\(sz)x\(sz)" + (scale == 2 ? "@2x" : "") + ".png"
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(file))
  }
}
