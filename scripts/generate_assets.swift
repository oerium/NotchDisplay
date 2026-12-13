import Cocoa
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let docsDir = root.appendingPathComponent("docs/kurulum")
try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)

struct SlideSpec {
    let badge: String
    let title: String
    let subtitle: String
    let cards: [(String, String, Double)]
    let accent: NSColor
}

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

    let bgColors = [
        NSColor(red: 0.07, green: 0.09, blue: 0.16, alpha: 1.0).cgColor,
        NSColor(red: 0.12, green: 0.11, blue: 0.22, alpha: 1.0).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(h)), end: CGPoint(x: CGFloat(w), y: 0), options: [])
    }

    ctx.saveGState()
    ctx.setFillColor(spec.accent.withAlphaComponent(0.14).cgColor)
    ctx.fillEllipse(in: CGRect(x: 560, y: 260, width: 320, height: 320))
    ctx.restoreGState()

    let badgeAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 12, weight: .bold),
        .foregroundColor: spec.accent
    ]
    let badgeStr = NSAttributedString(string: spec.badge, attributes: badgeAttrs)
    let badgeW = max(180, badgeStr.size().width + 32)
    let badgeRect = NSRect(x: 48, y: 382, width: badgeW, height: 28)
    let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 14, yRadius: 14)
    spec.accent.withAlphaComponent(0.18).setFill()
    badgePath.fill()
    spec.accent.withAlphaComponent(0.55).setStroke()
    badgePath.lineWidth = 1.0
    badgePath.stroke()
    badgeStr.draw(at: NSPoint(x: 64, y: 388))

    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 30, weight: .bold),
        .foregroundColor: NSColor.white
    ]
    NSAttributedString(string: spec.title, attributes: titleAttrs).draw(at: NSPoint(x: 48, y: 326))

    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14.5, weight: .regular),
        .foregroundColor: NSColor(white: 0.78, alpha: 1.0)
    ]
    NSAttributedString(string: spec.subtitle, attributes: subAttrs).draw(at: NSPoint(x: 48, y: 294))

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
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .bold),
            .foregroundColor: spec.accent
        ]
        let valStr = NSAttributedString(string: item.1, attributes: valAttrs)
        valStr.draw(at: NSPoint(x: 732 - valStr.size().width, y: cardY + 34))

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

func saveGIF(_ slides: [SlideSpec], filename: String) {
    let url = docsDir.appendingPathComponent(filename)
    if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, slides.count, nil) {
        let gifProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(dest, gifProps)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 2.3]] as CFDictionary
        for slide in slides {
            if let cg = drawSlide(slide) {
                CGImageDestinationAddImage(dest, cg, frameProps)
            }
        }
        CGImageDestinationFinalize(dest)
    }
}

let cyan   = NSColor(red: 0.22, green: 0.74, blue: 0.97, alpha: 1.0)
let green  = NSColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1.0)
let orange = NSColor(red: 0.98, green: 0.57, blue: 0.24, alpha: 1.0)
let purple = NSColor(red: 0.66, green: 0.33, blue: 0.97, alpha: 1.0)

// 1. English Demo GIF
saveGIF([
    SlideSpec(
        badge: "macOS + Windows  •  v3.0.0",
        title: "Monitor Studio — Dynamic Notch",
        subtitle: "Notch Hub + File Shelf, Eye Health LUT, DDC/CI & Studio Tools",
        cards: [
            ("Dynamic Notch Hub & Drag-Drop Shelf", "Active", 0.92),
            ("White Dimming + Text Clarity S-Curve", "72% / +65%", 0.72),
            ("Studio Tools: Pomodoro + #HEX Eyedropper", "25:00", 0.80)
        ], accent: cyan
    ),
    SlideSpec(
        badge: "EYE HEALTH MODE",
        title: "Soft Whites. Razor-Sharp Text.",
        subtitle: "4-stage monotonic GPU LUT dims harsh whites without washing out darks",
        cards: [
            ("Eye Health Preset", "Active", 0.78),
            ("Night / Reading Preset", "-34%", 0.85),
            ("20-20-20 Eye Rest Reminder", "20 min", 0.60)
        ], accent: green
    ),
    SlideSpec(
        badge: "SMART CREATIVE EXCLUSION",
        title: "Auto-Pause for Video Editors",
        subtitle: "Instantly suspends white dimming in After Effects & Premiere Pro",
        cards: [
            ("Adobe After Effects", "Paused", 0.0),
            ("Adobe Premiere Pro", "Paused", 0.0),
            ("All Other Apps (Browser, Docs, Code)", "Active", 0.75)
        ], accent: orange
    ),
    SlideSpec(
        badge: "HARDWARE DDC/CI + AUDIO",
        title: "Zero-Bloat Native Control",
        subtitle: "macOS SwiftUI Menu Bar + Dock  |  Windows Setup.exe + Portable.exe",
        cards: [
            ("External Monitor Brightness (DDC/CI)", "80%", 0.80),
            ("External Monitor Contrast (DDC/CI)", "55%", 0.55),
            ("ColorSync RGB Safety Guard", "100%", 1.00)
        ], accent: purple
    )
], filename: "demo-en.gif")

