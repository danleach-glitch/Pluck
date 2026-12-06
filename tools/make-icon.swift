// Draws the Pluck app icon ("Pulled line", option B) into Resources/AppIcon.icns.
// Usage: swift tools/make-icon.swift
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

/// Draws in a 100×100 design space (y down), matching design/icon-options.html.
func drawIcon(_ ctx: CGContext, pixels: Int) {
    let s = CGFloat(pixels)
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: 1, y: -1)
    // macOS icon grid: the rounded square is ~80.5% of the canvas, centred.
    let inset = s * 0.0977
    ctx.translateBy(x: inset, y: inset)
    let unit = (s - inset * 2) / 100
    ctx.scaleBy(x: unit, y: unit)

    let tile = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerWidth: 22.5, cornerHeight: 22.5, transform: nil)

    // Soft shadow under the tile.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -1.2 * unit), blur: 3 * unit, color: color(0x000000, 0.28))
    ctx.addPath(tile); ctx.setFillColor(color(0xffd84a)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    let grad = CGGradient(colorsSpace: nil, colors: [color(0xffe866), color(0xffc93a)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: 100), options: [])

    func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
    }
    let ink = color(0x1b1c22)
    ctx.setFillColor(ink)
    for b in [bar(20, 24, 60, 9), bar(20, 62, 60, 9), bar(20, 76, 40, 9)] { ctx.addPath(b); ctx.fillPath() }

    // Empty slot the line was pulled from.
    ctx.saveGState()
    ctx.setStrokeColor(color(0x1b1c22, 0.3))
    ctx.setLineWidth(1.5)
    ctx.setLineDash(phase: 0, lengths: [3, 3])
    ctx.addPath(bar(20, 43, 60, 9)); ctx.strokePath()
    ctx.restoreGState()

    // The pulled line, lifted with a shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2.5 * unit), blur: 4 * unit, color: color(0x000000, 0.35))
    ctx.setFillColor(color(0xffffff))
    ctx.addPath(bar(30, 37, 60, 13)); ctx.fillPath()
    ctx.restoreGState()

    ctx.restoreGState()
}

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawIcon(NSGraphicsContext.current!.cgContext, pixels: pixels)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try png(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let out = outDir.appendingPathComponent("AppIcon.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try p.run(); p.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print(p.terminationStatus == 0 ? "Wrote \(out.path)" : "iconutil failed")
