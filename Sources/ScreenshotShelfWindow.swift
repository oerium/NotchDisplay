import Cocoa
import SwiftUI

// MARK: - Ekran Görüntüsü Askısı (Screenshot Clothesline)

struct ScreenshotShelfItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let thumbnail: NSImage
    let capturedAt: Date
    let isClipboardTemp: Bool
    let tiltAngle: Double

    static func == (lhs: ScreenshotShelfItem, rhs: ScreenshotShelfItem) -> Bool {
        lhs.id == rhs.id && lhs.url == rhs.url
    }
}

final class ScreenshotShelfController: ObservableObject {
    static let shared = ScreenshotShelfController()

    @Published var items: [ScreenshotShelfItem] = []
    @Published var recentItems: [ScreenshotShelfItem] = []
    @Published var isVisible: Bool = false
    @Published var isPinned: Bool = false
    @Published var remainingSeconds: Int = 10
    @Published var durationSeconds: Double = 10.0
    @Published var isHoveringShelf: Bool = false
    @Published var hoveredItemID: UUID? = nil
    @Published var copiedItemID: UUID? = nil

    private var enabled: Bool = true
    private var maxItems: Int = 5

    private let ioQueue = DispatchQueue(label: "com.notchdisplay.screenshot-shelf.io", qos: .utility)
    private var dirSources: [DispatchSourceFileSystemObject] = []
    private var dirFDs: [Int32] = []
    private var watchedDirs: [URL] = []
    private var knownFiles: Set<String> = []
    private var pendingScanWork: DispatchWorkItem?

    private var pasteboardTimer: Timer?
    private var lastPasteboardChangeCount: Int = NSPasteboard.general.changeCount
    private var lastSelfCopyChangeCount: Int = -1

    private var countdownTimer: Timer?
    private var panel: NSPanel?
    private var hostingView: NSHostingView<ScreenshotClotheslineView>?
    private var hideWorkItem: DispatchWorkItem?

    private let tiltPattern: [Double] = [-2.4, 1.8, -1.6, 2.2, -1.9, 1.5, -2.1, 1.7]
    private var tiltCounter: Int = 0