// 2. Turkish Demo GIF
saveGIF([
    SlideSpec(
        badge: "macOS + Windows  •  v3.0.0",
        title: "Monitör Stüdyo — Dinamik Çentik",
        subtitle: "Çentik Merkezi + Dosya Rafı, Göz Sağlığı, DDC/CI & Stüdyo Araçları",
        cards: [
            ("Dinamik Çentik & Sürükle-Bırak Dosya Rafı", "Aktif", 0.92),
            ("Beyaz Kısma + Metin Netliği (S-Eğrisi)", "%72 / +%65", 0.72),
            ("Stüdyo: 25/5 Pomodoro + #HEX Renk Seçici", "25:00", 0.80)
        ], accent: cyan
    ),
    SlideSpec(
        badge: "GÖZ SAĞLIĞI İÇİN UYGUN MOD",
        title: "Yumuşak Beyazlar, Keskin Metinler",
        subtitle: "4 aşamalı GPU LUT koyu alanlara dokunmadan göz alan beyazları kısar",
        cards: [
            ("Göz Sağlığı Hazır Profili", "Aktif", 0.78),
            ("Gece / Okuma Modu (Daha Koyu)", "-%34", 0.85),
            ("20-20-20 Göz Dinlendirme Hatırlatıcısı", "20 dk", 0.60)
        ], accent: green
    ),
    SlideSpec(
        badge: "AKILLI KURGU İSTİSNASI",
        title: "Video Editörleri İçin Otomatik Duraklatma",
        subtitle: "After Effects ve Premiere Pro açıldığında beyaz kısma anında durur",
        cards: [
            ("Adobe After Effects", "Duraklatıldı", 0.0),
            ("Adobe Premiere Pro", "Duraklatıldı", 0.0),
            ("Diğer Tüm Uygulamalar (Tarayıcı, Kod, Ofis)", "Aktif", 0.75)
        ], accent: orange
    ),
    SlideSpec(
        badge: "DONANIM DDC/CI + SES",
        title: "Hafif ve Yerel Monitör Kontrolü",
        subtitle: "macOS Menü Çubuğu + Dock  |  Windows Setup.exe + Portable.exe",
        cards: [
            ("Harici Monitör Parlaklığı (DDC/CI)", "%80", 0.80),
            ("Harici Monitör Kontrastı (DDC/CI)", "%55", 0.55),
            ("ColorSync RGB Profil Koruması", "%100", 1.00)
        ], accent: purple
    )
], filename: "demo-tr.gif")

