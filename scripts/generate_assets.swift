import Cocoa
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("assets")
let docsDir = root.appendingPathComponent("docs/kurulum")

try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)

func renderPrismIcon(size: Int, transparentBackground: Bool = false) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(size)

    if !transparentBackground {
        let inset = s * 0.04
        let radius = s * 0.22
        let bgRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
        let bgPath = CGPath(roundedRect: bgRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        ctx.addPath(bgPath)
        ctx.clip()

        let colors = [
            NSColor(red: 0.09, green: 0.13, blue: 0.24, alpha: 1.0).cgColor,
            NSColor(red: 0.14, green: 0.12, blue: 0.26, alpha: 1.0).cgColor,
            NSColor(red: 0.07, green: 0.09, blue: 0.16, alpha: 1.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
        }
        ctx.restoreGState()

        ctx.addPath(bgPath)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24).cgColor)
        ctx.setLineWidth(max(1.0, s * 0.015))
        ctx.strokePath()
    }

    // Prism triangle
    let prism = NSBezierPath()
    prism.move(to: NSPoint(x: s * 0.48, y: s * 0.78))
    prism.line(to: NSPoint(x: s * 0.21, y: s * 0.24))
    prism.line(to: NSPoint(x: s * 0.73, y: s * 0.24))
    prism.close()
    NSColor.white.withAlphaComponent(0.08).setFill()
    prism.fill()
    NSColor.white.withAlphaComponent(0.95).setStroke()
    prism.lineWidth = max(1.5, s * 0.036)
    prism.lineJoinStyle = .round
    prism.stroke()

    // Inner cyan facet
    let facet = NSBezierPath()
    facet.move(to: NSPoint(x: s * 0.48, y: s * 0.76))
    facet.line(to: NSPoint(x: s * 0.56, y: s * 0.25))
    NSColor(red: 0.35, green: 0.85, blue: 0.98, alpha: 0.88).setStroke()
    facet.lineWidth = max(1.0, s * 0.022)
    facet.stroke()

    // Dispersed RGB rays
    let rayColors: [NSColor] = [
        NSColor(red: 0.40, green: 0.90, blue: 1.00, alpha: 0.95),
        NSColor(red: 0.72, green: 0.55, blue: 0.98, alpha: 0.95),
        NSColor(red: 0.98, green: 0.50, blue: 0.72, alpha: 0.92)
    ]
    for (idx, col) in rayColors.enumerated() {
        let dy = CGFloat(idx - 1) * s * 0.055
        let ray = NSBezierPath()
        ray.move(to: NSPoint(x: s * 0.63, y: s * 0.52 + dy * 0.4))
        ray.line(to: NSPoint(x: s * 0.86, y: s * 0.57 + dy))
        col.setStroke()
        ray.lineWidth = max(1.0, s * 0.024)
        ray.lineCapStyle = .round
        ray.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// 1. Generate macOS AppIcon.icns
let iconsetDir = assetsDir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconsetDir)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let icnsSizes: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]

for (filename, px) in icnsSizes {
    let rep = renderPrismIcon(size: px)
    if let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: iconsetDir.appendingPathComponent(filename))
    }
}

let icnsURL = assetsDir.appendingPathComponent("AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconsetDir)

// 2. Generate Windows AppIcon.ico (PNG-in-ICO multi-size container)
let icoSizes = [16, 32, 48, 64, 128, 256]
var pngBlobs: [(Int, Data)] = []
for px in icoSizes {
    let rep = renderPrismIcon(size: px)
    if let png = rep.representation(using: .png, properties: [:]) {
        pngBlobs.append((px, png))
    }
}

var icoData = Data()
func appendUInt16LE(_ d: inout Data, _ v: UInt16) {
    var le = v.littleEndian
    d.append(Data(bytes: &le, count: 2))
}
func appendUInt32LE(_ d: inout Data, _ v: UInt32) {
    var le = v.littleEndian
    d.append(Data(bytes: &le, count: 4))
}

appendUInt16LE(&icoData, 0) // reserved
appendUInt16LE(&icoData, 1) // type = ICO
appendUInt16LE(&icoData, UInt16(pngBlobs.count))

var offset = UInt32(6 + pngBlobs.count * 16)
for (px, png) in pngBlobs {
    let dim: UInt8 = px >= 256 ? 0 : UInt8(px)
    icoData.append(dim) // width
    icoData.append(dim) // height
    icoData.append(0)   // colors
    icoData.append(0)   // reserved
    appendUInt16LE(&icoData, 1)  // planes
    appendUInt16LE(&icoData, 32) // bpp
    appendUInt32LE(&icoData, UInt32(png.count))
    appendUInt32LE(&icoData, offset)
    offset += UInt32(png.count)
}
for (_, png) in pngBlobs {
    icoData.append(png)
}
try icoData.write(to: assetsDir.appendingPathComponent("AppIcon.ico"))

// 3. Generate tray-icon.png (32x32)
let trayRep = renderPrismIcon(size: 32, transparentBackground: false)
if let trayPng = trayRep.representation(using: .png, properties: [:]) {
    try trayPng.write(to: assetsDir.appendingPathComponent("tray-icon.png"))
}

// 4. Generate animated demo.gif (800x450, 4 clean slides, zero text overlap)
struct SlideSpec {
    let badge: String
    let title: String
    let subtitle: String
    let cards: [(String, String, Double)]
    let accent: NSColor
}

let slides: [SlideSpec] = [
    SlideSpec(
        badge: "macOS + Windows  •  v2.1.0",
        title: "Monitor Studio",
        subtitle: "Eye-comfort white dimming, hardware DDC/CI & color accuracy",
        cards: [
            ("White Dimming (Highlight Roll-Off)", "72%", 0.72),
            ("Text & Edge Clarity (S-Curve)", "+65%", 0.65),
            ("Overall Brightness Drop", "-22%", 0.44)
        ],
        accent: NSColor(red: 0.22, green: 0.74, blue: 0.97, alpha: 1.0)
    ),
    SlideSpec(
        badge: "EYE HEALTH MODE",
        title: "Soft Whites. Razor-Sharp Text.",
        subtitle: "4-stage monotonic GPU LUT dims harsh whites without washing out darks",
        cards: [
            ("Eye Health Preset", "Active", 0.78),
            ("Night / Reading Preset", "-34%", 0.85),
            ("20-20-20 Eye Rest Reminder", "20 min", 0.60)
        ],
        accent: NSColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1.0)
    ),
    SlideSpec(
        badge: "SMART CREATIVE EXCLUSION",
        title: "Auto-Pause for Video Editors",
        subtitle: "Instantly suspends white dimming in After Effects & Premiere Pro",
        cards: [
            ("Adobe After Effects", "Paused", 0.0),
            ("Adobe Premiere Pro", "Paused", 0.0),
            ("All Other Apps (Browser, Docs, Code)", "Active", 0.75)
        ],
        accent: NSColor(red: 0.98, green: 0.57, blue: 0.24, alpha: 1.0)
    ),
    SlideSpec(
        badge: "HARDWARE DDC/CI + AUDIO",
        title: "Zero-Bloat Native Control",
        subtitle: "macOS SwiftUI Menu Bar + Dock  |  Windows Setup.exe + Portable.exe",
        cards: [
            ("External Monitor Brightness (DDC/CI)", "80%", 0.80),
            ("External Monitor Contrast (DDC/CI)", "55%", 0.55),
            ("ColorSync RGB Safety Guard", "100%", 1.00)
        ],
        accent: NSColor(red: 0.66, green: 0.33, blue: 0.97, alpha: 1.0)
    )
]