    private let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "webp"]

    private init() {}

    func applyPreferences(_ prefs: MenuPreferences) {
        enabled = prefs.screenshotShelfEnabled
        durationSeconds = max(5.0, min(30.0, prefs.screenshotShelfDuration))
        maxItems = max(3, min(8, prefs.screenshotShelfMaxItems))
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        if enabled {
            startWatching()
        } else {
            stop()
            dismiss(animated: false)
        }
    }

    func startWatching() {
        stopWatchersOnly()
        guard enabled else { return }

        let dirs = resolveScreenshotDirectories()
        watchedDirs = dirs

        ioQueue.async { [weak self] in
            guard let self = self else { return }
            var snapshot = Set<String>()
            for dir in dirs {
                if let entries = try? FileManager.default.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) {
                    for u in entries {
                        snapshot.insert(u.path)
                    }
                }
            }
            self.knownFiles = snapshot

            for dir in dirs {
                let fd = open(dir.path, O_EVTONLY)
                guard fd >= 0 else { continue }
                self.dirFDs.append(fd)
                let src = DispatchSource.makeFileSystemObjectSource(
                    fileDescriptor: fd,
                    eventMask: [.write, .rename, .extend],
                    queue: self.ioQueue
                )
                src.setEventHandler { [weak self] in
                    self?.scheduleDirectoryScan()
                }
                src.setCancelHandler {
                    close(fd)
                }
                self.dirSources.append(src)
                src.resume()
            }
        }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.lastPasteboardChangeCount = NSPasteboard.general.changeCount
            self.pasteboardTimer?.invalidate()
            let t = Timer.scheduledTimer(withTimeInterval: 0.85, repeats: true) { [weak self] _ in
                self?.checkPasteboardForScreenshot()
            }
            RunLoop.main.add(t, forMode: .common)
            self.pasteboardTimer = t
        }
    }

    func stop() {
        stopWatchersOnly()
        DispatchQueue.main.async { [weak self] in
            self?.countdownTimer?.invalidate()
            self?.countdownTimer = nil
        }
    }

    private func stopWatchersOnly() {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingScanWork?.cancel()
            self.pendingScanWork = nil
            for src in self.dirSources {
                src.cancel()
            }
            self.dirSources.removeAll()
            self.dirFDs.removeAll()
        }
        DispatchQueue.main.async { [weak self] in
            self?.pasteboardTimer?.invalidate()
            self?.pasteboardTimer = nil
        }
    }

    private func resolveScreenshotDirectories() -> [URL] {
        var result: [URL] = []
        let fm = FileManager.default
        if let custom = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let expanded = (custom as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded, isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                result.append(url.standardizedFileURL)
            }
        }
        let desktop = fm.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true).standardizedFileURL
        if !result.contains(desktop) {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: desktop.path, isDirectory: &isDir), isDir.boolValue {
                result.append(desktop)
            }
        }
        return result
    }

    private func scheduleDirectoryScan() {
        pendingScanWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.scanWatchedDirectories()
        }
        pendingScanWork = work
        ioQueue.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    private func scanWatchedDirectories() {
        let fm = FileManager.default
        let now = Date()
        var newlyFound: [URL] = []

        for dir in watchedDirs {
            guard let entries = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for url in entries {
                let path = url.path
                if knownFiles.contains(path) { continue }
                let name = url.lastPathComponent
                if name.hasPrefix(".") { continue }
                let ext = url.pathExtension.lowercased()
                guard imageExtensions.contains(ext) else {
                    knownFiles.insert(path)
                    continue
                }
                guard let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey, .isRegularFileKey]),
                      values.isRegularFile == true else { continue }
                let size = values.fileSize ?? 0
                if size <= 0 { continue }

                let refDate = values.contentModificationDate ?? values.creationDate ?? Date.distantPast
                if now.timeIntervalSince(refDate) <= 14.0 {
                    knownFiles.insert(path)
                    newlyFound.append(url)
                } else {
                    knownFiles.insert(path)
                }
            }
        }

        for url in newlyFound {
            loadAndAddScreenshot(url: url, isClipboardTemp: false, retryCount: 0)
        }
    }

    private func checkPasteboardForScreenshot() {
        guard enabled else { return }
        let pb = NSPasteboard.general
        let cc = pb.changeCount
        guard cc != lastPasteboardChangeCount else { return }
        lastPasteboardChangeCount = cc
        if cc == lastSelfCopyChangeCount { return }

        // Dosya URL'si varsa normal dosya kopyalamasıdır; sadece saf görsel (Cmd+Ctrl+Shift+3/4) yakalanır
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return
        }

        let pngData = pb.data(forType: .png)
        let tiffData = pngData == nil ? pb.data(forType: .tiff) : nil
        guard pngData != nil || tiffData != nil else { return }

        ioQueue.async { [weak self] in
            guard let self = self else { return }
            let finalPNG: Data?
            if let png = pngData {
                finalPNG = png
            } else if let tiff = tiffData, let rep = NSBitmapImageRep(data: tiff) {
                finalPNG = rep.representation(using: .png, properties: [:])
            } else {
                finalPNG = nil
            }
            guard let data = finalPNG, !data.isEmpty else { return }

            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("NotchDisplay-Screenshots", isDirectory: true)
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            let fileName = "Ekran-Goruntusu-\(formatter.string(from: Date())).png"
            let fileURL = tempDir.appendingPathComponent(fileName)
            do {
                try data.write(to: fileURL, options: .atomic)
                self.loadAndAddScreenshot(url: fileURL, isClipboardTemp: true, retryCount: 0)
            } catch {
                // Yazılamadıysa sessizce geç
            }
        }
    }

    private func loadAndAddScreenshot(url: URL, isClipboardTemp: Bool, retryCount: Int) {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            guard let img = NSImage(contentsOf: url), img.size.width > 1, img.size.height > 1 else {
                if retryCount < 3 {
                    self.ioQueue.asyncAfter(deadline: .now() + 0.28) {
                        self.loadAndAddScreenshot(url: url, isClipboardTemp: isClipboardTemp, retryCount: retryCount + 1)
                    }
                }
                return
            }
            let thumb = self.makeThumbnail(from: img, maxPixelSize: CGSize(width: 240, height: 168))
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                let angle = self.tiltPattern[self.tiltCounter % self.tiltPattern.count]
                self.tiltCounter += 1
                let item = ScreenshotShelfItem(
                    id: UUID(),
                    url: url,
                    thumbnail: thumb,
                    capturedAt: Date(),
                    isClipboardTemp: isClipboardTemp,
                    tiltAngle: angle
                )
                self.items.removeAll { $0.url == url }
                self.items.insert(item, at: 0)
                if self.items.count > self.maxItems {
                    self.items = Array(self.items.prefix(self.maxItems))
                }
                self.recentItems.removeAll { $0.url == url }
                self.recentItems.insert(item, at: 0)
                if self.recentItems.count > 10 {
                    self.recentItems = Array(self.recentItems.prefix(10))
                }
                self.showShelf()
            }
        }
    }

    private func makeThumbnail(from source: NSImage, maxPixelSize: CGSize) -> NSImage {
        let srcSize = source.size
        guard srcSize.width > 0 && srcSize.height > 0 else { return source }
        let scale = min(maxPixelSize.width / srcSize.width, maxPixelSize.height / srcSize.height, 1.0)
        let target = NSSize(width: max(1, floor(srcSize.width * scale)), height: max(1, floor(srcSize.height * scale)))
        let out = NSImage(size: target)
        out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(in: NSRect(origin: .zero, size: target), from: NSRect(origin: .zero, size: srcSize), operation: .copy, fraction: 1.0)
        out.unlockFocus()
        return out
    }

    // MARK: - Test / Geri Çağırma

    func refreshRecentHistory(openShelfAfter: Bool = false) {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            let dirs = self.resolveScreenshotDirectories()
            var candidates: [(URL, Date)] = []
            let fm = FileManager.default
            for dir in dirs {
                guard let entries = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }
                for url in entries {
                    guard self.imageExtensions.contains(url.pathExtension.lowercased()),
                          let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                          vals.isRegularFile == true else { continue }
                    candidates.append((url, vals.contentModificationDate ?? .distantPast))
                }
            }
            candidates.sort { $0.1 > $1.1 }
            let top = Array(candidates.prefix(10))
            var loaded: [ScreenshotShelfItem] = []
            for (idx, pair) in top.enumerated() {
                if let img = NSImage(contentsOf: pair.0), img.size.width > 1 {
                    loaded.append(ScreenshotShelfItem(
                        id: UUID(),
                        url: pair.0,
                        thumbnail: self.makeThumbnail(from: img, maxPixelSize: CGSize(width: 240, height: 168)),
                        capturedAt: pair.1,
                        isClipboardTemp: false,
                        tiltAngle: self.tiltPattern[idx % self.tiltPattern.count]
                    ))
                }
            }
            DispatchQueue.main.async {
                // Oturumda panodan gelen geçici görüntüleri de koru
                let existingClip = self.recentItems.filter { $0.isClipboardTemp && fm.fileExists(atPath: $0.url.path) }
                var merged = existingClip
                for item in loaded where !merged.contains(where: { $0.url == item.url }) {
                    merged.append(item)
                }
                merged.sort { $0.capturedAt > $1.capturedAt }
                self.recentItems = Array(merged.prefix(10))
                if openShelfAfter {
                    if !self.recentItems.isEmpty {
                        self.items = Array(self.recentItems.prefix(self.maxItems))
                        self.showShelf()
                    } else {
                        self.showRecentOrPreview()
                    }
                }
            }
        }
    }

    func showRecentOrPreview() {
        if !items.isEmpty {
            showShelf()
            return
        }
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            let dirs = self.resolveScreenshotDirectories()
            var candidates: [(URL, Date)] = []
            let fm = FileManager.default
            for dir in dirs {
                guard let entries = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }
                for url in entries {
                    guard self.imageExtensions.contains(url.pathExtension.lowercased()),
                          let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                          vals.isRegularFile == true else { continue }
                    candidates.append((url, vals.contentModificationDate ?? .distantPast))
                }
            }
            candidates.sort { $0.1 > $1.1 }
            let top = Array(candidates.prefix(min(4, self.maxItems)))
            if !top.isEmpty {
                var loaded: [ScreenshotShelfItem] = []
                for (idx, pair) in top.enumerated() {
                    if let img = NSImage(contentsOf: pair.0), img.size.width > 1 {
                        loaded.append(ScreenshotShelfItem(
                            id: UUID(),
                            url: pair.0,
                            thumbnail: self.makeThumbnail(from: img, maxPixelSize: CGSize(width: 240, height: 168)),
                            capturedAt: pair.1,
                            isClipboardTemp: false,
                            tiltAngle: self.tiltPattern[idx % self.tiltPattern.count]
                        ))
                    }
                }
                if !loaded.isEmpty {
                    DispatchQueue.main.async {
                        self.items = loaded
                        self.showShelf()
                    }
                    return
                }
            }

            // Masaüstünde ekran görüntüsü yoksa küçük geçici örnek kart oluştur
            let tempDir = fm.temporaryDirectory.appendingPathComponent("NotchDisplay-Screenshots", isDirectory: true)
            try? fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let sampleURL = tempDir.appendingPathComponent("NotchDisplay-Ornek.png")
            let sampleImg = self.makeSamplePreviewImage()
            if let tiff = sampleImg.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: sampleURL, options: .atomic)
            }
            DispatchQueue.main.async {
                self.items = [
                    ScreenshotShelfItem(
                        id: UUID(),
                        url: sampleURL,
                        thumbnail: sampleImg,
                        capturedAt: Date(),
                        isClipboardTemp: true,
                        tiltAngle: -1.8
                    )
                ]
                self.showShelf()
            }
        }
    }

    private func makeSamplePreviewImage() -> NSImage {
        let size = NSSize(width: 220, height: 140)
        let img = NSImage(size: size)
        img.lockFocus()
        let bg = NSGradient(starting: NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.18, alpha: 1),
                            ending: NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.11, alpha: 1))
        bg?.draw(in: NSRect(origin: .zero, size: size), angle: -45)
        let text = "⌘⇧4 · NotchDisplay" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.43, green: 0.91, blue: 0.82, alpha: 0.95)
        ]
        let tSize = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: (size.width - tSize.width) / 2, y: (size.height - tSize.height) / 2), withAttributes: attrs)
        img.unlockFocus()
        return img
    }

    // MARK: - Panel Göster / Gizle / Eylemler

    func showShelf() {
        guard !items.isEmpty else { return }
        hideWorkItem?.cancel()
        hideWorkItem = nil

        ensurePanel()
        layoutPanel()

        remainingSeconds = Int(round(durationSeconds))
        if let p = panel {
            p.alphaValue = 1.0
            p.orderFrontRegardless()
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            isVisible = true
        }
        restartCountdown()
    }

    func dismiss(animated: Bool = true) {
        countdownTimer?.invalidate()
        countdownTimer = nil
        isPinned = false
        isHoveringShelf = false
        hoveredItemID = nil

        if animated {
            withAnimation(.easeInOut(duration: 0.22)) {
                isVisible = false
            }
            let work = DispatchWorkItem { [weak self] in
                self?.panel?.orderOut(nil)
            }
            hideWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
        } else {
            isVisible = false
            panel?.orderOut(nil)
        }
    }

    func setHoveringShelf(_ hovering: Bool) {
        isHoveringShelf = hovering
        if !hovering && isVisible && !isPinned {
            // Fare ayrılınca en az 3 sn daha nefes payı bırak
            if remainingSeconds < 3 {
                remainingSeconds = 3
            }
        }
    }

    func togglePin() {
        isPinned.toggle()
        if !isPinned && isVisible {
            remainingSeconds = max(4, Int(round(durationSeconds / 2.0)))
        }
    }

    func copyItem(_ item: ScreenshotShelfItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let fullImg = NSImage(contentsOf: item.url) {
            pb.writeObjects([fullImg, item.url as NSURL])
        } else {
            pb.writeObjects([item.thumbnail, item.url as NSURL])
        }
        lastSelfCopyChangeCount = pb.changeCount
        lastPasteboardChangeCount = pb.changeCount

        copiedItemID = item.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.copiedItemID == item.id {
                self?.copiedItemID = nil
            }
        }
    }

    func openItem(_ item: ScreenshotShelfItem) {
        NSWorkspace.shared.open(item.url)
    }

    func removeOrTrashItem(_ item: ScreenshotShelfItem) {
        if item.isClipboardTemp {
            try? FileManager.default.removeItem(at: item.url)
        } else {
            // Kullanıcı dosyaları asla kalıcı silinmez, yalnızca Çöp Kutusu'na taşınır
            try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            items.removeAll { $0.id == item.id || $0.url == item.url }
            recentItems.removeAll { $0.id == item.id || $0.url == item.url }
        }
        if items.isEmpty {
            dismiss(animated: true)
        } else {
            layoutPanel()
        }
    }

    private func restartCountdown() {
        countdownTimer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            guard self.isVisible else {
                self.countdownTimer?.invalidate()
                return
            }
            if self.isPinned || self.isHoveringShelf { return }
            if self.remainingSeconds > 1 {
                self.remainingSeconds -= 1
            } else {
                self.dismiss(animated: true)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        countdownTimer = t
    }

    private func ensurePanel() {
        if panel != nil { return }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 128),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = false
        p.acceptsMouseMovedEvents = true

        let hv = NSHostingView(rootView: ScreenshotClotheslineView(controller: self))
        hv.wantsLayer = true
        hv.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentView = hv

        panel = p
        hostingView = hv
    }

    private func layoutPanel() {
        guard let p = panel else { return }
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let scr = screen else { return }

        let count = max(1, items.count)
        let cardStep: CGFloat = 104
        let panelWidth = min(scr.frame.width - 48, max(236, CGFloat(count) * cardStep + 76))
        let panelHeight: CGFloat = 128

        // Çentiğin hemen altı (menü çubuğu çizgisinin altından başlar)
        let menuBarHeight = max(26, scr.frame.maxY - scr.visibleFrame.maxY)
        let topY = scr.frame.maxY - menuBarHeight - 2
        let originX = round(scr.frame.midX - panelWidth / 2)
        let originY = round(topY - panelHeight)

        p.setFrame(NSRect(x: originX, y: originY, width: panelWidth, height: panelHeight), display: true)
    }
}