// 3. English How-to-Use Walkthrough GIF
saveGIF([
    SlideSpec(
        badge: "HOW TO USE  •  STEP 1 / 4",
        title: "Open from Menu Bar, Dock or Tray",
        subtitle: "Click the Prism icon to access every connected monitor in one click",
        cards: [
            ("macOS: Menu Bar Prism Icon or Dock Icon", "Quick Control", 0.90),
            ("Windows: System Tray Prism Icon", "Always Ready", 0.90),
            ("Instant Hardware Detection (Zero Lag)", "Async", 1.00)
        ], accent: cyan
    ),
    SlideSpec(
        badge: "HOW TO USE  •  STEP 2 / 4",
        title: "Activate Eye Health Mode",
        subtitle: "Pick a 1-click preset or fine-tune all 5 sliders per monitor",
        cards: [
            ("1-Click: Eye Health / Night Reading", "Instant", 0.82),
            ("Fine-Tune: White Dimming + Overall Dim", "Custom", 0.70),
            ("Boost Sharpness: Clarity S-Curve", "+65%", 0.65)
        ], accent: green
    ),
    SlideSpec(
        badge: "HOW TO USE  •  STEP 3 / 4",
        title: "Work Freely in Creative Apps",
        subtitle: "Keep accurate colors in video editors and rest eyes every 20 minutes",
        cards: [
            ("Switch to After Effects / Premiere Pro", "Auto-Pause", 0.0),
            ("Switch back to Browser / Docs / Code", "Auto-Resume", 0.75),
            ("Enable 20-20-20 Eye Rest Reminder", "Optional", 0.55)
        ], accent: orange
    ),
    SlideSpec(
        badge: "HOW TO USE  •  STEP 4 / 4",
        title: "Control Hardware Brightness & Rules",
        subtitle: "Adjust DDC/CI sliders or set automatic monitor-connect rules",
        cards: [
            ("DDC/CI Brightness & Contrast Sliders", "Hardware", 0.80),
            ("macOS: Auto Reference Mode & Audio Rule", "Automatic", 0.95),
            ("Settings: Language (TR/EN) & Auto-Update", "Built-in", 1.00)
        ], accent: purple
    )
], filename: "usage-en.gif")

// 4. Turkish How-to-Use Walkthrough GIF
saveGIF([
    SlideSpec(
        badge: "NASIL KULLANILIR  •  ADIM 1 / 4",
        title: "Menü Çubuğu, Dock veya Tepsiden Aç",
        subtitle: "Prizma simgesine tıklayarak tüm bağlı monitörlere tek tıkla ulaş",
        cards: [
            ("macOS: Menü Çubuğu veya Dock Prizma Simgesi", "Hızlı Kontrol", 0.90),
            ("Windows: Sistem Tepsisi Prizma Simgesi", "Her An Hazır", 0.90),
            ("Anlık Donanım Algılama (Sıfır Donma)", "Asenkron", 1.00)
        ], accent: cyan
    ),
    SlideSpec(
        badge: "NASIL KULLANILIR  •  ADIM 2 / 4",
        title: "Göz Sağlığı Modunu Etkinleştir",
        subtitle: "Tek tıkla hazır profil seç veya her ekran için 5 kaydırıcıyı ayarla",
        cards: [
            ("Tek Tık: Göz Sağlığı / Gece-Okuma", "Anında", 0.82),
            ("İnce Ayar: Beyaz Kısma + Parlaklık Düşüşü", "Özel", 0.70),
            ("Keskinlik Artışı: Netlik S-Eğrisi", "+%65", 0.65)
        ], accent: green
    ),
    SlideSpec(
        badge: "NASIL KULLANILIR  •  ADIM 3 / 4",
        title: "Kurgu Uygulamalarında Güvenle Çalış",
        subtitle: "Video kurguda doğru renkleri koru, 20 dakikada bir gözlerini dinlendir",
        cards: [
            ("After Effects / Premiere Pro'ya Geçince", "Oto Duraklat", 0.0),
            ("Tarayıcı / Belge / Kod'a Dönünce", "Oto Devam", 0.75),
            ("20-20-20 Göz Dinlendirme Hatırlatıcısı", "İsteğe Bağlı", 0.55)
        ], accent: orange
    ),
    SlideSpec(
        badge: "NASIL KULLANILIR  •  ADIM 4 / 4",
        title: "Donanım Parlaklığı ve Kuralları Yönet",
        subtitle: "DDC/CI kaydırıcılarını kullan veya monitör bağlanma kuralları tanımla",
        cards: [
            ("DDC/CI Parlaklık ve Kontrast Kaydırıcıları", "Donanım", 0.80),
            ("macOS: Otomatik Referans Modu ve Ses Kuralı", "Otomatik", 0.95),
            ("Ayarlar: Dil Seçimi (TR/EN) ve Güncelleme", "Dahili", 1.00)
        ], accent: purple
    )
], filename: "usage-tr.gif")

print("BILINGUAL_GIFS_OK")
