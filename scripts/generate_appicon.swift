import Cocoa
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("assets", isDirectory: true)
try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)

func renderLogoD(pixelSize: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixelSize, height: pixelSize)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: s, y: s)

    let cs = CGColorSpaceCreateDeviceRGB()

    // Apple HIG macOS squircle bounds inside 1024x1024 canvas
    let outerRect = CGRect(x: 92, y: 92, width: 840, height: 840)
    let outerPath = NSBezierPath(roundedRect: outerRect, xRadius: 192, yRadius: 192)

    // 1. Soft macOS Dock drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    NSColor(white: 0.12, alpha: 1.0).setFill()
    outerPath.fill()
    ctx.restoreGState()

    // 2. Brushed silver-titanium metallic bezel
    ctx.saveGState()
    outerPath.addClip()
    let bezelColors = [
        NSColor(red: 0.90, green: 0.91, blue: 0.93, alpha: 1.0).cgColor,
        NSColor(red: 0.68, green: 0.70, blue: 0.74, alpha: 1.0).cgColor,
        NSColor(red: 0.50, green: 0.52, blue: 0.56, alpha: 1.0).cgColor,
        NSColor(red: 0.76, green: 0.78, blue: 0.81, alpha: 1.0).cgColor
    ] as CFArray
    if let bezelGrad = CGGradient(colorsSpace: cs, colors: bezelColors, locations: [0.0, 0.38, 0.78, 1.0]) {
        ctx.drawLinearGradient(
            bezelGrad,
            start: CGPoint(x: 512, y: 932),
            end: CGPoint(x: 512, y: 92),
            options: []
        )
    }
    ctx.restoreGState()

    // Subtle specular top rim highlight
    ctx.saveGState()
    outerPath.lineWidth = 5.0
    NSColor.white.withAlphaComponent(0.55).setStroke()
    outerPath.stroke()
    ctx.restoreGState()

    // 3. Dark anodized chamfer channel
    let chamferRect = outerRect.insetBy(dx: 30, dy: 30)
    let chamferPath = NSBezierPath(roundedRect: chamferRect, xRadius: 164, yRadius: 164)
    NSColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0).setFill()
    chamferPath.fill()

    // 4. Deep frosted matte dark glass display screen
    let screenRect = outerRect.insetBy(dx: 48, dy: 48)
    let screenPath = NSBezierPath(roundedRect: screenRect, xRadius: 148, yRadius: 148)
    ctx.saveGState()
    screenPath.addClip()
    let screenColors = [
        NSColor(red: 0.25, green: 0.27, blue: 0.30, alpha: 1.0).cgColor,
        NSColor(red: 0.17, green: 0.18, blue: 0.21, alpha: 1.0).cgColor,
        NSColor(red: 0.11, green: 0.12, blue: 0.14, alpha: 1.0).cgColor
    ] as CFArray
    if let screenGrad = CGGradient(colorsSpace: cs, colors: screenColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawRadialGradient(
            screenGrad,
            startCenter: CGPoint(x: 512, y: 690),
            startRadius: 0,
            endCenter: CGPoint(x: 512, y: 460),
            endRadius: 560,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    ctx.restoreGState()

    // Inner glass edge catchlight
    ctx.saveGState()
    screenPath.lineWidth = 3.0
    NSColor.white.withAlphaComponent(0.18).setStroke()
    screenPath.stroke()
    ctx.restoreGState()

    // 5. Dynamic Notch Pill (top center)
    let pillW: CGFloat = 292
    let pillH: CGFloat = 94
    let pillRect = CGRect(x: 512 - pillW / 2, y: 742, width: pillW, height: pillH)
    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: NSColor.black.withAlphaComponent(0.60).cgColor)
    NSColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1.0).setFill()
    pillPath.fill()
    ctx.restoreGState()

    // Pill rim gradient stroke
    ctx.saveGState()
    pillPath.lineWidth = 3.5
    NSColor.white.withAlphaComponent(0.32).setStroke()
    pillPath.stroke()
    ctx.restoreGState()

    // Subtle pill glass highlight along top edge
    let innerPillRect = pillRect.insetBy(dx: 8, dy: 8)
    let innerPillPath = NSBezierPath(roundedRect: innerPillRect, xRadius: innerPillRect.height / 2, yRadius: innerPillRect.height / 2)
    ctx.saveGState()
    innerPillPath.addClip()
    let pillSheen = [
        NSColor.white.withAlphaComponent(0.10).cgColor,
        NSColor.clear.cgColor
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: cs, colors: pillSheen, locations: [0, 1]) {
        ctx.drawLinearGradient(sheenGrad, start: CGPoint(x: 512, y: pillRect.maxY), end: CGPoint(x: 512, y: pillRect.midY), options: [])
    }
    ctx.restoreGState()

    // Sapphire camera lens on right side of the pill
    let lensCenter = CGPoint(x: pillRect.maxX - 48, y: pillRect.midY)
    let lensOuter = CGRect(x: lensCenter.x - 19, y: lensCenter.y - 19, width: 38, height: 38)
    NSColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: lensOuter).fill()

    let lensInner = CGRect(x: lensCenter.x - 11, y: lensCenter.y - 11, width: 22, height: 22)
    ctx.saveGState()
    NSBezierPath(ovalIn: lensInner).addClip()
    let lensColors = [
        NSColor(red: 0.22, green: 0.34, blue: 0.68, alpha: 0.95).cgColor,
        NSColor(red: 0.05, green: 0.07, blue: 0.18, alpha: 1.0).cgColor
    ] as CFArray
    if let lensGrad = CGGradient(colorsSpace: cs, colors: lensColors, locations: [0, 1]) {
        ctx.drawRadialGradient(
            lensGrad,
            startCenter: CGPoint(x: lensCenter.x - 3, y: lensCenter.y + 3),
            startRadius: 0,
            endCenter: lensCenter,
            endRadius: 12,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    ctx.restoreGState()

    // Tiny lens specular glint
    NSColor(red: 0.65, green: 0.82, blue: 1.0, alpha: 0.80).setFill()
    NSBezierPath(ovalIn: CGRect(x: lensCenter.x - 5, y: lensCenter.y + 2, width: 4.5, height: 4.5)).fill()

    // 6. Crisp Glowing White Minimalist Brightness Sun Dial (center)
    let sunCenter = CGPoint(x: 512, y: 468)
    let ringRadius: CGFloat = 68

    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 22, color: NSColor.white.withAlphaComponent(0.58).cgColor)

    // Center white ring
    let ringRect = CGRect(x: sunCenter.x - ringRadius, y: sunCenter.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2)
    let ringPath = NSBezierPath(ovalIn: ringRect)
    ringPath.lineWidth = 17.0
    NSColor.white.setStroke()
    ringPath.stroke()

    // 12 crisp radiating ticks (cardinal/diagonal long + intermediate short)
    let tickCount = 12
    for i in 0..<tickCount {
        let angle = CGFloat(i) * (2.0 * .pi / CGFloat(tickCount))
        let isMajor = (i % 3 == 0)
        let innerR: CGFloat = ringRadius + 30
        let outerR: CGFloat = innerR + (isMajor ? 46 : 34)
        let p1 = CGPoint(x: sunCenter.x + cos(angle) * innerR, y: sunCenter.y + sin(angle) * innerR)
        let p2 = CGPoint(x: sunCenter.x + cos(angle) * outerR, y: sunCenter.y + sin(angle) * outerR)

        let tick = NSBezierPath()
        tick.move(to: p1)
        tick.line(to: p2)
        tick.lineWidth = isMajor ? 14.0 : 12.0
        tick.lineCapStyle = .round
        NSColor.white.setStroke()
        tick.stroke()
    }
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func pngData(for rep: NSBitmapImageRep) throws -> Data {
    guard let cg = rep.cgImage else {
        throw NSError(domain: "AppIcon", code: 1)
    }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "AppIcon", code: 2)
    }
    CGImageDestinationAddImage(dest, cg, nil)
    if !CGImageDestinationFinalize(dest) {
        throw NSError(domain: "AppIcon", code: 3)
    }
    return data as Data
}