// MARK: - SwiftUI Kompakt "İpe Serilmiş Askı" Görünümü

struct ScreenshotClotheslineView: View {
    @ObservedObject var controller: ScreenshotShelfController

    private var lang: AppLanguage { DisplayAutomationManager.shared.lang }

    var body: some View {
        ZStack(alignment: .top) {
            if controller.isVisible && !controller.items.isEmpty {
                VStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        // Hafif kavisli yarı-saydam çamaşır ipi
                        ClotheslineCordShape()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.18),
                                        Color(red: 0.43, green: 0.91, blue: 0.82).opacity(0.55),
                                        Color.white.opacity(0.18)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                            )
                            .frame(height: 18)
                            .padding(.top, 5)

                        // Kartlar + Sağ üst mini geri sayım kapsülü
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(Array(controller.items.enumerated()), id: \.element.id) { idx, item in
                                let dip = cordDipOffset(index: idx, total: controller.items.count)
                                ScreenshotHangingCard(
                                    item: item,
                                    isHovered: controller.hoveredItemID == item.id,
                                    isCopied: controller.copiedItemID == item.id,
                                    isPinned: controller.isPinned,
                                    onHover: { inside in
                                        withAnimation(.easeOut(duration: 0.14)) {
                                            controller.hoveredItemID = inside ? item.id : (controller.hoveredItemID == item.id ? nil : controller.hoveredItemID)
                                        }
                                    },
                                    onCopy: { controller.copyItem(item) },
                                    onTogglePin: { controller.togglePin() },
                                    onDelete: { controller.removeOrTrashItem(item) },
                                    onOpen: { controller.openItem(item) }
                                )
                                .padding(.top, dip)
                            }
                        }
                        .padding(.horizontal, 18)

