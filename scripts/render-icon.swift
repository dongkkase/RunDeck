import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func render(_ pixels: Int, to url: URL) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let scale = CGFloat(pixels) / 1024
    ctx.cgContext.scaleBy(x: scale, y: scale)

    let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 189, yRadius: 189)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.shadowBlurRadius = 28 * scale
    shadow.shadowOffset = NSSize(width: 0, height: -16 * scale)
    shadow.set()
    color(0x282568).setFill()
    plate.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0x9996ff), color(0x6755e9), color(0x4034ae)])!.draw(in: plate, angle: -65)
    NSColor.white.withAlphaComponent(0.23).setStroke()
    plate.lineWidth = 6
    plate.stroke()

    for (offset, tint) in [(CGFloat(-72), 0xac9aff), (-36, 0xd4cfff), (0, 0x28254b)] {
        let shape = NSBezierPath(roundedRect: NSRect(x: 213, y: 312 + offset, width: 598, height: 454),
                                 xRadius: 98, yRadius: 98)
        color(tint).setFill()
        shape.fill()
        if offset == 0 {
            NSGradient(colors: [color(0x393360), color(0x18172b)])!.draw(in: shape, angle: -70)
            NSColor.white.withAlphaComponent(0.25).setStroke()
            shape.lineWidth = 6
            shape.stroke()
        }
    }
    let glyph = NSBezierPath()
    glyph.move(to: NSPoint(x: 361, y: 635))
    glyph.line(to: NSPoint(x: 463, y: 533))
    glyph.line(to: NSPoint(x: 361, y: 431))
    glyph.move(to: NSPoint(x: 552, y: 431))
    glyph.line(to: NSPoint(x: 672, y: 431))
    glyph.lineWidth = 52
    glyph.lineCapStyle = .round
    glyph.lineJoinStyle = .round
    NSColor.white.setStroke()
    glyph.stroke()

    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
        try render(base * scale, to: output.appendingPathComponent(name))
    }
}
