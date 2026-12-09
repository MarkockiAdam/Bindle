// Draws Bindle's icon in the Paper style: the app's folder character on a sheet of warm paper.
// Run: swift Icon/make-icon.swift  → Icon/Bindle.icns and Icon/previews/paper.png, then ./build.sh
// Same parts as the folder in the app (Paper.swift): a terracotta back, a sheet of paper, an amber flap with a face.
import AppKit

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func gradient(_ top: UInt32, _ bottom: UInt32) -> CGGradient {
    CGGradient(colorsSpace: space, colors: [rgb(bottom), rgb(top)] as CFArray, locations: [0, 1])!
}

/// Apple's icon shape: a superellipse, not a rounded rectangle, so the corners flow into the sides.
func squircle(_ r: CGRect) -> CGPath {
    let path = CGMutablePath(), n = 4.2, steps = 360
    for i in 0...steps {
        let t = Double(i) / Double(steps) * 2 * .pi
        let x = pow(abs(cos(t)), 2 / n) * (cos(t) < 0 ? -1 : 1), y = pow(abs(sin(t)), 2 / n) * (sin(t) < 0 ? -1 : 1)
        let p = CGPoint(x: r.midX + x * r.width / 2, y: r.midY + y * r.height / 2)
        i == 0 ? path.move(to: p) : path.addLine(to: p)
    }
    path.closeSubpath()
    return path
}

/// A polygon with every corner rounded by `radius`.
func rounded(_ pts: [CGPoint], _ radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: (pts[0].x + pts[1].x) / 2, y: (pts[0].y + pts[1].y) / 2))
    for i in 1...pts.count { path.addArc(tangent1End: pts[i % pts.count], tangent2End: pts[(i + 1) % pts.count], radius: radius) }
    path.closeSubpath()
    return path
}

func fill(_ ctx: CGContext, _ path: CGPath, top: UInt32, bottom: UInt32, from y0: CGFloat, to y1: CGFloat) {
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(gradient(top, bottom), start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [])
    ctx.restoreGState()
}

func shadow(_ ctx: CGContext, _ path: CGPath, dy: CGFloat, blur: CGFloat, _ color: CGColor) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: dy), blur: blur, color: color)
    ctx.addPath(path); ctx.setFillColor(rgb(0x000000)); ctx.fillPath()
    ctx.restoreGState()
}

func draw(_ ctx: CGContext) {
    // The tile: warm paper, lit from above, with Apple's standard soft shadow underneath.
    let tile = squircle(CGRect(x: 100, y: 100, width: 824, height: 824))
    shadow(ctx, tile, dy: -12, blur: 28, rgb(0x000000, 0.28))
    fill(ctx, tile, top: 0xFDFAF5, bottom: 0xEEE3D3, from: 100, to: 924)
    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    var seed: UInt64 = 7   // paper grain: faint and fixed, so every build draws the same sheet
    for _ in 0..<9000 {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        ctx.setFillColor(rgb(seed & 1 == 0 ? 0x5A4630 : 0xFFFFFF, 0.035))
        ctx.fill(CGRect(x: CGFloat(seed >> 40 & 1023), y: CGFloat(seed >> 20 & 1023), width: 2, height: 2))
    }
    ctx.restoreGState()
    ctx.addPath(tile); ctx.setStrokeColor(rgb(0x2B2420, 0.08)); ctx.setLineWidth(2); ctx.strokePath()

    // The folder's back, with its tab, resting on the paper.
    let back = rounded([CGPoint(x: 212, y: 290), CGPoint(x: 212, y: 742), CGPoint(x: 420, y: 742),
                        CGPoint(x: 474, y: 690), CGPoint(x: 812, y: 690), CGPoint(x: 812, y: 290)], 40)
    shadow(ctx, back, dy: -18, blur: 36, rgb(0x5A3A1E, 0.30))
    fill(ctx, back, top: 0xCF6E38, bottom: 0xA94F27, from: 290, to: 742)

    // A sheet of paper peeking out, a little askew, with a few lines of writing.
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 560); ctx.rotate(by: 0.06); ctx.translateBy(x: -512, y: -560)
    let sheet = CGPath(roundedRect: CGRect(x: 268, y: 430, width: 488, height: 236), cornerWidth: 22, cornerHeight: 22, transform: nil)
    shadow(ctx, sheet, dy: -4, blur: 10, rgb(0x000000, 0.12))
    ctx.addPath(sheet); ctx.setFillColor(rgb(0xFFFDF8)); ctx.fillPath()
    ctx.setFillColor(rgb(0x2B2420, 0.12))
    for (y, w) in [(624.0, 300.0), (596.0, 380.0), (568.0, 250.0)] {
        ctx.addPath(CGPath(roundedRect: CGRect(x: 310, y: y, width: w, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.fillPath()
    }
    ctx.restoreGState()

    // The front flap: amber, lit along its top edge so it reads as something you could lift.
    let flap = CGPath(roundedRect: CGRect(x: 212, y: 290, width: 600, height: 296), cornerWidth: 48, cornerHeight: 48, transform: nil)
    shadow(ctx, flap, dy: 6, blur: 16, rgb(0x6B3A14, 0.22))
    fill(ctx, flap, top: 0xFFCF6A, bottom: 0xEFA436, from: 290, to: 586)
    ctx.addPath(CGPath(roundedRect: CGRect(x: 262, y: 566, width: 500, height: 8), cornerWidth: 4, cornerHeight: 4, transform: nil))
    ctx.setFillColor(rgb(0xFFFFFF, 0.35)); ctx.fillPath()

    // The face: the same one that blinks in the sidebar.
    let ink = rgb(0x2B2420)
    ctx.setFillColor(ink)
    for x in [432.0, 592.0] { ctx.fillEllipse(in: CGRect(x: x - 17, y: 430, width: 34, height: 44)) }
    ctx.setFillColor(rgb(0xFFFFFF, 0.9))
    for x in [432.0, 592.0] { ctx.fillEllipse(in: CGRect(x: x - 3, y: 455, width: 11, height: 11)) }
    ctx.setFillColor(rgb(0xE8606A, 0.22))
    for x in [366.0, 658.0] { ctx.fillEllipse(in: CGRect(x: x - 30, y: 384, width: 60, height: 30)) }
    ctx.setStrokeColor(ink); ctx.setLineWidth(17); ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: 470, y: 392)); ctx.addQuadCurve(to: CGPoint(x: 554, y: 392), control: CGPoint(x: 512, y: 350))
    ctx.strokePath()
}

func image(_ px: Int, _ source: CGImage? = nil) -> CGImage {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if let source { ctx.interpolationQuality = .high; ctx.draw(source, in: CGRect(x: 0, y: 0, width: px, height: px)) } else { draw(ctx) }
    return ctx.makeImage()!
}
func png(_ img: CGImage) -> Data { NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])! }

let dir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let full = image(1024)
try! FileManager.default.createDirectory(at: dir.appendingPathComponent("previews"), withIntermediateDirectories: true)
try! png(full).write(to: dir.appendingPathComponent("previews/paper.png"))

let set = dir.appendingPathComponent("Bindle.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    try! png(image(pt, full)).write(to: set.appendingPathComponent("icon_\(pt)x\(pt).png"))
    try! png(image(pt * 2, full)).write(to: set.appendingPathComponent("icon_\(pt)x\(pt)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", dir.appendingPathComponent("Bindle.icns").path]
try! p.run(); p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
print("Wrote Icon/Bindle.icns and Icon/previews/paper.png")