                        // Sağ köşe kompakt geri sayım & kapat kapsülü
                        HStack(spacing: 5) {
                            Circle()
                                .fill(controller.isPinned ? Color.orange : Color(red: 0.43, green: 0.91, blue: 0.82))
                                .frame(width: 6, height: 6)
                            Text(controller.isPinned ? lang.t("Sabit", "Pin") : "\(controller.remainingSeconds)s")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.9))
                            Button(action: { controller.dismiss(animated: true) }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white.opacity(0.75))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.68))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
                        )
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 8)
                        .padding(.top, 2)
                    }
                }
                .onHover { hovering in
                    controller.setHoveringShelf(hovering)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func cordDipOffset(index: Int, total: Int) -> CGFloat {
        guard total > 1 else { return 6 }
        let t = CGFloat(index) / CGFloat(total - 1)
        // Parabolik ip sarkması: ortada en derin (~11pt), kenarlarda (~4pt)
        let dip = 4.0 * t * (1.0 - t)
        return 3.5 + dip * 7.5
    }
}

struct ClotheslineCordShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 4, y: 2))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - 4, y: 2),
            control: CGPoint(x: rect.midX, y: rect.maxY + 4)
        )
        return path
    }
}

struct ScreenshotHangingCard: View {
    let item: ScreenshotShelfItem
    let isHovered: Bool
    let isCopied: Bool
    let isPinned: Bool
    let onHover: (Bool) -> Void
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void
    let onOpen: () -> Void