func drawSlide(_ spec: SlideSpec) -> CGImage? {
    let w = 800, h = 450
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: w, height: h)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Background gradient
    let bgColors = [
        NSColor(red: 0.07, green: 0.09, blue: 0.16, alpha: 1.0).cgColor,
        NSColor(red: 0.12, green: 0.11, blue: 0.22, alpha: 1.0).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(h)), end: CGPoint(x: CGFloat(w), y: 0), options: [])
    }

    // Subtle accent glow
    ctx.saveGState()
    ctx.setFillColor(spec.accent.withAlphaComponent(0.14).cgColor)
    ctx.fillEllipse(in: CGRect(x: 560, y: 260, width: 320, height: 320))
    ctx.restoreGState()

    // Badge pill (top-left, y=384)
    let badgeRect = NSRect(x: 48, y: 382, width: 280, height: 28)
    let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 14, yRadius: 14)
    spec.accent.withAlphaComponent(0.18).setFill()
    badgePath.fill()
    spec.accent.withAlphaComponent(0.55).setStroke()
    badgePath.lineWidth = 1.0
    badgePath.stroke()

    let badgeAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 12, weight: .bold),
        .foregroundColor: spec.accent
    ]
    NSAttributedString(string: spec.badge, attributes: badgeAttrs).draw(at: NSPoint(x: 62, y: 388))

    // Title (y=328)
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 32, weight: .bold),
        .foregroundColor: NSColor.white
    ]
    NSAttributedString(string: spec.title, attributes: titleAttrs).draw(at: NSPoint(x: 48, y: 326))

    // Subtitle (y=294)
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 15, weight: .regular),
        .foregroundColor: NSColor(white: 0.78, alpha: 1.0)
    ]
    NSAttributedString(string: spec.subtitle, attributes: subAttrs).draw(at: NSPoint(x: 48, y: 294))

    // 3 glass metric cards (well-spaced vertically: y=206, 126, 46)
    for (idx, item) in spec.cards.enumerated() {
        let cardY = CGFloat(206 - idx * 80)
        let cardRect = NSRect(x: 48, y: cardY, width: 704, height: 64)
        let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 14, yRadius: 14)
        NSColor.white.withAlphaComponent(0.06).setFill()
        cardPath.fill()
        NSColor.white.withAlphaComponent(0.15).setStroke()
        cardPath.lineWidth = 1.0
        cardPath.stroke()

        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        NSAttributedString(string: item.0, attributes: labelAttrs).draw(at: NSPoint(x: 68, y: cardY + 34))

        let valAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .bold),
            .foregroundColor: spec.accent
        ]
        let valStr = NSAttributedString(string: item.1, attributes: valAttrs)
        valStr.draw(at: NSPoint(x: 732 - valStr.size().width, y: cardY + 34))

        // Slider track
        let trackRect = NSRect(x: 68, y: cardY + 14, width: 664, height: 8)
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: 4, yRadius: 4)
        NSColor.white.withAlphaComponent(0.12).setFill()
        trackPath.fill()

        if item.2 > 0.01 {
            let fillW = max(12.0, 664.0 * CGFloat(item.2))
            let fillRect = NSRect(x: 68, y: cardY + 14, width: fillW, height: 8)
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 4, yRadius: 4)
            spec.accent.setFill()
            fillPath.fill()
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.cgImage
}

let gifURL = docsDir.appendingPathComponent("demo.gif")
if let dest = CGImageDestinationCreateWithURL(gifURL as CFURL, UTType.gif.identifier as CFString, slides.count, nil) {
    let gifProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
    CGImageDestinationSetProperties(dest, gifProps)
    let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 2.2]] as CFDictionary
    for slide in slides {
        if let cg = drawSlide(slide) {
            CGImageDestinationAddImage(dest, cg, frameProps)
        }
    }
    CGImageDestinationFinalize(dest)
}

print("ASSETS_GENERATED_OK")
