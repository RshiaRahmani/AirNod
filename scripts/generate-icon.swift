import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func rgbColor(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1.0) -> NSColor {
    NSColor(deviceRed: CGFloat(r) / 255.0, green: CGFloat(g) / 255.0, blue: CGFloat(b) / 255.0, alpha: a)
}

for (filename, px) in specs {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: px, height: px)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    ctx.imageInterpolation = .high
    NSGraphicsContext.current = ctx

    let size = CGFloat(px)
    let inset = size * 0.08
    let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = rect.width * 0.225

    // Keep the existing dark gray squircle background gradient and subtle highlight border.
    let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
    let bgGradient = NSGradient(colors: [
        NSColor(white: 0.22, alpha: 1.0),
        NSColor(white: 0.10, alpha: 1.0)
    ])!
    bgGradient.draw(in: path, angle: -90)

    NSColor(white: 1.0, alpha: 0.14).setStroke()
    path.lineWidth = max(1.0, size * 0.012)
    path.stroke()

    NSGraphicsContext.saveGraphicsState()
    path.addClip()

    let cx = size * 0.5
    let cy = size * 0.5

    func fillCircle(diameter: CGFloat, color: NSColor) {
        let r = diameter * 0.5
        let circle = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: diameter, height: diameter))
        color.setFill()
        circle.fill()
    }

    // Concentric radar circles behind the user bust, low opacity so the bust stands out clearly.
    fillCircle(diameter: size * 0.69, color: rgbColor(75, 77, 78, 0.28))       // #4B4D4E
    fillCircle(diameter: size * 0.555, color: rgbColor(133, 137, 152, 0.24))   // #858998
    fillCircle(diameter: size * 0.415, color: rgbColor(174, 179, 213, 0.20))   // #AEB3D5
    fillCircle(diameter: size * 0.215, color: rgbColor(211, 216, 250, 0.16))   // #D3D8FA

    // Large 3D-shaded user bust icon.
    let u = size * 0.285
    let headD = 1.0 * u
    let headCenterY = cy + 0.45 * u

    // Head sphere with soft drop shadow and 3D diagonal white-to-lavender shading.
    let headRect = NSRect(x: cx - headD * 0.5, y: headCenterY - headD * 0.5, width: headD, height: headD)
    let headPath = NSBezierPath(ovalIn: headRect)

    NSGraphicsContext.saveGraphicsState()
    let headShadow = NSShadow()
    headShadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
    headShadow.shadowOffset = NSSize(width: 0, height: -0.04 * u)
    headShadow.shadowBlurRadius = 0.08 * u
    headShadow.set()
    rgbColor(245, 246, 254).setFill()
    headPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    headPath.addClip()
    let headGrad = NSGradient(colors: [
        rgbColor(255, 255, 255),
        rgbColor(240, 242, 254),
        rgbColor(218, 224, 251)
    ])!
    headGrad.draw(in: headPath, angle: -65)
    NSGraphicsContext.restoreGraphicsState()

    // Rounded pill shoulders with soft drop shadow and vertical lavender gradient.
    let shW = 1.69 * u
    let shH = 0.72 * u
    let shCenterY = cy - 0.58 * u
    let shRect = NSRect(x: cx - shW * 0.5, y: shCenterY - shH * 0.5, width: shW, height: shH)
    let shRadius = shH * 0.50
    let shPath = NSBezierPath(roundedRect: shRect, xRadius: shRadius, yRadius: shRadius)

    NSGraphicsContext.saveGraphicsState()
    let shShadow = NSShadow()
    shShadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shShadow.shadowOffset = NSSize(width: 0, height: -0.05 * u)
    shShadow.shadowBlurRadius = 0.095 * u
    shShadow.set()
    rgbColor(211, 216, 250).setFill()
    shPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    shPath.addClip()
    let shGrad = NSGradient(colors: [
        rgbColor(213, 218, 250),
        rgbColor(193, 198, 232),
        rgbColor(174, 179, 213)
    ])!
    shGrad.draw(in: shPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: iconsetURL.appendingPathComponent(filename))
    }
}