    private var accentMint: Color { Color(red: 0.43, green: 0.91, blue: 0.82) }

    var body: some View {
        VStack(spacing: 3) {
            ZStack(alignment: .top) {
                // Polaroid / Cam kart gövdesi (kompakt 94x66)
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.10, blue: 0.13).opacity(0.92))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    isHovered ? accentMint.opacity(0.95) : Color.white.opacity(0.22),
                                    lineWidth: isHovered ? 1.4 : 0.75
                                )
                        )
                        .shadow(color: Color.black.opacity(0.42), radius: isHovered ? 9 : 5, x: 0, y: 4)

                    Image(nsImage: item.thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 84, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .padding(.top, 2)

                    // Yerel macOS sürükle-bırak (NSDraggingSource) katmanı
                    DraggableScreenshotOverlay(
                        fileURL: item.url,
                        dragImage: item.thumbnail,
                        onDoubleClick: onOpen
                    )
                    .frame(width: 92, height: 64)

                    if isCopied {
                        Text("✓")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(accentMint))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 92, height: 64)
                .padding(.top, 8)

                // Minimalist metalik/cam mandal
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.62), Color(white: 0.34)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
                    )
                    .frame(width: 8, height: 14)
                    .shadow(color: Color.black.opacity(0.35), radius: 2, x: 0, y: 1)
            }
            .rotationEffect(.degrees(isHovered ? 0 : item.tiltAngle))
            .scaleEffect(isHovered ? 1.07 : 1.0)

            // Hover mini aksiyon çubuğu (Kopyala · Sabitle · Sil)
            HStack(spacing: 5) {
                ShelfMiniButton(icon: isCopied ? "checkmark" : "doc.on.doc", active: isCopied, action: onCopy)
                ShelfMiniButton(icon: isPinned ? "pin.fill" : "pin", active: isPinned, action: onTogglePin)
                ShelfMiniButton(icon: "trash", active: false, destructive: true, action: onDelete)
            }
            .opacity(isHovered ? 1.0 : 0.0)
            .allowsHitTesting(isHovered)
        }
        .onHover(perform: onHover)
    }
}

