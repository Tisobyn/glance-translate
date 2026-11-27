// Draws the Glance Translate app icon and writes AppIcon.icns next to this script.
//   swift Icon/make_icon.swift
import AppKit

let size: CGFloat = 1024

func draw(_ ctx: CGContext) {
    // macOS icon grid: 824pt body centered in a 1024 canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Drop shadow under the body.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28,
                  color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(bodyPath)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient background.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let colors = [NSColor(red: 0.27, green: 0.55, blue: 1.00, alpha: 1).cgColor,
                  NSColor(red: 0.40, green: 0.30, blue: 0.95, alpha: 1).cgColor] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
    // Soft top highlight.
    let shine = [NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray
    let shineGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shine, locations: [0, 1])!
    ctx.drawLinearGradient(shineGrad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
    ctx.restoreGState()

    // Back bubble (translucent) with 文.
    bubble(ctx, rect: CGRect(x: 420, y: 470, width: 400, height: 320), tailLeft: false,
           fill: NSColor.white.withAlphaComponent(0.28))
    text("文", in: CGRect(x: 420, y: 470, width: 400, height: 320), size: 190,
         color: .white, weight: .bold)

    // Front bubble (solid white) with A.
    bubble(ctx, rect: CGRect(x: 200, y: 250, width: 400, height: 320), tailLeft: true,
           fill: .white, shadow: true)
    text("A", in: CGRect(x: 200, y: 250, width: 400, height: 320), size: 210,
         color: NSColor(red: 0.32, green: 0.42, blue: 0.98, alpha: 1), weight: .heavy)

    // Text-selection bar under the A, like highlighted text.
    let bar = CGRect(x: 290, y: 292, width: 220, height: 20)
    ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 11, cornerHeight: 11, transform: nil))
    ctx.setFillColor(NSColor(red: 0.32, green: 0.42, blue: 0.98, alpha: 0.35).cgColor)
    ctx.fillPath()
}

func bubble(_ ctx: CGContext, rect: CGRect, tailLeft: Bool, fill: NSColor, shadow: Bool = false) {
    let path = CGMutablePath()
    path.addRoundedRect(in: rect, cornerWidth: 80, cornerHeight: 80)
    // Small tail at the bottom corner.
    let tx = tailLeft ? rect.minX + 90 : rect.maxX - 90
    let dir: CGFloat = tailLeft ? -1 : 1
    path.move(to: CGPoint(x: tx - 45, y: rect.minY + 10))
    path.addLine(to: CGPoint(x: tx + dir * 40, y: rect.minY - 70))
    path.addLine(to: CGPoint(x: tx + 45, y: rect.minY + 10))
    path.closeSubpath()

    ctx.saveGState()
    if shadow {
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30,
                      color: NSColor.black.withAlphaComponent(0.25).cgColor)
    }
    ctx.addPath(path)
    ctx.setFillColor(fill.cgColor)
    ctx.fillPath()
    ctx.restoreGState()
}

func text(_ s: String, in rect: CGRect, size: CGFloat, color: NSColor, weight: NSFont.Weight) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    let b = attr.boundingRect(with: rect.size, options: [.usesLineFragmentOrigin, .usesFontLeading])
    attr.draw(at: CGPoint(x: rect.midX - b.width / 2, y: rect.midY - b.height / 2 + 6))
}

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = g
    let ctx = g.cgContext
    ctx.scaleBy(x: CGFloat(pixels) / size, y: CGFloat(pixels) / size)
    draw(ctx)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let iconset = dir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! png(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! png(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! png(pixels: 1024).write(to: dir.appendingPathComponent("AppIcon.png"))

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", dir.appendingPathComponent("AppIcon.icns").path]
try! p.run(); p.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print("Wrote \(dir.path)/AppIcon.icns")
