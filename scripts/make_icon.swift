import Cocoa

func renderIcon(size px: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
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
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    let s = CGFloat(px)
    ctx.scaleBy(x: s / 1024.0, y: s / 1024.0)

    let card = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: card, cornerWidth: 186, cornerHeight: 186, transform: nil)

    // Shadow & dark obsidian slate squircle
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: CGColor(gray: 0, alpha: 0.35))
    ctx.setFillColor(CGColor(red: 0.06, green: 0.07, blue: 0.09, alpha: 1))
    ctx.addPath(squircle)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let cs = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1),
        CGColor(red: 0.14, green: 0.16, blue: 0.21, alpha: 1)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    }

    // Subtle amber glow behind cat
    let glowColors = [
        CGColor(red: 0.96, green: 0.65, blue: 0.16, alpha: 0.22),
        CGColor(red: 0.96, green: 0.65, blue: 0.16, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 470), startRadius: 20, endCenter: CGPoint(x: 512, y: 470), endRadius: 380, options: [])
    }

    // Cat ears
    let fur = CGColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
    let rim = CGColor(red: 0.62, green: 0.66, blue: 0.74, alpha: 0.55)
    for sign: CGFloat in [-1, 1] {
        let ear = CGMutablePath()
        ear.move(to: CGPoint(x: 512 + sign * 84, y: 635))
        ear.addQuadCurve(to: CGPoint(x: 512 + sign * 210, y: 780), control: CGPoint(x: 512 + sign * 120, y: 760))
        ear.addQuadCurve(to: CGPoint(x: 512 + sign * 235, y: 580), control: CGPoint(x: 512 + sign * 245, y: 690))
        ear.closeSubpath()
        ctx.setFillColor(fur)
        ctx.addPath(ear)
        ctx.fillPath()
        ctx.setStrokeColor(rim)
        ctx.setLineWidth(6)
        ctx.addPath(ear)
        ctx.strokePath()
    }

    // Cat torso
    let torso = CGMutablePath()
    torso.move(to: CGPoint(x: 270, y: 200))
    torso.addCurve(to: CGPoint(x: 340, y: 520), control1: CGPoint(x: 268, y: 360), control2: CGPoint(x: 295, y: 480))
    torso.addLine(to: CGPoint(x: 684, y: 520))
    torso.addCurve(to: CGPoint(x: 754, y: 200), control1: CGPoint(x: 729, y: 480), control2: CGPoint(x: 756, y: 360))
    torso.closeSubpath()
    ctx.setFillColor(fur)
    ctx.addPath(torso)
    ctx.fillPath()

    // Cat head
    let head = CGPath(roundedRect: CGRect(x: 260, y: 400, width: 504, height: 320), cornerWidth: 155, cornerHeight: 155, transform: nil)
    ctx.setFillColor(fur)
    ctx.addPath(head)
    ctx.fillPath()
    ctx.setStrokeColor(rim)
    ctx.setLineWidth(6)
    ctx.addPath(head)
    ctx.strokePath()

    // Big yellow-lime almond eyes
    for sign: CGFloat in [-1, 1] {
        let ex = 512 + sign * 102
        let ey: CGFloat = 560
        ctx.setFillColor(CGColor(red: 0.65, green: 0.92, blue: 0.28, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: ex - 52, y: ey - 46, width: 104, height: 92))
        ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: ex - 18, y: ey - 32, width: 38, height: 64))
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.9))
        ctx.fillEllipse(in: CGRect(x: ex - 12, y: ey + 8, width: 15, height: 15))
    }

    // Miniature white mechanical keyboard at bottom
    let kb = CGPath(roundedRect: CGRect(x: 220, y: 170, width: 584, height: 150), cornerWidth: 26, cornerHeight: 26, transform: nil)
    ctx.setFillColor(CGColor(red: 0.14, green: 0.15, blue: 0.19, alpha: 1))
    ctx.addPath(kb)
    ctx.fillPath()

    for r in 0..<3 {
        for c in 0..<9 {
            let isAccent = (r == 0 && c == 0) || (r == 2 && c == 8)
            ctx.setFillColor(isAccent ? CGColor(red: 0.96, green: 0.65, blue: 0.15, alpha: 1) : CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1))
            let kx = 248 + CGFloat(c) * 60
            let ky = 265 - CGFloat(r) * 38
            let cap = CGPath(roundedRect: CGRect(x: kx, y: ky, width: 48, height: 28), cornerWidth: 7, cornerHeight: 7, transform: nil)
            ctx.addPath(cap)
            ctx.fillPath()
        }
    }

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let fm = FileManager.default
let iconset = "assets/AppIcon.iconset"
try? fm.removeItem(atPath: iconset)
try fm.createDirectory(atPath: iconset, withIntermediateDirectories: true)

let specs: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
]

for (sz, name) in specs {
    if let data = renderIcon(size: sz) {
        try data.write(to: URL(fileURLWithPath: "\(iconset)/\(name)"))
    }
}

if let data256 = renderIcon(size: 256) {
    try? fm.createDirectory(atPath: "web", withIntermediateDirectories: true)
    try data256.write(to: URL(fileURLWithPath: "web/icon-256.png"))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset, "-o", "assets/AppIcon.icns"]
try proc.run()
proc.waitUntilExit()
try? fm.removeItem(atPath: iconset)
print("Generated assets/AppIcon.icns and web/icon-256.png")