struct ShelfMiniButton: View {
    let icon: String
    let active: Bool
    var destructive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(
                    destructive ? Color(red: 1.0, green: 0.45, blue: 0.45)
                    : (active ? Color(red: 0.43, green: 0.91, blue: 0.82) : .white.opacity(0.9))
                )
                .frame(width: 21, height: 21)
                .background(
                    Circle()
                        .fill(Color.black.opacity(0.75))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6))
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Native NSDraggingSource Sürükle-Bırak Katmanı

struct DraggableScreenshotOverlay: NSViewRepresentable {
    let fileURL: URL
    let dragImage: NSImage
    let onDoubleClick: () -> Void

    func makeNSView(context: Context) -> DraggableScreenshotNSView {
        let v = DraggableScreenshotNSView()
        v.fileURL = fileURL
        v.dragImage = dragImage
        v.onDoubleClick = onDoubleClick
        return v
    }

    func updateNSView(_ nsView: DraggableScreenshotNSView, context: Context) {
        nsView.fileURL = fileURL
        nsView.dragImage = dragImage
        nsView.onDoubleClick = onDoubleClick
    }
}

final class DraggableScreenshotNSView: NSView, NSDraggingSource {
    var fileURL: URL?
    var dragImage: NSImage?
    var onDoubleClick: (() -> Void)?
    private var mouseDownPoint: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        mouseDownPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint, let url = fileURL else { return }
        let current = convert(event.locationInWindow, from: nil)
        if hypot(current.x - start.x, current.y - start.y) < 4 { return }
        mouseDownPoint = nil

