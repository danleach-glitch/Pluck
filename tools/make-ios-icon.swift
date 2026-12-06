// Draws the iOS app icon: the Mac icon's design, full-bleed and opaque (iOS
// rounds the corners itself). Usage: swift tools/make-ios-icon.swift
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1]
    : "iOS/Pluck/Assets.xcassets/AppIcon.appiconset/AppIcon.png")

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

let pixels = 1024
let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let unit = CGFloat(pixels) / 100
ctx.translateBy(x: 0, y: CGFloat(pixels))
ctx.scaleBy(x: unit, y: -unit)

let grad = CGGradient(colorsSpace: nil, colors: [color(0xffe866), color(0xffc93a)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: 100), options: [])

func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
}
ctx.setFillColor(color(0x1b1c22))
for b in [bar(20, 24, 60, 9), bar(20, 62, 60, 9), bar(20, 76, 40, 9)] { ctx.addPath(b); ctx.fillPath() }

ctx.saveGState()
ctx.setStrokeColor(color(0x1b1c22, 0.3))
ctx.setLineWidth(1.5)
ctx.setLineDash(phase: 0, lengths: [3, 3])
ctx.addPath(bar(20, 43, 60, 9)); ctx.strokePath()
ctx.restoreGState()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -2.5 * unit), blur: 4 * unit, color: color(0x000000, 0.35))
ctx.setFillColor(color(0xffffff))
ctx.addPath(bar(30, 37, 60, 13)); ctx.fillPath()
ctx.restoreGState()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: out)
print("Wrote \(out.path)")