// Save 1024px PNG preview
let previewData = try pngData(for: renderLogoD(pixelSize: 1024))
try previewData.write(to: assetsDir.appendingPathComponent("AppIcon-1024.png"), options: .atomic)

// Build native macOS .icns container directly (100% deterministic, supports all Retina sizes)
let icnsChunks: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("icp6", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var pngCache: [Int: Data] = [1024: previewData]
var body = Data()
for (fourCC, px) in icnsChunks {
    let chunkPNG: Data
    if let cached = pngCache[px] {
        chunkPNG = cached
    } else {
        let rendered = try pngData(for: renderLogoD(pixelSize: px))
        pngCache[px] = rendered
        chunkPNG = rendered
    }
    body.append(contentsOf: fourCC.utf8)
    var chunkLen = UInt32(8 + chunkPNG.count).bigEndian
    body.append(Data(bytes: &chunkLen, count: 4))
    body.append(chunkPNG)
}

var icnsData = Data("icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
icnsData.append(Data(bytes: &totalLen, count: 4))
icnsData.append(body)

let icnsURL = assetsDir.appendingPathComponent("AppIcon.icns")
try icnsData.write(to: icnsURL, options: .atomic)
print("APPICON_ICNS_OK: \(icnsURL.path) (\(icnsData.count) bytes)")