        let dragItem = NSDraggingItem(pasteboardWriter: url as NSURL)
        let preview = dragImage ?? NSImage(size: NSSize(width: 84, height: 54))
        dragItem.setDraggingFrame(NSRect(x: 4, y: 4, width: 84, height: 54), contents: preview)
        beginDraggingSession(with: [dragItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return context == .outsideApplication ? [.copy, .move] : .copy
    }
}


// MARK: - Çentik Hub "Görüntüler" Sekmesi

struct NotchScreenshotsTabView: View {
    @ObservedObject var controller = ScreenshotShelfController.shared
    private var lang: AppLanguage { DisplayAutomationManager.shared.lang }
    private var accentMint: Color { Color(red: 0.43, green: 0.91, blue: 0.82) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label(
                    lang.t("Son Ekran Görüntüleri (\(controller.recentItems.count))", "Recent Screenshots (\(controller.recentItems.count))"),
                    systemImage: "photo.on.rectangle.angled"
                )
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))

                Spacer()

                Button(action: { controller.refreshRecentHistory(openShelfAfter: true) }) {
                    HStack(spacing: 4) {
                        Image(systemName: "line.diagonal")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(lang.t("İpe As", "Hang on Line"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accentMint))
                }
                .buttonStyle(.plain)

                Button(action: { controller.refreshRecentHistory(openShelfAfter: false) }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 24, height: 22)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .help(lang.t("Yenile", "Refresh"))
            }

            if controller.recentItems.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 5) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 18))
                            .foregroundColor(.white.opacity(0.45))
                        Text(lang.t("⌘⇧3 / 4 / 5 ile ekran görüntüsü aldığında burada ve askıda görünür.", "Screenshots taken with ⌘⇧3 / 4 / 5 appear here and on the clothesline."))
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(controller.recentItems) { item in
                            NotchHubScreenshotCard(
                                item: item,
                                isCopied: controller.copiedItemID == item.id,
                                onCopy: { controller.copyItem(item) },
                                onDelete: { controller.removeOrTrashItem(item) },
                                onOpen: { controller.openItem(item) }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .onAppear {
            if controller.recentItems.isEmpty {
                controller.refreshRecentHistory(openShelfAfter: false)
            }
        }
    }
}

private struct NotchHubScreenshotCard: View {
    let item: ScreenshotShelfItem
    let isCopied: Bool
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onOpen: () -> Void

    @State private var hovered = false
    private var accentMint: Color { Color(red: 0.43, green: 0.91, blue: 0.82) }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(hovered ? accentMint.opacity(0.9) : Color.white.opacity(0.18), lineWidth: hovered ? 1.2 : 0.7)
                    )

                Image(nsImage: item.thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 82, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                DraggableScreenshotOverlay(
                    fileURL: item.url,
                    dragImage: item.thumbnail,
                    onDoubleClick: onOpen
                )
                .frame(width: 88, height: 58)

                if isCopied {
                    Text("✓")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accentMint))
                }
            }
            .frame(width: 88, height: 58)

            HStack(spacing: 6) {
                Button(action: onCopy) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(isCopied ? accentMint : .white.opacity(0.82))
                }
                .buttonStyle(.plain)

                Button(action: onOpen) {
                    Image(systemName: "eye")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                }
                .buttonStyle(.plain)

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(Color(red: 1.0, green: 0.45, blue: 0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) { hovered = inside }
        }
    }
}
