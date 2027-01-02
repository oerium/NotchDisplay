import Cocoa
import SwiftUI
import CryptoKit

// MARK: - Main Entry Point

@main
struct NotchDisplayMain {
    static func main() {
        UpdateExchange.runIfRequested()
        if CommandLine.arguments.contains("--self-test") {
            let ok = runMac25SelfTests()
            Foundation.exit(ok ? 0 : 1)
        }
        if CommandLine.arguments.contains("--list") {
            runCLIDiagnostics()
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    private static func runCLIDiagnostics() {
        let displays = DisplayEngine.shared.connectedDisplays()
        print("=== NotchDisplay — Ekran & Ses Tanılama ===")
        for d in displays {
            let mode = BrightnessEngine.shared.controlMode(for: d, allDisplays: displays)
            print("\n• \(d.name) [\(d.isBuiltIn ? "Dahili" : "Harici")] — \(mode.rawValue)")
            print("  Anahtar : \(d.uniqueKey)")
            print("  ID      : \(d.id)")
            if d.supportsReferenceModes {
                print("  Aktif Referans Modu: \(d.activeReferenceMode ?? "-")")
                print("  Referans Modları: \(d.availableReferenceModes.joined(separator: ", "))")
            } else {
                print("  Aktif ICC Profili: \(d.activeICCProfileName ?? "-")")
            }
        }
        print("\n=== Ses Çıkış Kanalları ===")
        let activeID = AudioEngine.shared.defaultOutputDeviceID()
        for dev in AudioEngine.shared.outputDevices() {
            let mark = (dev.id == activeID) ? "*" : " "
            print(" [\(mark)] \(dev.name) (UID: \(dev.uid))")
        }
    }

    /// Gerçek monitör/ses sistem ayarlarına DOKUNMADAN tüm Mac25 9 madde mantığını doğrular.
    private static func runMac25SelfTests() -> Bool {
        var passed = 0
        var failed = 0
        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            if condition {
                passed += 1
                print("[PASS] \(name)")
            } else {
                failed += 1
                print("[FAIL] \(name)\(detail.isEmpty ? "" : " — \(detail)")")
            }
        }

        // 0. Mac25 İzolasyon testi
        #if MAC25_ISOLATED
        check("Mac25 Isolation: bundleID & OTA disabled",
              AppIsolation.isIsolated && AppIsolation.bundleID == "com.oerium.notchdisplay.mac25" && !AppIsolation.isOTAEnabled && AppIsolation.configFolderName == "NotchDisplay-Mac25")
        #else
        check("Production Isolation defaults", !AppIsolation.isIsolated && AppIsolation.isOTAEnabled)
        #endif

        // 1. Madde 1: Pil / Sıcaklık / Render modelleri & etiketleri
        let idleRender = RenderActivityStatus.idle
        let activeRender = RenderActivityStatus(isActive: true, appName: "FFmpeg", progressPercent: 64, cpuPercent: 180, elapsedSeconds: 95)
        check("Madde 1: RenderActivityStatus labels",
              idleRender.compactLabel(.tr) == "Boşta" && activeRender.compactLabel(.tr) == "FFmpeg 64%")

        // 2. Madde 4: YouTube video ID -> hqdefault.jpg & thumbnail çözümü
        let yt1 = NowPlayingInfo.extractYouTubeVideoID(from: "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=12s")
        let yt2 = NowPlayingInfo.extractYouTubeVideoID(from: "https://youtu.be/dQw4w9WgXcQ")
        let yt3 = NowPlayingInfo.extractYouTubeVideoID(from: "https://www.youtube.com/shorts/dQw4w9WgXcQ")
        let yt4 = NowPlayingInfo.extractYouTubeVideoID(from: "https://music.youtube.com/watch?v=dQw4w9WgXcQ")
        let npYT = NowPlayingInfo(title: "Test", artist: "Artist", album: "YouTube", appName: "Chrome", bundleID: "com.google.Chrome", mediaURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ", isPlaying: true, artwork: nil)
        check("Madde 4: YouTube ID extraction & hqdefault fallback",
              yt1 == "dQw4w9WgXcQ" && yt2 == "dQw4w9WgXcQ" && yt3 == "dQw4w9WgXcQ" && yt4 == "dQw4w9WgXcQ" &&
              npYT.thumbnailURL?.absoluteString == "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")

        // 3. Madde 11: Multi-fallback komut zinciri (Spotify / Apple Music / Browser)
        let spChain = MediaControllerBridge.buildCommandFallbackChain(
            bundleID: "com.spotify.client", spotifyCmd: "next track", musicCmd: "next track",
            mediaRemoteCmd: MediaControllerBridge.kMRNextTrack, hidKeyCode: 17
        )
        let brChain = MediaControllerBridge.buildCommandFallbackChain(
            bundleID: "com.google.Chrome", spotifyCmd: "previous track", musicCmd: "previous track",
            mediaRemoteCmd: MediaControllerBridge.kMRPreviousTrack, hidKeyCode: 18
        )
        check("Madde 11: Media next/prev fallback chains",
              spChain == [.appleScript(app: "Spotify", command: "next track"), .mediaRemote(commandID: 4), .hidMediaKey(keyCode: 17)] &&
              brChain == [.mediaRemote(commandID: 5), .hidMediaKey(keyCode: 18)])

        // 4. Madde 12: Bildirim safe-area hesabı (donanım çentikli ve çentiksiz)
        let hudNotch = NotchGeometry.inlineHUDMetrics(hasHardwareNotch: true, hardwareNotchHeight: 34, form: .classic)
        let hudFlat = NotchGeometry.inlineHUDMetrics(hasHardwareNotch: false, hardwareNotchHeight: 0, form: .classic)
        check("Madde 12: Inline HUD safe top inset clears hardware notch",
              hudNotch.topSafeInset == 34 && hudNotch.height == 82 && hudFlat.topSafeInset == 0 && hudFlat.height == 48)

        // 5. Madde 13: 4 özgün çentik formu + Codable kalıcılık
        var prefs = MenuPreferences()
        prefs.notchShapeForm = .floatingIsland
        prefs.notchDisplayMode = .autoOnActivity
        let encoded = try? JSONEncoder().encode(prefs)
        let decoded = encoded.flatMap { try? JSONDecoder().decode(MenuPreferences.self, from: $0) }
        check("Madde 13: 4 NotchShapeForm cases & Codable persistence",
              NotchShapeForm.allCases.count == 4 &&
              NotchShapeForm.floatingIsland.topMargin > 0 &&
              decoded?.notchShapeForm == .floatingIsland)

        // 6. Madde 16: 3 çentik davranış modu görünürlük mantığı
        let hoverHidden = !NotchGeometry.shouldShowNotchSurface(mode: .hoverOnly, isExpanded: false, isPinned: false, hudVisible: false, isPlayingMedia: true, isRenderActive: false, isHoveringTrigger: false)
        let hoverShown = NotchGeometry.shouldShowNotchSurface(mode: .hoverOnly, isExpanded: false, isPinned: false, hudVisible: false, isPlayingMedia: false, isRenderActive: false, isHoveringTrigger: true)
        let autoHidden = !NotchGeometry.shouldShowNotchSurface(mode: .autoOnActivity, isExpanded: false, isPinned: false, hudVisible: false, isPlayingMedia: false, isRenderActive: false, isHoveringTrigger: false)
        let autoPlaying = NotchGeometry.shouldShowNotchSurface(mode: .autoOnActivity, isExpanded: false, isPinned: false, hudVisible: false, isPlayingMedia: true, isRenderActive: false, isHoveringTrigger: false)
        let alwaysShown = NotchGeometry.shouldShowNotchSurface(mode: .alwaysVisible, isExpanded: false, isPinned: false, hudVisible: false, isPlayingMedia: false, isRenderActive: false, isHoveringTrigger: false)
        check("Madde 16: NotchDisplayMode visibility matrix & persistence",
              hoverHidden && hoverShown && autoHidden && autoPlaying && alwaysShown && decoded?.notchDisplayMode == .autoOnActivity)

        // 7. Madde 17: Ses feedback-loop / mute-0 / NaN yazım koruması
        let blockMutedZero = DisplayAutomationManager.shouldIgnoreVolumeWrite(requested: 0.0, current: 0.5, isMuted: true, isSyncing: false, userInitiated: true)
        let blockSyncing = DisplayAutomationManager.shouldIgnoreVolumeWrite(requested: 0.2, current: 0.5, isMuted: false, isSyncing: true, userInitiated: true)
        let blockNaN = DisplayAutomationManager.shouldIgnoreVolumeWrite(requested: .nan, current: 0.5, isMuted: false, isSyncing: false, userInitiated: true)
        let allowUserChange = !DisplayAutomationManager.shouldIgnoreVolumeWrite(requested: 0.65, current: 0.5, isMuted: false, isSyncing: false, userInitiated: true)
        check("Madde 17: Volume feedback-loop & muted-zero guard",
              blockMutedZero && blockSyncing && blockNaN && allowUserChange)

        print("Self-test summary: \(passed) passed, \(failed) failed")
        return failed == 0
    }
}

// MARK: - Custom Minimalist NotchDisplay (Logo D) Menu Bar Icon

private func makePrismMenuBarImage() -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size, flipped: false) { _ in
        NSColor.labelColor.setStroke()
        NSColor.labelColor.setFill()

        // Yuvarlatılmış Mac ekran çerçevesi
        let frame = NSBezierPath(roundedRect: NSRect(x: 1.8, y: 2.6, width: 14.4, height: 12.8), xRadius: 3.2, yRadius: 3.2)
        frame.lineWidth = 1.45
        frame.stroke()

        // Üst ortada Dinamik Çentik kapsülü
        let pill = NSBezierPath(roundedRect: NSRect(x: 6.2, y: 12.0, width: 5.6, height: 2.1), xRadius: 1.05, yRadius: 1.05)
        pill.fill()

        // Merkezde parlaklık güneş halkası
        let sun = NSBezierPath(ovalIn: NSRect(x: 7.5, y: 5.7, width: 3.0, height: 3.0))
        sun.lineWidth = 1.25
        sun.stroke()

        return true
    }
    image.isTemplate = true
    return image
}

// MARK: - AppDelegate & Menu Bar Popover

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var quickWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var globalClickMonitor: Any?
    private let manager = DisplayAutomationManager.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        CrashFeedbackManager.shared.install()
        manager.syncDockIconVisibility()
        manager.applyAppearanceMode()
        setupMainMenu()
        MediaKeyEngine.shared.startWithFirstRunPrompt()
        TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
        ScreenshotShelfController.shared.applyPreferences(manager.config.menuPrefs)
        // C2: Otomatik güncelleyici her açılışta arka planda başlar (Mac25 izole sürümde kapalı)
        if AppIsolation.isOTAEnabled {
            NotchUpdateManager.shared.start()
            UpdateExchange.confirmStartup()
        }
        OERUsageCounter.scheduleIfNeeded()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = AppIsolation.statusItemAutosaveName
        item.isVisible = true
        if let button = item.button {
            button.image = makePrismMenuBarImage()
            button.imagePosition = .imageOnly
            button.toolTip = "NotchDisplay"
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        statusItem = item

        let hosting = NSHostingController(
            rootView: MenuBarPopoverView(
                manager: manager,
                onOpenSettings: { [weak self] in
                    self?.closeAllPopups()
                    self?.openSettingsWindow()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
        hosting.sizingOptions = [.preferredContentSize]

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.delegate = self
        pop.contentViewController = hosting
        popover = pop

        NotchHubController.shared.configure { [weak self] in
            self?.closeAllPopups()
            self?.openSettingsWindow()
        }
        manager.scheduleReevaluation(reason: manager.lang.t("Uygulama başlatıldı", "App launched"), delay: 0.8)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "NotchDisplay")
        let settingsItem = NSMenuItem(title: manager.lang.t("Ayarlar…", "Settings…"), action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(NSMenuItem(title: manager.lang.t("NotchDisplay'den Çık", "Quit NotchDisplay"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    @objc private func openSettingsFromMenu() {
        closeAllPopups()
        openSettingsWindow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DispatchQueue.main.async { [weak self] in
            self?.openQuickControlWindow()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotchUpdateManager.shared.applyStagedOnQuit()
        removeGlobalClickMonitor()
        manager.flushConfigNow()
        MediaKeyEngine.shared.stop()
        TrackpadGestureEngine.shared.stop()
        ScreenshotShelfController.shared.stop()
        BrightnessEngine.shared.resetGamma()
    }

    func applicationDidResignActive(_ notification: Notification) {
        if popover?.isShown == true {
            closePopover()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        removeGlobalClickMonitor()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let pop = popover else { return }
        if quickWindow?.isVisible == true {
            quickWindow?.orderOut(nil)
        }
        if pop.isShown {
            closePopover()
        } else {
            manager.refreshHardwareState()
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            startGlobalClickMonitor()
        }
    }

    func openQuickControlWindow() {
        if popover?.isShown == true {
            closePopover()
        }
        manager.refreshHardwareState()

        if let window = quickWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = ScrollView {
            MenuBarPopoverView(
                manager: manager,
                onOpenSettings: { [weak self] in
                    self?.closeAllPopups()
                    self?.openSettingsWindow()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        }
        .frame(width: 344, height: 500)

        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "NotchDisplay"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 344, height: 500))
        window.isReleasedWhenClosed = false

        let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main
        if let vf = screen?.visibleFrame {
            let x = vf.maxX - 344 - 20
            let y = vf.maxY - 528 - 16
            window.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            window.center()
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        quickWindow = window
    }

    private func closePopover() {
        removeGlobalClickMonitor()
        popover?.performClose(nil)
    }

    private func closeAllPopups() {
        removeGlobalClickMonitor()
        if popover?.isShown == true {
            popover?.performClose(nil)
        }
        if quickWindow?.isVisible == true {
            quickWindow?.orderOut(nil)
        }
    }

    private func startGlobalClickMonitor() {
        removeGlobalClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self else { return }
            if self.popover?.isShown == true {
                DispatchQueue.main.async {
                    self.closePopover()
                }
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }

    func openSettingsWindow() {
        manager.refreshHardwareState()
        let title = manager.lang.t("NotchDisplay — Ayarlar", "NotchDisplay — Settings")
        if let window = settingsWindow {
            window.title = title
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: PreferencesWindowView(manager: manager))
        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 780, height: 590))
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }
}

// MARK: - Theme & Appearance SwiftUI Extensions

extension AppAccentTheme {
    var swiftUIColor: Color {
        let c = rgb
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    var secondarySwiftUIColor: Color {
        let c = secondaryRGB
        return Color(red: c.0, green: c.1, blue: c.2)
    }
}

extension AppAppearanceMode {
    var swiftUIColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Minimalist Glass Visual Primitives

struct PrismEmblemView: View {
    var size: CGFloat = 18
    @ObservedObject private var manager = DisplayAutomationManager.shared

    var body: some View {
        let theme = manager.config.accentTheme
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.22), Color(white: 0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.75), theme.swiftUIColor.opacity(0.55)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: max(1.0, size * 0.08)
                        )
                )
            Capsule()
                .fill(Color.black)
                .frame(width: size * 0.42, height: max(2.2, size * 0.15))
                .offset(y: -size * 0.29)
            Circle()
                .stroke(Color.white.opacity(0.95), lineWidth: max(1.1, size * 0.09))
                .frame(width: size * 0.28, height: size * 0.28)
                .offset(y: size * 0.06)
        }
        .frame(width: size, height: size)
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.thinMaterial)
                    .opacity(0.85)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Minimalist Slim Glass Slider

struct GlassSlimSlider: View {
    @Binding var value: Double
    let iconName: String
    var showPercentage: Bool = true
    var valueLabel: String? = nil
    var isDisabled: Bool = false
    var disabledHint: String? = nil
    var tintColor: Color = .white
    var onIconTap: (() -> Void)? = nil
    var onChanged: (Double) -> Void

    private let trackHeight: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Button {
                    if !isDisabled {
                        onIconTap?()
                    }
                } label: {
                    Image(systemName: isDisabled ? "lock" : iconName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(isDisabled ? .secondary : .primary.opacity(0.82))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .disabled(isDisabled || onIconTap == nil)

                GeometryReader { geo in
                    let width = max(geo.size.width, 16)
                    let clamped = max(0, min(1, value))
                    let fillWidth = max(clamped > 0.005 ? trackHeight : 0, width * CGFloat(clamped))

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.11))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                            )
                            .frame(height: trackHeight)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        tintColor.opacity(isDisabled ? 0.35 : 0.78),
                                        tintColor.opacity(isDisabled ? 0.45 : 0.98)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: fillWidth, height: trackHeight)

                        if !isDisabled {
                            Circle()
                                .fill(Color.white)
                                .shadow(color: .black.opacity(0.24), radius: 2.5, x: 0, y: 1)
                                .frame(width: 14, height: 14)
                                .offset(x: max(0, min(width - 14, width * CGFloat(clamped) - 7)))
                        }
                    }
                    .frame(height: 18)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                guard !isDisabled else { return }
                                let ratio = Double(gesture.location.x / width)
                                let next = max(0, min(1, ratio))
                                value = next
                                onChanged(next)
                            }
                    )
                }
                .frame(height: 18)

                if let customLabel = valueLabel {
                    Text(customLabel)
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(width: 40, alignment: .trailing)
                } else if showPercentage {
                    Text("\(Int((max(0, min(1, value)) * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
            }

            if isDisabled, let hint = disabledHint {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .padding(.leading, 30)
            }
        }
    }
}

// MARK: - Menu Bar Popover UI (Minimalist Cam)

struct MenuBarPopoverView: View {
    @ObservedObject var manager: DisplayAutomationManager
    let onOpenSettings: () -> Void
    let onQuit: () -> Void
    @State private var showAutoHelpPopover = false
    @State private var modeStatusMessage: String? = nil
    @State private var showAddRuleShortcut = false

    private var visibleDisplays: [DisplayInfo] {
        let externals = manager.displays.filter { !$0.isBuiltIn }
        let builtIns = manager.config.menuPrefs.showBuiltInDisplay
            ? manager.displays.filter { $0.isBuiltIn }
            : []
        return externals + builtIns
    }

    private func showTransientModeNotice(_ text: String, needsRule: Bool = false) {
        withAnimation(.easeInOut(duration: 0.18)) {
            modeStatusMessage = text
            showAddRuleShortcut = needsRule
        }
        let delay: TimeInterval = needsRule ? 6.0 : 3.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if modeStatusMessage == text {
                withAnimation(.easeInOut(duration: 0.2)) {
                    modeStatusMessage = nil
                    showAddRuleShortcut = false
                }
            }
        }
    }

    var body: some View {
        let lang = manager.lang
        let accent = manager.config.accentTheme.swiftUIColor
        VStack(alignment: .leading, spacing: 11) {
            // Üst Minimalist Cam Başlık
            HStack(spacing: 5) {
                PrismEmblemView(size: 15)
                Text("NotchDisplay")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.92))

                Spacer()

                Button {
                    manager.config.language = (lang == .tr) ? .en : .tr
                    manager.saveConfig()
                } label: {
                    Text(lang.shortLabel)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(accent.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .help(lang.t("Dili değiştir (TR / EN)", "Switch language (TR / EN)"))

                Button {
                    manager.config.autoSwitchEnabled.toggle()
                    manager.saveConfig()
                    if manager.config.autoSwitchEnabled {
                        let hasActiveRule = manager.config.rules.contains(where: { $0.isEnabled })
                        if hasActiveRule {
                            manager.evaluateAndApply(force: true, reason: lang.t("Otomatik mod açıldı", "Auto mode enabled"))
                            showTransientModeNotice(lang.t("Otomatik aktif — kural uygulandı.", "Auto active — rule applied."))
                        } else {
                            showTransientModeNotice(
                                lang.t("Otomatik açık ama henüz kural yok.", "Auto is on, but no rules exist yet."),
                                needsRule: true
                            )
                        }
                    } else {
                        showTransientModeNotice(lang.t("Manuel mod — monitör takılınca ayarlar değişmez.", "Manual mode — settings stay fixed on plug/unplug."))
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(manager.config.autoSwitchEnabled ? accent : Color.secondary.opacity(0.45))
                            .frame(width: 6, height: 6)
                        Text(manager.config.autoSwitchEnabled ? lang.t("Otomatik", "Auto") : lang.t("Manuel", "Manual"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(manager.config.autoSwitchEnabled ? accent : .primary.opacity(0.85))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(manager.config.autoSwitchEnabled ? accent.opacity(0.14) : Color.primary.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(manager.config.autoSwitchEnabled ? accent.opacity(0.42) : Color.white.opacity(0.16), lineWidth: 0.75))
                }
                .buttonStyle(.plain)
                .help(lang.t("Monitör bağlanınca kuralları otomatik uygula / elle kontrol et", "Auto-apply monitor rules on connect or keep manual control"))

                Button {
                    showAutoHelpPopover.toggle()
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(lang.t("Otomatik / Manuel modu nedir?", "What is Auto / Manual mode?"))
                .popover(isPresented: $showAutoHelpPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(lang.t("Otomatik vs Manuel Mod", "Auto vs Manual Mode"), systemImage: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                        Text(lang.t(
                            "• Otomatik: Harici monitör bağlandığında veya çıkarıldığında Ayarlar → Kurallar bölümündeki renk profili, parlaklık ve ses ayarlarını kendiliğinden uygular.",
                            "• Auto: Automatically applies color profile, brightness, and audio rules from Settings → Rules when monitors connect or disconnect."
                        ))
                        .font(.system(size: 11))
                        .foregroundColor(.primary.opacity(0.88))
                        Text(lang.t(
                            "• Manuel: Monitör takıp çıkarınca ayarlara kendiliğinden dokunmaz; yalnızca senin seçtiğin değerler kalır.",
                            "• Manual: Never changes your settings on connect/disconnect; keeps only what you pick manually."
                        ))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    }
                    .padding(12)
                    .frame(width: 268)
                }
            }
            .padding(.horizontal, 3)

            if let notice = modeStatusMessage {
                HStack(spacing: 6) {
                    Image(systemName: showAddRuleShortcut ? "info.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundColor(accent)
                    Text(notice)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.primary.opacity(0.9))
                        .lineLimit(2)
                    Spacer()
                    if showAddRuleShortcut {
                        Button(lang.t("Kural Ekle", "Add Rule")) {
                            onOpenSettings()
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(accent.opacity(0.16)))
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(accent.opacity(0.09)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(accent.opacity(0.28), lineWidth: 0.7))
            }

            // Ekran Kartları
            ForEach(visibleDisplays) { display in
                GlassDisplayCard(display: display, manager: manager)
            }

            // Ses Kartı
            if manager.config.menuPrefs.showVolumeSlider || manager.config.menuPrefs.showAudioChannelPicker {
                GlassAudioCard(manager: manager)
            }

            // Alt Minimalist Cam Aksiyon Çubuğu
            HStack(spacing: 8) {
                GlassFooterButton(title: lang.t("Uygula", "Apply"), icon: "sparkles") {
                    manager.evaluateAndApply(force: true, reason: lang.t("Menüden uygulandı", "Applied from menu"))
                }
                .keyboardShortcut("r", modifiers: .command)

                GlassFooterButton(title: lang.t("Ayarlar", "Settings"), icon: "slider.horizontal.3") {
                    onOpenSettings()
                }
                .keyboardShortcut(",", modifiers: .command)

                GlassFooterButton(title: lang.t("Çıkış", "Quit"), icon: "power", isDestructive: true) {
                    onQuit()
                }
                .keyboardShortcut("q", modifiers: .command)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .frame(width: 332)
        .background(.ultraThinMaterial)
        .tint(accent)
        .preferredColorScheme(manager.config.appearanceMode.swiftUIColorScheme)
    }
}

struct GlassFooterButton: View {
    let title: String
    let icon: String
    var isDestructive: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundColor(isDestructive && isHovered ? .red : .primary.opacity(0.88))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.13) : Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.12), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Color Profile Guide & Hybrid Preset Popover (Konsept B + A + C)

struct ColorGuideInfo: Identifiable, Equatable {
    let id: String
    let title: String
    let gamutBadge: String
    let summary: String
    let referenceTip: String
}

enum ColorWorkflowPreset: String, CaseIterable, Identifiable {
    case filmVideo
    case design
    case photoPrint
    case webDaily
    case gaming
    case codeReading

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .filmVideo: return "film"
        case .design: return "paintpalette"
        case .photoPrint: return "camera.aperture"
        case .webDaily: return "globe"
        case .gaming: return "gamecontroller"
        case .codeReading: return "chevron.left.forwardslash.chevron.right"
        }
    }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .filmVideo: return lang.t("Film & Video", "Film & Video")
        case .design: return lang.t("Tasarım", "Design")
        case .photoPrint: return lang.t("Fotoğraf & Baskı", "Photo & Print")
        case .webDaily: return lang.t("Web & Günlük", "Web & Daily")
        case .gaming: return lang.t("Oyun", "Gaming")
        case .codeReading: return lang.t("Kod & Okuma", "Code & Reading")
        }
    }

    func shortSpec(_ lang: AppLanguage) -> String {
        switch self {
        case .filmVideo: return lang.t("Rec.709 / Sinema", "Rec.709 / Cinema")
        case .design: return "Display P3"
        case .photoPrint: return "Adobe RGB"
        case .webDaily: return "sRGB"
        case .gaming: return lang.t("Canlı P3 • HDR", "Vivid P3 • HDR")
        case .codeReading: return lang.t("Dengeli Konfor", "Balanced Comfort")
        }
    }

    func guideInfo(_ lang: AppLanguage) -> ColorGuideInfo {
        switch self {
        case .filmVideo:
            return ColorGuideInfo(
                id: id,
                title: title(lang),
                gamutBadge: "Rec.709 • Broadcast",
                summary: lang.t(
                    "YouTube, Reels, Shorts, dizi ve yayın kurgusu için standart video renk uzayıdır.",
                    "Standard video color space for YouTube, Reels, Shorts, and broadcast editing."
                ),
                referenceTip: lang.t(
                    "Referans İpucu: Monitörün kendi menüsünde (OSD) sRGB veya Rec.709 modu açıksa renkler diğer ekranlarla birebir tutar.",
                    "Reference Tip: Pair with your monitor's sRGB or Rec.709 OSD preset for accurate cross-screen color."
                )
            )
        case .design:
            return ColorGuideInfo(
                id: id,
                title: title(lang),
                gamutBadge: lang.t("%100 DCI-P3", "100% DCI-P3"),
                summary: lang.t(
                    "Arayüz (UI/UX), dijital illüstrasyon ve Apple ekosistemi (iPhone/Mac) için canlı geniş renk gamıdır.",
                    "Vibrant wide color gamut ideal for UI/UX design, digital art, and Apple displays."
                ),
                referenceTip: lang.t(
                    "Referans İpucu: Monitörün P3/DCI-P3 destekliyorsa OSD menüsünde P3 veya Standart modda en doğru sonucu verir.",
                    "Reference Tip: Best paired with a P3-capable monitor set to its P3 or Native OSD mode."
                )
            )
        case .photoPrint:
            return ColorGuideInfo(
                id: id,
                title: title(lang),
                gamutBadge: lang.t("Adobe RGB • Baskı", "Adobe RGB • Print"),
                summary: lang.t(
                    "Fotoğraf düzenleme, katalog, dergi ve CMYK baskı öncesi renk doğruluğu için geniş yeşil-camgöbeği aralığı sunar.",
                    "Wide cyan-green range built for photography retouching and print/CMYK preparation."
                ),
                referenceTip: lang.t(
                    "Referans İpucu: Baskıya gidecek işlerde monitör parlaklığını %40–%60 (yaklaşık 120 nit) aralığında tutman önerilir.",
                    "Reference Tip: For print prep, keep monitor brightness around 40%–60% (~120 nits) to match paper."
                )
            )
        case .webDaily:
            return ColorGuideInfo(
                id: id,
                title: title(lang),
                gamutBadge: lang.t("%100 sRGB • Evrensel", "100% sRGB • Universal"),
                summary: lang.t(
                    "Web siteleri, e-ticaret ürün fotoğrafları (Shopier/Instagram) ve günlük okuma için tüm cihazlarda tutarlı görünüm sağlar.",
                    "Universal standard for web, e-commerce product photos, and everyday use across all devices."
                ),
                referenceTip: lang.t(
                    "Referans İpucu: Müşterilerin telefon ve bilgisayarlarında göreceği en yakın tonu almak için güvenli varsayılandır.",
                    "Reference Tip: Safest baseline to preview how colors appear on most phones and laptops."
                )
            )
        case .gaming:
            return ColorGuideInfo(
                id: id,
                title: title(lang),
                gamutBadge: lang.t("Canlı P3 • Yüksek Hz", "Vivid P3 • High Hz"),
                summary: lang.t(
                    "Oyunlar ve yüksek dinamik aralıklı (HDR) sahneler için canlı renkler ve yüksek parlaklık sunar; F1/F2 tuşlarını kilitlemez.",
                    "Delivers vibrant colors and high peak luminance for gaming & HDR without locking F1/F2 brightness keys."
                ),
                referenceTip: lang.t(
                    "Referans İpucu: En akıcı deneyim için ekran kartındaki Hz / FPS seçiciden en yüksek yenileme hızını (120/144 Hz+) seçebilirsin.",
                    "Reference Tip: Pair with the highest refresh rate (120/144 Hz+) in the Hz / FPS picker for smoothest motion."
                )
            )
        case .codeReading:
            return ColorGuideInfo(
                id: id,
                title: title(lang),
                gamutBadge: lang.t("Dengeli • Uzun Çalışma", "Balanced • Long Sessions"),
                summary: lang.t(
                    "Kod yazma, metin editörü, belge okuma ve uzun süreli odaklanma için gözü yormayan dengeli kontrast ve nötr beyaz sunar.",
                    "Balanced contrast and neutral whites tuned for long coding, writing, and reading sessions."
                ),
                referenceTip: lang.t(
                    "Referans İpucu: Gece veya yoğun okuma saatlerinde Beyaz Kısma (Göz Sağlığı) ile birlikte kullanıldığında göz yorgunluğunu minimuma indirir.",
                    "Reference Tip: Combine with White Dimming (Eye Comfort) during late-night sessions to minimize glare."
                )
            )
        }
    }

    func matchTarget(display: DisplayInfo, iccProfiles: [ICCProfileInfo]) -> ColorTarget? {
        if display.supportsReferenceModes {
            let keywords: [String]
            switch self {
            case .filmVideo: keywords = ["hdtv", "bt.709", "709", "video"]
            case .design: keywords = ["design", "p3-600", "apple display", "p3"]
            case .photoPrint: keywords = ["photography", "print", "d50"]
            case .webDaily: keywords = ["internet", "web", "srgb"]
            case .gaming: keywords = ["apple xdr", "p3-1600", "apple display", "p3"]
            case .codeReading: keywords = ["apple display", "p3-500", "apple xdr", "srgb"]
            }
            for kw in keywords {
                if let hit = display.availableReferenceModes.first(where: { $0.lowercased().contains(kw) }) {
                    return ColorTarget(type: .referenceMode, value: hit, displayName: hit)
                }
            }
        }
        let iccKeywords: [String]
        switch self {
        case .filmVideo: iccKeywords = ["bt.709", "709", "dci", "p3"]
        case .design: iccKeywords = ["display p3", "dci", "p3"]
        case .photoPrint: iccKeywords = ["adobe rgb", "romm"]
        case .webDaily: iccKeywords = ["srgb", "genel rgb", "generic rgb"]
        case .gaming: iccKeywords = ["dci", "display p3", "p3"]
        case .codeReading: iccKeywords = ["genel rgb", "generic rgb", "renkli lcd", "color lcd", "srgb"]
        }
        for kw in iccKeywords {
            if let hit = iccProfiles.first(where: { $0.name.lowercased().contains(kw) }) {
                return ColorTarget(type: .iccProfile, value: hit.id, displayName: hit.name)
            }
        }
        return nil
    }
}

enum ColorProfileCategory: String, CaseIterable, Identifiable {
    case filmVideo
    case designPhoto
    case webDaily
    case other

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .filmVideo: return lang.t("Film & Video", "Film & Video")
        case .designPhoto: return lang.t("Tasarım & Fotoğraf", "Design & Photo")
        case .webDaily: return lang.t("Web & Günlük", "Web & Daily")
        case .other: return lang.t("Diğer Sistem Profilleri", "Other System Profiles")
        }
    }

    static func classify(profileName: String) -> ColorProfileCategory {
        let lower = profileName.lowercased()
        if lower.contains("709") || lower.contains("2020") || lower.contains("dci") || lower.contains("aces") || lower.contains("smpte") || lower.contains("video") || lower.contains("cinema") {
            return .filmVideo
        }
        if lower.contains("display p3") || lower.contains("adobe") || lower.contains("romm") || lower.contains("prophoto") || lower.contains("p3") {
            return .designPhoto
        }
        if lower.contains("srgb") || lower.contains("genel rgb") || lower.contains("generic rgb") || lower.contains("renkli lcd") || lower.contains("color lcd") {
            return .webDaily
        }
        return .other
    }

    static func guideForProfile(name: String, lang: AppLanguage) -> ColorGuideInfo {
        let lower = name.lowercased()
        if lower.contains("709") {
            return ColorWorkflowPreset.filmVideo.guideInfo(lang)
        } else if lower.contains("2020") {
            return ColorGuideInfo(
                id: name, title: name, gamutBadge: lang.t("HDR • Ultra Geniş", "HDR • Ultra Wide"),
                summary: lang.t("4K/8K HDR sinema ve yeni nesil yayın prodüksiyonu için ultra geniş renk uzayıdır.", "Ultra-wide color space for 4K/8K HDR cinema and broadcast production."),
                referenceTip: lang.t("Referans İpucu: Yalnızca HDR/BT.2020 destekli kurgu işlerinde kullan; günlük kullanımda renkler soluk görünebilir.", "Reference Tip: Use only for HDR/BT.2020 workflows; colors may look muted in daily SDR use.")
            )
        } else if lower.contains("aces") {
            return ColorGuideInfo(
                id: name, title: name, gamutBadge: lang.t("VFX / 3D Lineer", "VFX / 3D Linear"),
                summary: lang.t("Görsel efekt (VFX), 3D render ve sinema renk düzenleme boru hatları için lineer akademi standardıdır.", "Linear Academy standard for VFX, 3D rendering, and cinema grading pipelines."),
                referenceTip: lang.t("Referans İpucu: After Effects/DaVinci ACES renk yönetimi kullanmıyorsan günlük çalışma için Display P3 veya Rec.709 seç.", "Reference Tip: Unless working in an ACES pipeline, pick Display P3 or Rec.709 instead.")
            )
        } else if lower.contains("dci") || lower.contains("smpte") {
            return ColorGuideInfo(
                id: name, title: name, gamutBadge: lang.t("Sinema DCI-P3", "Cinema DCI-P3"),
                summary: lang.t("Dijital sinema projektörleri ve film renk düzenleme (color grading) için referans P3 profilidir.", "Reference P3 profile for digital cinema projection and film color grading."),
                referenceTip: lang.t("Referans İpucu: Karanlık/loş oda ortamında sinema renk düzeltmesi yaparken en doğru kontrastı verir.", "Reference Tip: Ideal in a dim/dark grading suite for cinema contrast accuracy.")
            )
        } else if lower.contains("display p3") {
            return ColorWorkflowPreset.design.guideInfo(lang)
        } else if lower.contains("adobe") || lower.contains("romm") {
            return ColorWorkflowPreset.photoPrint.guideInfo(lang)
        } else if lower.contains("srgb") || lower.contains("genel rgb") || lower.contains("generic rgb") {
            return ColorWorkflowPreset.webDaily.guideInfo(lang)
        }
        return ColorGuideInfo(
            id: name, title: name, gamutBadge: lang.t("Sistem / Özel ICC", "System / Custom ICC"),
            summary: lang.t("Bu profil macOS ColorSync sisteminde veya bağlı monitörün EDID verisinde kayıtlı özel bir RGB ekran profilidir.", "Custom or display-provided RGB profile registered in macOS ColorSync."),
            referenceTip: lang.t("Referans İpucu: Özel kalibrasyon cihazı (Spyder/Calibrite) ile ölçtüysen veya monitörün fabrika profiliyse güvenle kullanabilirsin.", "Reference Tip: Safe to use if measured with a colorimeter or supplied by your monitor manufacturer.")
        )
    }
}

struct ColorProfileGuidePopoverView: View {
    let display: DisplayInfo
    @ObservedObject var manager: DisplayAutomationManager
    @Binding var isPresented: Bool
    @State private var activeGuide: ColorGuideInfo?
    @State private var showAllProfiles = false

    private var liveDisplay: DisplayInfo {
        manager.displays.first(where: { $0.id == display.id }) ?? display
    }

    private var factoryProfile: ICCProfileInfo? {
        if let fp = ColorSyncBridge.shared.factoryICCProfile(for: display.id) {
            return fp
        }
        let lowerDisplay = display.name.lowercased()
        if let byName = manager.iccProfiles.first(where: { lowerDisplay.contains($0.name.lowercased()) || $0.name.lowercased().contains(lowerDisplay) }) {
            return byName
        }
        if display.isBuiltIn {
            return manager.iccProfiles.first(where: { $0.name.lowercased().contains("lcd") || $0.name.lowercased().contains("apple") })
        }
        return nil
    }

    private func normalized(_ text: String?) -> String {
        (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var activeProfileDisplayName: String {
        if let selected = manager.selectedColorTargets[display.id], selected.type != .none {
            return selected.displayName
        }
        if liveDisplay.supportsReferenceModes, let ref = liveDisplay.activeReferenceMode, !ref.isEmpty {
            return ref
        }
        if let icc = liveDisplay.activeICCProfileName, !icc.isEmpty {
            return icc
        }
        return manager.lang.t("Varsayılan", "Default")
    }

    private func isTargetActive(_ target: ColorTarget?) -> Bool {
        guard let t = target, t.type != .none else { return false }
        let targetNorm = normalized(t.displayName)

        if let selected = manager.selectedColorTargets[display.id], selected.type != .none {
            if selected.type == t.type {
                if !selected.value.isEmpty && selected.value == t.value {
                    return true
                }
                if normalized(selected.displayName) == targetNorm {
                    return true
                }
            }
            return false
        }

        switch t.type {
        case .referenceMode:
            return normalized(liveDisplay.activeReferenceMode) == targetNorm
        case .iccProfile:
            let activeNorm = normalized(liveDisplay.activeICCProfileName)
            guard !activeNorm.isEmpty else { return false }
            return activeNorm == targetNorm
        case .none:
            return false
        }
    }

    var body: some View {
        let lang = manager.lang
        let accent = manager.config.accentTheme.swiftUIColor
        let unlockedAppleRef: String? = liveDisplay.supportsReferenceModes
            ? (liveDisplay.availableReferenceModes.first(where: { $0.lowercased().contains("apple xdr") })
               ?? liveDisplay.availableReferenceModes.first(where: { $0.lowercased().contains("apple display") }))
            : nil
        let nativeName = unlockedAppleRef ?? factoryProfile?.name ?? display.name
        let nativeTarget: ColorTarget? = unlockedAppleRef.map { ColorTarget(type: .referenceMode, value: $0, displayName: $0) }
            ?? factoryProfile.map { ColorTarget(type: .iccProfile, value: $0.id, displayName: $0.name) }
        let isNativeActive = isTargetActive(nativeTarget)

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Başlık
                HStack(spacing: 6) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.t("Renk Profili & Referans", "Color Profile & Reference"))
                            .font(.system(size: 12.5, weight: .semibold))
                        HStack(spacing: 4) {
                            Circle()
                                .fill(accent)
                                .frame(width: 5.5, height: 5.5)
                            Text("\(lang.t("Aktif", "Active")): \(lang.localizeSystemName(activeProfileDisplayName))")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(accent)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Button {
                        let generalGuide = ColorGuideInfo(
                            id: "general",
                            title: lang.t("Hangi Profili Seçmeliyim?", "Which Profile Should I Pick?"),
                            gamutBadge: lang.t("Hızlı Rehber", "Quick Guide"),
                            summary: lang.t(
                                "Her monitörün kendi fabrika profili otomatik tanınır. Yaptığın işe göre yukarıdaki 6 hızlı moddan birini seçebilir veya '?' ile referans detayını okuyabilirsin.",
                                "Your connected monitor's native profile is auto-detected. Pick one of the 6 workflow cards or tap '?' for reference tips."
                            ),
                            referenceTip: lang.t(
                                "Kural: Video → Film & Video • UI → Tasarım • Baskı → Fotoğraf • Web → Web • Oyun → Oyun • Kod/Metin → Kod & Okuma.",
                                "Rule of thumb: Video → Film & Video • UI → Design • Print → Photo • Web → Web • Games → Gaming • Reading → Code & Reading."
                            )
                        )
                        activeGuide = (activeGuide?.id == generalGuide.id) ? nil : generalGuide
                    } label: {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 13))
                            .foregroundColor(activeGuide?.id == "general" ? accent : .secondary)
                    }
                    .buttonStyle(.plain)
                }

                // 1. Bağlı Monitörün Kendi Fabrika Profili (Her marka için evrensel)
                HStack(spacing: 8) {
                    Button {
                        if let target = nativeTarget {
                            manager.applyManualTarget(target, to: liveDisplay)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(isNativeActive ? accent : .primary.opacity(0.82))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(lang.t("Monitörün Kendi Profili", "Monitor's Native Profile"))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(isNativeActive ? accent : .primary)
                                Text(lang.localizeSystemName(nativeName))
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if isNativeActive {
                                HStack(spacing: 3) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 10.5))
                                    Text(lang.t("Aktif", "Active"))
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundColor(accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(accent.opacity(0.18)))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(nativeTarget == nil)

                    Button {
                        let info = ColorGuideInfo(
                            id: "native",
                            title: lang.t("Monitörün Kendi Profili (\(nativeName))", "Monitor Native Profile (\(nativeName))"),
                            gamutBadge: lang.t("Fabrika EDID • Otomatik", "Factory EDID • Auto"),
                            summary: lang.t(
                                "Bağlı olan monitörün (marka fark etmeksizin) macOS'a bildirdiği kendi fabrika renk kalibrasyonunu kullanır.",
                                "Uses the factory color calibration reported directly by whatever monitor is connected."
                            ),
                            referenceTip: lang.t(
                                "Referans İpucu: Monitörünü fabrika ayarlarında kullanıyorsan veya başka bir profilde renk sapması görürsen her zaman buna dönebilirsin.",
                                "Reference Tip: Return here anytime if you want your monitor's default factory look."
                            )
                        )
                        activeGuide = (activeGuide?.id == "native") ? nil : info
                    } label: {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 11.5))
                            .foregroundColor(activeGuide?.id == "native" ? accent : .secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isNativeActive ? accent.opacity(0.20) : Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isNativeActive ? accent : Color.white.opacity(0.12), lineWidth: isNativeActive ? 1.4 : 0.8)
                )

                // 2. 4 Hızlı İş Akışı Kartı (Konsept B — 2x2 Grid)
                let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(ColorWorkflowPreset.allCases) { preset in
                        let matched = preset.matchTarget(display: liveDisplay, iccProfiles: manager.iccProfiles)
                        let isSelected = isTargetActive(matched)
                        let guide = preset.guideInfo(lang)
                        let isGuideOpen = activeGuide?.id == guide.id

                        ZStack(alignment: .topTrailing) {
                            Button {
                                if let target = matched {
                                    manager.applyManualTarget(target, to: liveDisplay)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 5) {
                                        Image(systemName: preset.iconName)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(isSelected ? accent : .primary.opacity(0.85))
                                        if isSelected {
                                            HStack(spacing: 2.5) {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 9.5))
                                                Text(lang.t("Aktif", "Active"))
                                                    .font(.system(size: 8.5, weight: .bold))
                                            }
                                            .foregroundColor(accent)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(accent.opacity(0.20)))
                                        }
                                    }
                                    Text(preset.title(lang))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(isSelected ? accent : .primary)
                                        .lineLimit(1)
                                    Text(matched.map { lang.localizeSystemName($0.displayName) } ?? preset.shortSpec(lang))
                                        .font(.system(size: 9))
                                        .foregroundColor(isSelected ? .primary.opacity(0.85) : .secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(9)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(isSelected ? accent.opacity(0.22) : Color.primary.opacity(0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(isSelected ? accent : Color.white.opacity(0.12), lineWidth: isSelected ? 1.5 : 0.7)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(matched == nil)
                            .opacity(matched == nil ? 0.45 : 1.0)

                            Button {
                                activeGuide = isGuideOpen ? nil : guide
                            } label: {
                                Image(systemName: isGuideOpen ? "questionmark.circle.fill" : "questionmark.circle")
                                    .font(.system(size: 11))
                                    .foregroundColor(isGuideOpen ? accent : .secondary)
                                    .padding(6)
                            }
                            .buttonStyle(.plain)
                            .help(lang.t("Bu mod için referans rehberini göster", "Show reference guide for this mode"))
                        }
                    }
                }

                // 3. Canlı Referans Rehberi Kutusu (Konsept C)
                if let guide = activeGuide {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(guide.title)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            Text(guide.gamutBadge)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(accent.opacity(0.14)))
                        }
                        Text(guide.summary)
                            .font(.system(size: 10.5))
                            .foregroundColor(.primary.opacity(0.88))
                        Text(guide.referenceTip)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accent.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(accent.opacity(0.28), lineWidth: 0.75)
                    )
                }

                // 4. Kategorili Tüm Sistem Profilleri (Konsept A — Açılır Liste)
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showAllProfiles.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet.indent")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                        Text(lang.t("Tüm Sistem Profilleri (Kategorili)", "All System Profiles (Categorized)"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.primary.opacity(0.85))
                        Spacer()
                        Image(systemName: showAllProfiles ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)

                if showAllProfiles {
                    VStack(alignment: .leading, spacing: 8) {
                        if liveDisplay.supportsReferenceModes && !liveDisplay.availableReferenceModes.isEmpty {
                            Text(lang.t("Apple Referans Modları", "Apple Reference Modes"))
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(.secondary)
                                .padding(.top, 2)
                            ForEach(liveDisplay.availableReferenceModes, id: \.self) { refName in
                                let target = ColorTarget(type: .referenceMode, value: refName, displayName: refName)
                                let isCur = isTargetActive(target)
                                HStack(spacing: 6) {
                                    Button {
                                        manager.applyManualTarget(target, to: liveDisplay)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: isCur ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(isCur ? accent : .secondary.opacity(0.5))
                                            Text(lang.localizeSystemName(refName))
                                                .font(.system(size: 10.5, weight: isCur ? .semibold : .regular))
                                                .foregroundColor(isCur ? accent : .primary)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isCur ? accent.opacity(0.14) : Color.clear))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        let filteredProfiles = manager.iccProfiles.filter { $0.id != factoryProfile?.id }
                        ForEach(ColorProfileCategory.allCases) { cat in
                            let items = filteredProfiles.filter { ColorProfileCategory.classify(profileName: $0.name) == cat }
                            if !items.isEmpty {
                                Text(cat.title(lang))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(.secondary)
                                    .padding(.top, 3)
                                ForEach(items) { profile in
                                    let target = ColorTarget(type: .iccProfile, value: profile.id, displayName: profile.name)
                                    let isCur = isTargetActive(target)
                                    let guide = ColorProfileCategory.guideForProfile(name: profile.name, lang: lang)
                                    HStack(spacing: 6) {
                                        Button {
                                            manager.applyManualTarget(target, to: liveDisplay)
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: isCur ? "checkmark.circle.fill" : "circle")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundColor(isCur ? accent : .secondary.opacity(0.45))
                                                Text(lang.localizeSystemName(profile.name))
                                                    .font(.system(size: 10.5, weight: isCur ? .semibold : .regular))
                                                    .foregroundColor(isCur ? accent : .primary)
                                                    .lineLimit(1)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isCur ? accent.opacity(0.14) : Color.clear))
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            activeGuide = (activeGuide?.id == guide.id) ? nil : guide
                                        } label: {
                                            Image(systemName: "questionmark.circle")
                                                .font(.system(size: 10.5))
                                                .foregroundColor(activeGuide?.id == guide.id ? accent : .secondary.opacity(0.75))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
                }
            }
            .padding(12)
        }
        .frame(width: 344)
        .frame(height: showAllProfiles ? 640 : nil)
        .frame(maxHeight: showAllProfiles ? 640 : 500)
        .animation(.easeInOut(duration: 0.18), value: showAllProfiles)
    }
}

struct GlassDisplayCard: View {
    let display: DisplayInfo
    @ObservedObject var manager: DisplayAutomationManager
    @State private var showColorPickerPopover = false
    @State private var showFineWhiteControls = false

    private var mode: BrightnessControlMode {
        manager.controlModes[display.id] ?? (display.isBuiltIn ? .appleNative : .softwareGamma)
    }

    private var isBrightnessLocked: Bool {
        manager.brightnessLockedDisplays.contains(display.id)
    }

    private var isGammaProtected: Bool {
        manager.isSoftwareGammaBlocked(for: display)
    }

    private var currentReferenceLabel: String {
        if let selected = manager.selectedColorTargets[display.id], selected.type != .none {
            return selected.displayName
        }
        if display.supportsReferenceModes {
            if let ref = display.activeReferenceMode, !ref.isEmpty {
                return ref
            }
            return manager.lang.t("Referans", "Reference")
        }
        if let icc = display.activeICCProfileName, !icc.isEmpty {
            return icc
        }
        return manager.lang.t("Varsayılan", "Default")
    }

    private var hasExplicitColorSelection: Bool {
        if let selected = manager.selectedColorTargets[display.id], selected.type != .none {
            return true
        }
        if display.supportsReferenceModes {
            return !(display.activeReferenceMode ?? "").isEmpty
        }
        return !(display.activeICCProfileName ?? "").isEmpty
    }

    private var subtitleTag: String {
        let lang = manager.lang
        let base = display.isBuiltIn ? lang.t("Dahili", "Built-in") : (mode == .ddcHardware ? "DDC" : lang.t("Harici", "External"))
        return display.isHiDPI ? "\(base) • HiDPI" : base
    }

    var body: some View {
        let lang = manager.lang
        let accent = manager.config.accentTheme.swiftUIColor
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(lang.localizeSystemName(display.name))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary.opacity(0.92))
                        .lineLimit(1)
                    Text(subtitleTag)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.secondary)
                }

                Spacer()

                if manager.config.menuPrefs.showReferenceModePicker {
                    Button {
                        showColorPickerPopover.toggle()
                    } label: {
                        HStack(spacing: 4.5) {
                            Circle()
                                .fill(hasExplicitColorSelection ? accent : Color.secondary.opacity(0.5))
                                .frame(width: 5.5, height: 5.5)
                            Text(lang.localizeSystemName(currentReferenceLabel))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.primary.opacity(0.92))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(hasExplicitColorSelection ? accent.opacity(0.14) : Color.primary.opacity(0.08)))
                        .overlay(Capsule().strokeBorder(hasExplicitColorSelection ? accent.opacity(0.45) : Color.white.opacity(0.16), lineWidth: 0.75))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: 168, alignment: .trailing)
                    .help(manager.lang.t("Renk profili ve referans rehberini aç", "Open color profile & reference guide"))
                    .popover(isPresented: $showColorPickerPopover, arrowEdge: .trailing) {
                        ColorProfileGuidePopoverView(
                            display: display,
                            manager: manager,
                            isPresented: $showColorPickerPopover
                        )
                    }
                }
            }

            if manager.config.menuPrefs.showBrightnessSlider {
                GlassSlimSlider(
                    value: Binding(
                        get: { manager.brightnessValues[display.id] ?? 0.75 },
                        set: { manager.brightnessValues[display.id] = $0 }
                    ),
                    iconName: "sun.max",
                    showPercentage: true,
                    isDisabled: isGammaProtected,
                    disabledHint: lang.t("Renk koruması aktif (DDC/CI gerekli).", "Color protection is active (DDC/CI required).")
                ) { newVal in
                    manager.setBrightness(newVal, for: display)
                }
                if isBrightnessLocked && display.isBuiltIn {
                    HStack(spacing: 6) {
                        Text(lang.t(
                            "Referans modu F1/F2 tuşlarını kilitledi (yazılım kısma aktif).",
                            "Reference mode locked F1/F2 keys (software dimming active)."
                        ))
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                        Spacer()
                        if let unlockedRef = display.availableReferenceModes.first(where: { $0.lowercased().contains("apple xdr") })
                            ?? display.availableReferenceModes.first(where: { $0.lowercased().contains("apple display") }) {
                            Button(lang.t("Kilidi Aç", "Unlock")) {
                                let target = ColorTarget(type: .referenceMode, value: unlockedRef, displayName: unlockedRef)
                                manager.applyManualTarget(target, to: display)
                            }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(accent.opacity(0.16)))
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 30)
                }
            }

            if manager.config.menuPrefs.showContrastSlider && !display.isBuiltIn && mode == .ddcHardware {
                GlassSlimSlider(
                    value: Binding(
                        get: { manager.contrastValues[display.id] ?? 0.5 },
                        set: { manager.contrastValues[display.id] = $0 }
                    ),
                    iconName: "circle.lefthalf.filled",
                    showPercentage: true
                ) { newVal in
                    manager.setContrast(newVal, for: display)
                }
            }

            // Yenileme Hızı (Hz / FPS) & Ekran Döndürme (0° / 90° / 180° / 270°)
            HStack(spacing: 6) {
                if display.availableRefreshRates.count > 1 {
                    Menu {
                        Text(lang.t("Yenileme Hızı (Hz / FPS)", "Refresh Rate (Hz / FPS)"))
                        Divider()
                        ForEach(display.availableRefreshRates, id: \.self) { hz in
                            Button {
                                manager.setRefreshRate(hz, for: display)
                            } label: {
                                if hz == display.refreshRateHz {
                                    Label("\(hz) Hz (\(hz) FPS)", systemImage: "checkmark")
                                } else {
                                    Text("\(hz) Hz (\(hz) FPS)")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "speedometer")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(accent)
                            Text("\(display.refreshRateHz) Hz")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundColor(.primary.opacity(0.9))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 7.5))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.65))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(lang.t("Yenileme hızını (Hz / FPS) değiştir", "Change refresh rate (Hz / FPS)"))
                } else if display.refreshRateHz > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "speedometer")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.secondary)
                        Text("\(display.refreshRateHz) Hz")
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.05)))
                    .help(lang.t("Mevcut yenileme hızı (Hz / FPS)", "Current refresh rate (Hz / FPS)"))
                }

                if display.canRotate {
                    Menu {
                        Text(lang.t("Ekran Döndürme", "Display Rotation"))
                        Divider()
                        ForEach([0, 90, 180, 270], id: \.self) { deg in
                            Button {
                                manager.setRotation(deg, for: display)
                            } label: {
                                let labelText: String = {
                                    switch deg {
                                    case 0: return lang.t("0° — Standart", "0° — Standard")
                                    case 90: return lang.t("90° — Dikey", "90° — Portrait")
                                    case 180: return lang.t("180° — Ters", "180° — Flipped")
                                    default: return lang.t("270° — Dikey (Ters)", "270° — Portrait (Flipped)")
                                    }
                                }()
                                if deg == display.rotationDegrees {
                                    Label(labelText, systemImage: "checkmark")
                                } else {
                                    Text(labelText)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "rotate.right")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(display.rotationDegrees == 0 ? .secondary : accent)
                            Text("\(display.rotationDegrees)°")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundColor(display.rotationDegrees == 0 ? .primary.opacity(0.88) : accent)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 7.5))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(display.rotationDegrees == 0 ? Color.primary.opacity(0.07) : accent.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(display.rotationDegrees == 0 ? Color.white.opacity(0.15) : accent.opacity(0.42), lineWidth: 0.65))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(lang.t("Ekranı döndür (0° / 90° / 180° / 270°)", "Rotate display (0° / 90° / 180° / 270°)"))
                }

                if manager.displays.count > 1,
                   let anchor = manager.displays.first(where: { $0.id != display.id }) {
                    Menu {
                        Text(lang.t("Ekran Yerleşimi", "Display Arrangement"))
                        Divider()
                        ForEach(DisplayArrangementSide.allCases) { side in
                            Button {
                                manager.arrangeDisplay(display, relativeTo: anchor, side: side)
                            } label: {
                                Label(
                                    lang.t("\(side.label(lang)) Tarafa Al", "Place on \(side.label(lang))"),
                                    systemImage: side.iconName
                                )
                            }
                        }
                        Divider()
                        if !display.isMain {
                            Button {
                                manager.setMainDisplay(display)
                            } label: {
                                Label(lang.t("Ana Ekran Yap", "Set as Main Display"), systemImage: "star.fill")
                            }
                        }
                        Button {
                            manager.toggleMirroring(target: display, source: anchor)
                        } label: {
                            Label(
                                display.isMirrored
                                    ? lang.t("Genişletilmiş Moda Geç", "Switch to Extended")
                                    : lang.t("Ekranları Yansıt", "Mirror Displays"),
                                systemImage: display.isMirrored ? "rectangle.split.2x1" : "rectangle.on.rectangle"
                            )
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "rectangle.split.2x1")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(display.isMain ? accent : .secondary)
                            Text(lang.t("Yerleşim", "Arrange"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.primary.opacity(0.88))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 7.5))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.65))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(lang.t("Monitörün konumunu, ana ekranı veya yansıtmayı değiştir", "Change monitor position, main display, or mirroring"))
                }

                Spacer()
            }

            // Ekran bazlı Beyaz Kısma (Yüksek Eşikli Highlight Roll-Off + Modlar)
            VStack(alignment: .leading, spacing: 6) {
                let profile = manager.whiteDimmingProfile(for: display)
                let wdStatus = manager.whiteDimmingStatuses[display.id] ?? .off
                let isEffectivelyPaused = profile.enabled && manager.isWhiteDimmingTemporarilyPaused
                HStack(spacing: 6) {
                    Image(systemName: "sun.haze")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(profile.enabled ? (isEffectivelyPaused ? .orange : .accentColor) : .secondary)
                        .frame(width: 20, height: 18)

                    Text(lang.t("Beyaz Kısma", "White Dimming"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.primary.opacity(0.86))

                    Spacer()

                    if manager.canUndoWhiteDimming(for: display) {
                        Button {
                            manager.undoWhiteDimming(for: display)
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(.primary.opacity(0.82))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .help(lang.t("Önceki beyaz yumuşatma ayarına tek tuşla geri dön", "Revert to the previous white softening setting"))
                        .accessibilityLabel(lang.t("Beyaz yumuşatmayı geri al", "Undo white softening"))
                    }

                    if profile.enabled {
                        Menu {
                            ForEach(WhiteDimmingPreset.allCases) { preset in
                                Button {
                                    var updated = profile
                                    updated.preset = preset
                                    if preset != .custom {
                                        updated.threshold = preset.defaultThreshold
                                        updated.warmth = preset.defaultWarmth
                                        updated.strength = preset.defaultStrength
                                        updated.overallDim = preset.defaultOverallDim
                                        updated.clarity = preset.defaultClarity
                                    }
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                } label: {
                                    if preset == profile.preset {
                                        Label(preset.label(lang), systemImage: "checkmark")
                                    } else {
                                        Text(preset.label(lang))
                                    }
                                }
                            }
                        } label: {
                            Text(profile.preset.label(lang))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.primary.opacity(0.86))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .accessibilityLabel(lang.t("Beyaz yumuşatma ön ayarı", "White softening preset"))
                    }

                    Button {
                        var updated = profile
                        updated.enabled.toggle()
                        manager.updateWhiteDimmingProfile(updated, for: display)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(profile.enabled ? (wdStatus.warningMessage(lang) != nil ? Color.orange : (isEffectivelyPaused ? Color.orange : Color.accentColor)) : Color.secondary.opacity(0.4))
                                .frame(width: 5.5, height: 5.5)
                            Text(profile.enabled
                                 ? (isEffectivelyPaused ? lang.t("Duraklatıldı", "Paused") : lang.t("Açık", "On"))
                                 : lang.t("Kapalı", "Off"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(profile.enabled ? .primary : .secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(profile.enabled ? 0.13 : 0.06)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(profile.enabled ? 0.24 : 0.12), lineWidth: 0.65))
                    }
                    .buttonStyle(.plain)
                    .help(lang.t("Koyu alanlara ve metin netliğine dokunmadan sadece parlak beyazları yumuşatır", "Softens bright whites without affecting dark areas or text clarity"))
                    .accessibilityLabel(lang.t("Beyaz yumuşatmayı aç veya kapat", "Toggle white softening"))
                }

                if let warn = wdStatus.warningMessage(lang), profile.enabled {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(.orange)
                        Text(warn)
                            .font(.system(size: 9.5))
                            .foregroundColor(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.orange.opacity(0.12)))
                }

                if profile.enabled {
                    HStack(spacing: 5) {
                        Button {
                            var updated = profile
                            updated.strength = max(0.0, ((profile.strength - 0.05) * 100).rounded() / 100)
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(lang.t("Beyaz yumuşatmayı %5 azalt", "Decrease white softening by 5%"))

                        GlassSlimSlider(
                            value: Binding(
                                get: { profile.strength },
                                set: {
                                    var updated = profile
                                    updated.strength = $0
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "drop.halffull",
                            showPercentage: true,
                            tintColor: .white.opacity(0.9)
                        ) { newStrength in
                            var updated = profile
                            updated.strength = newStrength
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help(lang.t("Beyaz kısma şiddeti (yalnızca parlak beyazları yumuşatır)", "White softening strength (selectively softens bright whites)"))
                        .accessibilityLabel(lang.t("Beyaz yumuşatma şiddeti", "White softening strength"))

                        Button {
                            var updated = profile
                            updated.strength = min(1.0, ((profile.strength + 0.05) * 100).rounded() / 100)
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(lang.t("Beyaz yumuşatmayı %5 artır", "Increase white softening by 5%"))

                        Button {
                            showFineWhiteControls.toggle()
                        } label: {
                            Image(systemName: (showFineWhiteControls || profile.preset == .custom) ? "slider.horizontal.3" : "slider.horizontal.3")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor((showFineWhiteControls || profile.preset == .custom) ? .accentColor : .secondary)
                                .frame(width: 20, height: 18)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity((showFineWhiteControls || profile.preset == .custom) ? 0.14 : 0.06)))
                        }
                        .buttonStyle(.plain)
                        .help(lang.t("Genel karartma, netlik, eşik ve sıcaklık ince ayarlarını göster/gizle", "Show or hide overall dimming, clarity, threshold, and warmth controls"))
                        .accessibilityLabel(lang.t("İnce beyaz yumuşatma ayarları", "Fine white softening controls"))
                    }

                    if showFineWhiteControls || profile.preset == .custom {
                        let normDim = max(0, min(1, profile.overallDim / 0.50))
                        GlassSlimSlider(
                            value: Binding(
                                get: { normDim },
                                set: {
                                    var updated = profile
                                    updated.preset = .custom
                                    updated.overallDim = $0 * 0.50
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "moon.fill",
                            showPercentage: false,
                            valueLabel: "-\(Int((profile.overallDim * 100).rounded()))%",
                            tintColor: .indigo.opacity(0.85)
                        ) { newNorm in
                            var updated = profile
                            updated.preset = .custom
                            updated.overallDim = newNorm * 0.50
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help(lang.t("Genel Karartma (beyaz yumuşatmadan bağımsız): Ekranın genel parlaklığını ek %50'ye kadar azaltır", "Overall Dimming (separate from white roll-off): Reduces overall luminance by up to 50%"))
                        .accessibilityLabel(lang.t("Genel karartma", "Overall dimming"))

                        GlassSlimSlider(
                            value: Binding(
                                get: { profile.clarity },
                                set: {
                                    var updated = profile
                                    updated.preset = .custom
                                    updated.clarity = $0
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "sparkles",
                            showPercentage: false,
                            valueLabel: "\(lang.t("N", "C")):\(Int((profile.clarity * 100).rounded()))%",
                            tintColor: .green.opacity(0.85)
                        ) { newClarity in
                            var updated = profile
                            updated.preset = .custom
                            updated.clarity = newClarity
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help(lang.t("Netlik: Koyu metin, açık gri ayrıntı ve gölge ayrımını korur", "Clarity: Preserves dark text, light-gray detail, and shadow separation"))
                        .accessibilityLabel(lang.t("Metin ve ayrıntı netliği", "Text and detail clarity"))

                        let minT = 0.45
                        let maxT = 0.90
                        let normT = max(0, min(1, (profile.threshold - minT) / (maxT - minT)))
                        GlassSlimSlider(
                            value: Binding(
                                get: { normT },
                                set: {
                                    var updated = profile
                                    updated.preset = .custom
                                    updated.threshold = minT + $0 * (maxT - minT)
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "scope",
                            showPercentage: false,
                            valueLabel: "\(lang.t("E", "T")):\(Int((profile.threshold * 100).rounded()))%",
                            tintColor: .cyan.opacity(0.85)
                        ) { newNorm in
                            var updated = profile
                            updated.preset = .custom
                            updated.threshold = minT + newNorm * (maxT - minT)
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help(lang.t("Eşik: Hangi parlaklık seviyesinden itibaren beyaz kısılacağını belirler", "Threshold: Sets the luminance level where white roll-off begins"))
                        .accessibilityLabel(lang.t("Beyaz yumuşatma eşiği", "White roll-off threshold"))

                        let normW = max(0, min(1, (profile.warmth + 1.0) / 2.0))
                        let warmthText = profile.warmth > 0.12 ? lang.t("Sıcak", "Warm") : (profile.warmth < -0.12 ? lang.t("Serin", "Cool") : lang.t("Nötr", "Neutral"))
                        GlassSlimSlider(
                            value: Binding(
                                get: { normW },
                                set: {
                                    var updated = profile
                                    updated.preset = .custom
                                    let raw = ($0 * 2.0) - 1.0
                                    updated.warmth = abs(raw) < 0.08 ? 0.0 : raw
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "thermometer.medium",
                            showPercentage: false,
                            valueLabel: warmthText,
                            tintColor: profile.warmth > 0.12 ? .orange.opacity(0.85) : (profile.warmth < -0.12 ? .blue.opacity(0.85) : .white.opacity(0.85))
                        ) { newNorm in
                            var updated = profile
                            updated.preset = .custom
                            let raw = (newNorm * 2.0) - 1.0
                            updated.warmth = abs(raw) < 0.08 ? 0.0 : raw
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help(lang.t("Sıcaklık (beyaz yumuşatmadan bağımsız): Yalnızca parlak tonları serin, nötr veya sıcak kağıt tonuna dengeler", "Warmth (separate from white roll-off): Shifts bright tones toward cool, neutral, or warm paper tone"))
                        .accessibilityLabel(lang.t("Beyaz sıcaklık tonu", "White warmth tone"))
                    }
                }
            }
            .padding(.top, 2)
        }
        .padding(12)
        .glassCard(cornerRadius: 16)
    }
}

struct GlassAudioCard: View {
    @ObservedObject var manager: DisplayAutomationManager

    private var activeAudioName: String {
        if let raw = manager.audioDevices.first(where: { $0.id == manager.activeAudioDeviceID })?.name {
            return manager.lang.localizeSystemName(raw)
        }
        return manager.lang.t("Ses Çıkışı", "Audio Output")
    }

    private var volumeIconName: String {
        if manager.isMuted || manager.masterVolume < 0.01 {
            return "speaker.slash"
        } else if manager.masterVolume < 0.35 {
            return "speaker.wave.1"
        } else if manager.masterVolume < 0.7 {
            return "speaker.wave.2"
        }
        return "speaker.wave.3"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(manager.lang.t("Ses", "Sound"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.92))

                Spacer()

                if manager.config.menuPrefs.showAudioChannelPicker {
                    Menu {
                        ForEach(manager.audioDevices) { device in
                            Button {
                                manager.selectAudioDevice(device)
                            } label: {
                                let devLabel = manager.lang.localizeSystemName(device.name)
                                if device.id == manager.activeAudioDeviceID {
                                    Label(devLabel, systemImage: "checkmark")
                                } else {
                                    Text(devLabel)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "waveform")
                                .font(.system(size: 9, weight: .medium))
                            Text(activeAudioName)
                                .font(.system(size: 10, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65))
                    }
                    .menuStyle(.borderlessButton)
                    .frame(maxWidth: 205, alignment: .trailing)
                }
            }

            if manager.config.menuPrefs.showVolumeSlider {
                GlassSlimSlider(
                    value: Binding(
                        get: { manager.isMuted ? 0 : manager.masterVolume },
                        set: { newVal in
                            if manager.isMuted && newVal <= 0.0005 { return }
                            manager.masterVolume = newVal
                        }
                    ),
                    iconName: volumeIconName,
                    showPercentage: true,
                    onIconTap: {
                        manager.toggleMute()
                    }
                ) { newVal in
                    if manager.isMuted && newVal <= 0.0005 { return }
                    manager.setMasterVolume(newVal, userInitiated: true)
                }
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 16)
    }
}

// MARK: - 5-Tab Minimalist Glass Preferences Window

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "Genel"
    case eyeHealth = "Göz Sağlığı İçin Uygun"
    case rules = "Kurallar"
    case menu = "Menü"
    case displays = "Ekranlar"
    case feedback = "Çökme & Destek"
    case about = "Hakkında"

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .general: return lang.t("Genel", "General")
        case .eyeHealth: return lang.t("Göz Sağlığı", "Eye Comfort")
        case .rules: return lang.t("Kurallar", "Rules")
        case .menu: return lang.t("Menü & Çentik", "Menu & Notch")
        case .displays: return lang.t("Ekranlar", "Displays")
        case .feedback: return lang.t("Çökme & Destek", "Support")
        case .about: return lang.t("Hakkında", "About")
        }
    }

    var iconName: String {
        switch self {
        case .general: return "switch.2"
        case .eyeHealth: return "eye"
        case .rules: return "sparkles"
        case .menu: return "menubar.rectangle"
        case .displays: return "display.2"
        case .feedback: return "ladybug"
        case .about: return "info.circle"
        }
    }
}

struct PreferencesWindowView: View {
    @ObservedObject var manager: DisplayAutomationManager
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        let lang = manager.lang
        let accent = manager.config.accentTheme.swiftUIColor
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach(SettingsTab.allCases) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.iconName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(selectedTab == tab ? accent : .secondary)
                            Text(tab.title(lang))
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7.5)
                        .foregroundColor(selectedTab == tab ? .primary : .secondary)
                        .background(
                            Capsule()
                                .fill(selectedTab == tab ? accent.opacity(0.16) : Color.clear)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(selectedTab == tab ? accent.opacity(0.38) : Color.clear, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)

            Divider()

            Group {
                switch selectedTab {
                case .general:
                    GeneralSettingsTab(manager: manager)
                case .eyeHealth:
                    EyeHealthSettingsTab(manager: manager)
                case .rules:
                    RulesSettingsTab(manager: manager)
                case .menu:
                    MenuSettingsTab(manager: manager)
                case .displays:
                    DisplaysSettingsTab(manager: manager)
                case .feedback:
                    CrashFeedbackSettingsTab()
                case .about:
                    AboutSettingsTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .tint(accent)
        .preferredColorScheme(manager.config.appearanceMode.swiftUIColorScheme)
    }
}

// MARK: - Tab: Göz Sağlığı İçin Uygun

struct EyeHealthSettingsTab: View {
    @ObservedObject var manager: DisplayAutomationManager

    var body: some View {
        let lang = manager.lang
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Tek Tıkla Önerilen Göz Sağlığı Modu
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "eye.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(.green.opacity(0.88))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(lang.t("Göz Sağlığı İçin Uygun Mod", "Eye Comfort Mode"))
                                    .font(.headline)
                                if manager.isWhiteDimmingTemporarilyPaused, let appName = manager.pausedAppName {
                                    Text(lang.t("\(appName) aktif — duraklatıldı", "\(appName) active — paused"))
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.20))
                                        .foregroundColor(.orange)
                                        .clipShape(Capsule())
                                }
                            }
                            Text(lang.t(
                                "Parlak beyazları güçlü şekilde aşağı çekerken metin ve kenar netliğini S-eğrisiyle artırır. After Effects ve Premiere Pro dışında tüm uygulamalarda geçerlidir.",
                                "Pulls down bright whites strongly while enhancing text and edge clarity via an S-curve. Active in all apps except After Effects and Premiere Pro."
                            ))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack(spacing: 10) {
                        Button(lang.t("Göz Sağlığı Modu Uygula", "Apply Eye Comfort")) {
                            manager.applyEyeHealthPresetToAll(.eyeHealth)
                        }
                        .buttonStyle(.borderedProminent)

                        Button(lang.t("Gece / Okuma (Daha Koyu)", "Night / Reading (Darker)")) {
                            manager.applyEyeHealthPresetToAll(.nightReading)
                        }

                        Button(lang.t("Kapat", "Turn Off")) {
                            manager.disableWhiteDimmingAll()
                        }
                        Spacer()
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 14)

                // Ekran Bazlı İnce Ayar
                VStack(alignment: .leading, spacing: 10) {
                    Text(lang.t("Ekran Bazlı Göz Konforu & Netlik", "Per-Display Eye Comfort & Clarity"))
                        .font(.headline)

                    ForEach(manager.displays) { display in
                        let profile = manager.whiteDimmingProfile(for: display)
                        let resolved = profile.resolvedParams()
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(lang.localizeSystemName(display.name))
                                        .font(.subheadline.bold())
                                    Text(display.isBuiltIn ? lang.t("Dahili Ekran", "Built-in Display") : lang.t("Harici Monitör", "External Monitor"))
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Picker("", selection: Binding(
                                    get: { profile.preset },
                                    set: { nextPreset in
                                        var updated = profile
                                        updated.preset = nextPreset
                                        if nextPreset != .custom {
                                            updated.threshold = nextPreset.defaultThreshold
                                            updated.warmth = nextPreset.defaultWarmth
                                            updated.strength = nextPreset.defaultStrength
                                            updated.overallDim = nextPreset.defaultOverallDim
                                            updated.clarity = nextPreset.defaultClarity
                                        }
                                        manager.updateWhiteDimmingProfile(updated, for: display)
                                    }
                                )) {
                                    ForEach(WhiteDimmingPreset.allCases) { p in
                                        Text(p.label(lang)).tag(p)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 145)
                                .disabled(!profile.enabled)

                                Toggle("", isOn: Binding(
                                    get: { profile.enabled },
                                    set: {
                                        var updated = profile
                                        updated.enabled = $0
                                        manager.updateWhiteDimmingProfile(updated, for: display)
                                    }
                                ))
                                .labelsHidden()
                            }

                            if profile.enabled {
                                HStack(spacing: 10) {
                                    Text(lang.t("Beyaz Kısma", "White Dimming"))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .frame(width: 102, alignment: .leading)
                                    Slider(value: Binding(
                                        get: { profile.strength },
                                        set: {
                                            var updated = profile
                                            updated.strength = $0
                                            manager.updateWhiteDimmingProfile(updated, for: display)
                                        }
                                    ), in: 0.0...1.0)
                                    Text("\(Int((profile.strength * 100).rounded()))%")
                                        .font(.caption.monospacedDigit())
                                        .frame(width: 44, alignment: .trailing)
                                }

                                HStack(spacing: 10) {
                                    Text(lang.t("Parlaklık Düşüşü", "Overall Dimming"))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .frame(width: 102, alignment: .leading)
                                    Slider(value: Binding(
                                        get: { Double(resolved.overallDim) },
                                        set: {
                                            var updated = profile
                                            updated.preset = .custom
                                            updated.overallDim = $0
                                            manager.updateWhiteDimmingProfile(updated, for: display)
                                        }
                                    ), in: 0.0...0.50)
                                    Text("-\(Int((Double(resolved.overallDim) * 100).rounded()))%")
                                        .font(.caption.monospacedDigit())
                                        .frame(width: 44, alignment: .trailing)
                                }

                                HStack(spacing: 10) {
                                    Text(lang.t("Netlik (Keskinlik)", "Clarity (Crispness)"))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .frame(width: 102, alignment: .leading)
                                    Slider(value: Binding(
                                        get: { Double(resolved.clarity) },
                                        set: {
                                            var updated = profile
                                            updated.preset = .custom
                                            updated.clarity = $0
                                            manager.updateWhiteDimmingProfile(updated, for: display)
                                        }
                                    ), in: 0.0...1.0)
                                    Text("+\(Int((Double(resolved.clarity) * 100).rounded()))%")
                                        .font(.caption.monospacedDigit())
                                        .frame(width: 44, alignment: .trailing)
                                }

                                HStack(spacing: 10) {
                                    Text(lang.t("Kısma Eşiği", "Roll-off Threshold"))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .frame(width: 102, alignment: .leading)
                                    Slider(value: Binding(
                                        get: { Double(resolved.threshold) },
                                        set: {
                                            var updated = profile
                                            updated.preset = .custom
                                            updated.threshold = $0
                                            manager.updateWhiteDimmingProfile(updated, for: display)
                                        }
                                    ), in: 0.45...0.90)
                                    Text("\(Int((Double(resolved.threshold) * 100).rounded()))%")
                                        .font(.caption.monospacedDigit())
                                        .frame(width: 44, alignment: .trailing)
                                }

                                HStack(spacing: 10) {
                                    Text(lang.t("Beyaz Tonu", "White Tone"))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .frame(width: 102, alignment: .leading)
                                    Slider(value: Binding(
                                        get: { Double(resolved.warmth) },
                                        set: {
                                            var updated = profile
                                            updated.preset = .custom
                                            updated.warmth = abs($0) < 0.06 ? 0.0 : $0
                                            manager.updateWhiteDimmingProfile(updated, for: display)
                                        }
                                    ), in: -1.0...1.0)
                                    let w = Double(resolved.warmth)
                                    Text(w > 0.12 ? lang.t("Sıcak", "Warm") : (w < -0.12 ? lang.t("Serin", "Cool") : lang.t("Nötr", "Neutral")))
                                        .font(.caption)
                                        .frame(width: 44, alignment: .trailing)
                                }
                            }
                        }
                        .padding(12)
                        .glassCard(cornerRadius: 12)
                    }
                }

                // Akıllı İstisnalar & 20-20-20 Dinlendirme
                VStack(alignment: .leading, spacing: 10) {
                    Text(lang.t("Akıllı İstisnalar & Göz Dinlendirme", "Smart Exceptions & Eye Rest"))
                        .font(.headline)

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(lang.t("Kurgu ve tasarım uygulamalarında orijinal renkleri koru (Premiere, AE, Photoshop, Resolve, FCP, Blender, Figma)", "Preserve original colors in creative apps (Premiere, AE, Photoshop, Resolve, FCP, Blender, Figma)"), isOn: Binding(
                            get: { manager.config.pauseWhiteDimmingInCreativeApps },
                            set: {
                                manager.config.pauseWhiteDimmingInCreativeApps = $0
                                manager.saveConfig()
                                manager.updateWhiteDimmingSuspension()
                            }
                        ))

                        Divider()

                        HStack {
                            Toggle(lang.t("20-20-20 Göz Dinlendirme Hatırlatıcısı (her 20 dk'da 20 sn uzağa bak)", "20-20-20 Eye Rest Reminder (look 20 ft away for 20s every 20 min)"), isOn: Binding(
                                get: { manager.config.eyeRestReminderEnabled },
                                set: {
                                    manager.config.eyeRestReminderEnabled = $0
                                    manager.saveConfig()
                                    manager.updateEyeRestTimer()
                                }
                            ))
                            Spacer()
                            Button(lang.t("Test Et", "Test")) {
                                OSDHUDController.shared.showEyeRestReminder()
                            }
                        }
                    }
                    .padding(12)
                    .glassCard(cornerRadius: 12)
                }

                // Stüdyo & Kurgu Araçları (Kurgu Modu, Pil/Sıcaklık, Render Göstergesi)
                StudioToolsSettingsCard(manager: manager, hubState: NotchHubController.shared.state)
            }
            .padding(18)
        }
    }
}

struct StudioToolsSettingsCard: View {
    @ObservedObject var manager: DisplayAutomationManager
    @ObservedObject var hubState: NotchHubState

    var body: some View {
        let lang = manager.lang
        VStack(alignment: .leading, spacing: 10) {
            Text(lang.t("Stüdyo & Kurgu Araçları", "Studio & Editing Tools"))
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                Toggle(lang.t("Kurgu Modu (Orijinal renkleri koru — beyaz yumuşatma, Night Shift ve mola uyarılarını duraklat)", "Studio Mode (Preserve original colors — pause white softening, Night Shift & eye-rest alerts)"), isOn: Binding(
                    get: { manager.config.editingModeEnabled },
                    set: { manager.toggleEditingMode($0) }
                ))
                .accessibilityLabel(lang.t("Kurgu Modu", "Studio Mode"))

                Divider()

                HStack {
                    Toggle(lang.t("Pil & Sıcaklık Uyarısı (düşük pil ve yüksek ısınma bildirimi)", "Battery & Thermal Alerts (low battery and high thermal notifications)"), isOn: Binding(
                        get: { manager.config.batteryThermalAlertsEnabled },
                        set: {
                            manager.config.batteryThermalAlertsEnabled = $0
                            manager.saveConfig()
                        }
                    ))
                    Spacer()
                    Stepper(
                        value: Binding(
                            get: { manager.config.lowBatteryThreshold },
                            set: {
                                manager.config.lowBatteryThreshold = $0
                                manager.saveConfig()
                            }
                        ),
                        in: 10...35,
                        step: 5
                    ) {
                        Text(lang.t("Eşik: %\(manager.config.lowBatteryThreshold)", "Threshold: \(manager.config.lowBatteryThreshold)%"))
                            .font(.caption.monospacedDigit())
                    }
                    .fixedSize()
                    .disabled(!manager.config.batteryThermalAlertsEnabled)
                }

                HStack(spacing: 12) {
                    if let pct = hubState.batteryPercent {
                        Label(
                            lang.t("Pil: %\(pct)\(hubState.isCharging ? " (Şarjda)" : "")", "Battery: \(pct)%\(hubState.isCharging ? " (Charging)" : "")"),
                            systemImage: hubState.isCharging ? "battery.100.bolt" : (hubState.lowBatteryWarningActive ? "battery.25" : "battery.75")
                        )
                        .font(.caption)
                        .foregroundColor(hubState.lowBatteryWarningActive ? .red : .secondary)
                    } else {
                        Label(lang.t("Masaüstü güç (pil yok)", "Desktop power (no battery)"), systemImage: "powerplug")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Label(
                        lang.t("Sıcaklık: \(hubState.thermalStatusText(lang))", "Thermal: \(hubState.thermalStatusText(lang))"),
                        systemImage: hubState.isThermalWarningActive ? "thermometer.high" : "thermometer.medium"
                    )
                    .font(.caption)
                    .foregroundColor(hubState.isThermalWarningActive ? .orange : .secondary)
                }

                Divider()

                Toggle(lang.t("Render / Yoğun İşlem Göstergesi (gerçek ilerleme varsa %, yoksa dürüst işlem durumu)", "Render / Heavy Task Indicator (real % if available, otherwise honest process status)"), isOn: Binding(
                    get: { manager.config.renderIndicatorEnabled },
                    set: {
                        manager.config.renderIndicatorEnabled = $0
                        manager.saveConfig()
                    }
                ))

                Label(hubState.renderStatus.detailLabel(lang), systemImage: hubState.renderStatus.isActive ? "cpu.fill" : "cpu")
                    .font(.caption)
                    .foregroundColor(hubState.renderStatus.isActive ? .cyan : .secondary)
            }
            .padding(12)
            .glassCard(cornerRadius: 12)
        }
    }
}

// MARK: - Tab 1: Genel

struct GeneralSettingsTab: View {
    @ObservedObject var manager: DisplayAutomationManager

    private var builtInDisplay: DisplayInfo? {
        manager.displays.first(where: { $0.isBuiltIn })
    }

    var body: some View {
        let lang = manager.lang
        Form {
            Section(lang.t("Görünüm, Renk Teması & Dil", "Appearance, Color Theme & Language")) {
                HStack {
                    Text(lang.t("Uygulama Dili", "App Language"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.language },
                        set: {
                            manager.config.language = $0
                            manager.saveConfig()
                        }
                    )) {
                        ForEach(AppLanguage.allCases) { option in
                            Text("\(option.shortLabel) — \(option.displayName)").tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 250)
                }

                HStack {
                    Text(lang.t("Görünüm Modu", "Appearance Mode"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.appearanceMode },
                        set: {
                            manager.config.appearanceMode = $0
                            manager.saveConfig()
                            manager.applyAppearanceMode()
                        }
                    )) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.label(lang)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 250)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(lang.t("Renk Teması", "Color Theme"))
                        Spacer()
                        Text(manager.config.accentTheme.label(lang))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(manager.config.accentTheme.swiftUIColor)
                    }
                    HStack(spacing: 10) {
                        ForEach(AppAccentTheme.allCases) { theme in
                            let isSelected = manager.config.accentTheme == theme
                            Button {
                                manager.config.accentTheme = theme
                                manager.saveConfig()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: [theme.swiftUIColor, theme.secondarySwiftUIColor],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 24, height: 24)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.white.opacity(isSelected ? 0.95 : 0.22), lineWidth: isSelected ? 2 : 0.8)
                                        )
                                        .shadow(color: isSelected ? theme.swiftUIColor.opacity(0.45) : .clear, radius: 4)
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(theme == .monochrome ? .black : .white)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .help(theme.label(lang))
                        }
                        Spacer()
                    }
                }
                .padding(.vertical, 2)
            }

            Section(lang.t("Otomasyon", "Automation")) {
                Toggle(lang.t("Monitör bağlandığında/çıkarıldığında kuralları otomatik uygula", "Automatically apply rules when monitors connect or disconnect"), isOn: Binding(
                    get: { manager.config.autoSwitchEnabled },
                    set: {
                        manager.config.autoSwitchEnabled = $0
                        manager.saveConfig()
                    }
                ))

                Toggle(lang.t("Harici monitörler için donanım DDC/CI kontrolünü kullan", "Use hardware DDC/CI control for external monitors"), isOn: Binding(
                    get: { manager.config.useDDCForExternal },
                    set: {
                        manager.config.useDDCForExternal = $0
                        manager.saveConfig()
                        manager.refreshHardwareState()
                    }
                ))
            }

            Section(lang.t("Tasarımcı & Renk Doğruluğu", "Creator & Color Accuracy")) {
                Toggle(lang.t("Gama tablosu manipülasyonundan kaçın (renk ve 10-bit ton geçişlerini koru)", "Avoid gamma table manipulation (preserve color & 10-bit gradients)"), isOn: Binding(
                    get: { manager.config.avoidGammaManipulation },
                    set: {
                        manager.config.avoidGammaManipulation = $0
                        manager.saveConfig()
                    }
                ))

                Toggle(lang.t("Harici monitör bağlandığında Night Shift'i otomatik kapat", "Automatically disable Night Shift when external monitor connects"), isOn: Binding(
                    get: { manager.config.disableNightShiftOnConnect },
                    set: {
                        manager.config.disableNightShiftOnConnect = $0
                        manager.saveConfig()
                    }
                ))

                Toggle(lang.t("After Effects ve Premiere Pro aktifken Beyaz Kısma'yı duraklat", "Pause White Dimming while After Effects or Premiere Pro is active"), isOn: Binding(
                    get: { manager.config.pauseWhiteDimmingInCreativeApps },
                    set: {
                        manager.config.pauseWhiteDimmingInCreativeApps = $0
                        manager.saveConfig()
                        manager.updateWhiteDimmingSuspension()
                    }
                ))

                HStack {
                    Text(lang.t("Monitör çıkarılınca MacBook ekranı:", "MacBook display on disconnect:"))
                    Spacer()
                    TargetPicker(
                        selection: Binding(
                            get: { manager.config.builtInTargetOnDisconnect },
                            set: {
                                manager.config.builtInTargetOnDisconnect = $0
                                manager.saveConfig()
                            }
                        ),
                        referenceModes: builtInDisplay?.availableReferenceModes ?? [],
                        iccProfiles: manager.iccProfiles
                    )
                    .frame(width: 260)
                }

                HStack {
                    Text(lang.t("Monitör çıkarılınca ses çıkışı:", "Audio output on disconnect:"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.audioOutputUIDOnDisconnect ?? "" },
                        set: {
                            manager.config.audioOutputUIDOnDisconnect = $0.isEmpty ? nil : $0
                            manager.saveConfig()
                        }
                    )) {
                        Text(lang.t("Değiştirme", "Do Not Change")).tag("")
                        ForEach(manager.audioDevices) { dev in
                            Text(dev.name).tag(dev.uid)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
            }

            Section(lang.t("Uygulama", "Application")) {
                Toggle(lang.t("Başlangıçta çalıştır (Mac açılınca otomatik başla)", "Launch at login (start automatically with macOS)"), isOn: Binding(
                    get: { manager.launchAtLogin },
                    set: { manager.setLaunchAtLogin($0) }
                ))

                HStack {
                    Button(lang.t("Ayarları Sıfırla", "Reset Settings"), role: .destructive) {
                        manager.resetAllSettings()
                    }
                    Spacer()
                    Button(lang.t("Kuralları Şimdi Test Et", "Test Rules Now")) {
                        manager.evaluateAndApply(force: true, reason: lang.t("Genel ayarlardan test", "Tested from General settings"))
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }
}

// MARK: - Tab 2: Kurallar

struct RulesSettingsTab: View {
    @ObservedObject var manager: DisplayAutomationManager
    @State private var showingEditorSheet = false
    @State private var editingRule: MonitorRule? = nil

    var body: some View {
        let lang = manager.lang
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.t("Monitör Bağlantı Kuralları", "Monitor Connection Rules"))
                        .font(.headline)
                    Text(lang.t(
                        "Harici monitör bağlandığında referans modu, parlaklık ve ses kanalını otomatik ayarlar.",
                        "Automatically applies reference mode, brightness, and audio output when an external monitor connects."
                    ))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(lang.t("+ Yeni Kural Ekle", "+ Add Rule")) {
                    manager.refreshHardwareState()
                    editingRule = nil
                    showingEditorSheet = true
                }
                .buttonStyle(.borderedProminent)
            }

            if manager.config.rules.isEmpty {
                VStack(spacing: 8) {
                    PrismEmblemView(size: 28)
                    Text(lang.t("Henüz kural tanımlanmadı", "No rules yet"))
                        .font(.headline)
                    Text(lang.t(
                        "Monitörünü bağlayıp '+ Yeni Kural Ekle' ile otomatik referans görüntüsü ve ses kuralı oluşturabilirsin.",
                        "Connect your monitor and click '+ Add Rule' to create automatic display and audio rules."
                    ))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(manager.config.rules) { rule in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rule.name)
                                    .font(.headline)
                                Text("\(lang.t("Tetikleyici", "Trigger")): \(rule.monitorDisplayName)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                HStack(spacing: 10) {
                                    Text("MacBook: \(rule.builtInTargetOnConnect.localizedDisplayName(lang))")
                                    Text("\(lang.t("Harici", "External")): \(rule.externalTargetOnConnect.localizedDisplayName(lang))")
                                    if let uid = rule.audioOutputUIDOnConnect,
                                       let devName = manager.audioDevices.first(where: { $0.uid == uid })?.name {
                                        Text("\(lang.t("Ses", "Audio")): \(devName)")
                                    }
                                }
                                .font(.caption)
                                .foregroundColor(.accentColor)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { rule.isEnabled },
                                set: { enabled in
                                    var updated = rule
                                    updated.isEnabled = enabled
                                    manager.upsertRule(updated)
                                }
                            ))
                            .labelsHidden()
                            Button {
                                manager.refreshHardwareState()
                                editingRule = rule
                                showingEditorSheet = true
                            } label: {
                                Image(systemName: "pencil")
                            }
                            .buttonStyle(.borderless)
                            .help(lang.t("Kuralı düzenle", "Edit rule"))
                            Button(role: .destructive) {
                                manager.deleteRule(id: rule.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help(lang.t("Kuralı sil", "Delete rule"))
                        }
                        .padding(.vertical, 4)
                    }
                }
                .frame(minHeight: 200)
            }

            GroupBox(lang.t("Son İşlemler", "Recent Activity")) {
                if manager.logs.isEmpty {
                    Text(lang.t("Henüz kayıt yok.", "No activity logged yet."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(manager.logs.prefix(8)) { entry in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(entry.timestamp, style: .time)
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.secondary)
                                    Text(entry.message)
                                        .font(.caption)
                                    Spacer()
                                }
                            }
                        }
                        .padding(4)
                    }
                    .frame(height: 80)
                }
            }
        }
        .padding(18)
        .sheet(isPresented: $showingEditorSheet) {
            RuleEditorSheet(
                manager: manager,
                existingRule: editingRule,
                isPresented: $showingEditorSheet
            )
        }
    }
}

// MARK: - Tab 3: Menü

struct MenuSettingsTab: View {
    @ObservedObject var manager: DisplayAutomationManager

    var body: some View {
        let lang = manager.lang
        Form {
            Section(lang.t("Dinamik Çentik & Çoklu Ekran", "Dynamic Notch & Multi-Display")) {
                Toggle(lang.t("Dinamik Çentik Merkezi'ni (Medya + Takvim + Dosya Rafı + Ekran) etkinleştir", "Enable Dynamic Notch Hub (Media + Calendar + File Tray + Display)"), isOn: Binding(
                    get: { manager.config.menuPrefs.notchHubEnabled },
                    set: {
                        manager.config.menuPrefs.notchHubEnabled = $0
                        manager.saveConfig()
                        NotchHubController.shared.syncVisibility()
                    }
                ))

                HStack {
                    Text(lang.t("Çentik Ekran Konumu:", "Notch Display Location:"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.menuPrefs.notchScreenMode },
                        set: {
                            manager.config.menuPrefs.notchScreenMode = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    )) {
                        ForEach(NotchScreenMode.allCases) { mode in
                            Text(mode.label(lang)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                HStack {
                    Text(lang.t("Çentik Görünüm Stili:", "Notch Visual Style:"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.menuPrefs.notchVisualStyle },
                        set: {
                            manager.config.menuPrefs.notchVisualStyle = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    )) {
                        ForEach(NotchVisualStyle.allCases) { style in
                            Text(style.label(lang)).tag(style)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                // Madde 13: Seçilebilir özgün çentik görsel formu
                HStack {
                    Text(lang.t("Çentik Formu / Teması:", "Notch Form / Theme:"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.menuPrefs.notchShapeForm },
                        set: {
                            manager.config.menuPrefs.notchShapeForm = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    )) {
                        ForEach(NotchShapeForm.allCases) { form in
                            Text(form.label(lang)).tag(form)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                // Madde 16: Çentik davranış modu
                HStack {
                    Text(lang.t("Çentik Davranış Modu:", "Notch Behavior Mode:"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.menuPrefs.notchDisplayMode },
                        set: {
                            manager.config.menuPrefs.notchDisplayMode = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    )) {
                        ForEach(NotchDisplayMode.allCases) { mode in
                            Text(mode.label(lang)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                HStack {
                    Text(lang.t("MacBook Çentik Düzeni:", "MacBook Notch Layout:"))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { manager.config.menuPrefs.macBookNotchLayout },
                        set: {
                            manager.config.menuPrefs.macBookNotchLayout = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    )) {
                        ForEach(MacBookNotchLayout.allCases) { layout in
                            Text(layout.label(lang)).tag(layout)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                Text(lang.t("Aşağıdaki yükseklik ve genişlik ayarları hem MacBook çentiğinde hem harici monitörlerde anlık olarak uygulanır.", "Height and width sliders below apply live on both MacBook notched screens and external displays."))
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack(spacing: 10) {
                    Text(lang.t("Kapalı Yükseklik (Menü Hizası):", "Collapsed Height (Menu Flush):"))
                        .frame(width: 190, alignment: .leading)
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.notchCollapsedHeight },
                        set: {
                            manager.config.menuPrefs.notchCollapsedHeight = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    ), in: 22...52, step: 1)
                    Text("\(Int(manager.config.menuPrefs.notchCollapsedHeight.rounded())) px")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(width: 54, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                HStack(spacing: 10) {
                    Text(lang.t("Kapalı Genişlik:", "Collapsed Width:"))
                        .frame(width: 190, alignment: .leading)
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.notchCollapsedWidth },
                        set: {
                            manager.config.menuPrefs.notchCollapsedWidth = $0
                            manager.saveConfig()
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                    ), in: 220...460, step: 4)
                    Text("\(Int(manager.config.menuPrefs.notchCollapsedWidth.rounded())) px")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(width: 54, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                Toggle(lang.t("Fare üzerine gelince çentiği otomatik aç (kapalıysa sadece tıklayınca açılır)", "Open notch automatically on hover (click-only when off)"), isOn: Binding(
                    get: { manager.config.menuPrefs.notchOpenOnHover },
                    set: {
                        manager.config.menuPrefs.notchOpenOnHover = $0
                        manager.saveConfig()
                    }
                ))
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                HStack(spacing: 10) {
                    Text(lang.t("Açılma Hassasiyeti (Gecikme):", "Hover Open Delay:"))
                        .frame(width: 190, alignment: .leading)
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.notchOpenDelay },
                        set: {
                            manager.config.menuPrefs.notchOpenDelay = $0
                            manager.saveConfig()
                        }
                    ), in: 0.0...0.60, step: 0.02)
                    Text("\(Int((manager.config.menuPrefs.notchOpenDelay * 1000).rounded())) ms")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(width: 54, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled || !manager.config.menuPrefs.notchOpenOnHover)

                HStack(spacing: 10) {
                    Text(lang.t("Kapanma Gecikmesi:", "Hover Close Delay:"))
                        .frame(width: 190, alignment: .leading)
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.notchCloseDelay },
                        set: {
                            manager.config.menuPrefs.notchCloseDelay = $0
                            manager.saveConfig()
                        }
                    ), in: 0.15...1.50, step: 0.05)
                    Text("\(Int((manager.config.menuPrefs.notchCloseDelay * 1000).rounded())) ms")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(width: 54, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                Toggle(lang.t("Parlaklık ve ses göstergesini (HUD) Çentik içinde göster", "Show brightness & volume HUD inside the Notch"), isOn: Binding(
                    get: { manager.config.menuPrefs.notchHUDEnabled },
                    set: {
                        manager.config.menuPrefs.notchHUDEnabled = $0
                        manager.saveConfig()
                    }
                ))
                .disabled(!manager.config.menuPrefs.notchHubEnabled)

                Toggle(lang.t("Dock'ta uygulama simgesini göster (kapalıyken arka planda menü çubuğu ve çentikten çalışır)", "Show app icon in Dock (when off, runs cleanly in menu bar & notch)"), isOn: Binding(
                    get: { manager.config.menuPrefs.showDockIcon },
                    set: {
                        manager.config.menuPrefs.showDockIcon = $0
                        manager.saveConfig()
                        manager.syncDockIconVisibility()
                    }
                ))
            }

            Section(lang.t("Ekran Kontrolleri", "Display Controls")) {
                Toggle(lang.t("Menüde parlaklık kaydırıcısını göster", "Show brightness slider in menu"), isOn: binding(\.showBrightnessSlider))
                Toggle(lang.t("Yerleşik MacBook ekranını da menüde göster", "Show built-in MacBook display in menu"), isOn: binding(\.showBuiltInDisplay))
                Toggle(lang.t("Menüde kontrast kaydırıcısını göster (DDC ekranlar)", "Show contrast slider in menu (DDC displays)"), isOn: binding(\.showContrastSlider))
                Toggle(lang.t("Ekran kartlarında referans modu seçiciyi göster", "Show reference mode picker on display cards"), isOn: binding(\.showReferenceModePicker))
            }

            Section(lang.t("Ses Kontrolleri", "Audio Controls")) {
                Toggle(lang.t("Menüde ses seviyesi kaydırıcısını göster", "Show volume slider in menu"), isOn: binding(\.showVolumeSlider))
                Toggle(lang.t("Menüde ses çıkış kanalı seçiciyi göster", "Show audio output device picker in menu"), isOn: binding(\.showAudioChannelPicker))
            }

            Section(lang.t("Kaydırıcı Davranışı", "Slider Behavior")) {
                Toggle(lang.t("Kaydırıcı yakalamayı etkinleştir (%0, %25, %50, %75, %100)", "Enable slider snapping (0%, 25%, 50%, 75%, 100%)"), isOn: binding(\.snapSliders))
            }

            Section(lang.t("Mac Trackpad Bölge Kontrolleri", "Mac Trackpad Edge Controls")) {
                Toggle(lang.t("Trackpad kenar hareketlerini etkinleştir", "Enable Trackpad edge gestures"), isOn: Binding(
                    get: { manager.config.menuPrefs.trackpadGesturesEnabled },
                    set: {
                        manager.config.menuPrefs.trackpadGesturesEnabled = $0
                        manager.saveConfig()
                        TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
                    }
                ))

                Picker(lang.t("Parmak Sayısı", "Finger Count"), selection: Binding(
                    get: { manager.config.menuPrefs.trackpadFingerCount },
                    set: {
                        manager.config.menuPrefs.trackpadFingerCount = $0
                        manager.saveConfig()
                        TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
                    }
                )) {
                    Text(lang.t("1 Parmak (Kenar Şeridi)", "1 Finger (Edge Strip)")).tag(1)
                    Text(lang.t("2 Parmak (Kenar Şeridi)", "2 Fingers (Edge Strip)")).tag(2)
                }
                .disabled(!manager.config.menuPrefs.trackpadGesturesEnabled)

                Picker(lang.t("Üst Kenar Özelliği", "Top Edge Action"), selection: Binding(
                    get: { manager.config.menuPrefs.trackpadTopAction },
                    set: {
                        manager.config.menuPrefs.trackpadTopAction = $0
                        manager.saveConfig()
                        TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
                    }
                )) {
                    ForEach(TrackpadEdgeAction.allCases) { act in
                        Text(act.label(lang)).tag(act)
                    }
                }
                .disabled(!manager.config.menuPrefs.trackpadGesturesEnabled)

                Picker(lang.t("Alt Kenar Özelliği", "Bottom Edge Action"), selection: Binding(
                    get: { manager.config.menuPrefs.trackpadBottomAction },
                    set: {
                        manager.config.menuPrefs.trackpadBottomAction = $0
                        manager.saveConfig()
                        TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
                    }
                )) {
                    ForEach(TrackpadEdgeAction.allCases) { act in
                        Text(act.label(lang)).tag(act)
                    }
                }
                .disabled(!manager.config.menuPrefs.trackpadGesturesEnabled)

                HStack {
                    Text(lang.t("Kenar Genişliği", "Edge Width"))
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.trackpadEdgeWidth },
                        set: {
                            manager.config.menuPrefs.trackpadEdgeWidth = $0
                            manager.saveConfig()
                            TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
                        }
                    ), in: 0.10...0.26, step: 0.02)
                    Text("\(Int(round(manager.config.menuPrefs.trackpadEdgeWidth * 100)))%")
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 36, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.trackpadGesturesEnabled)

                HStack {
                    Text(lang.t("Kaydırma Hassasiyeti", "Swipe Sensitivity"))
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.trackpadSensitivity },
                        set: {
                            manager.config.menuPrefs.trackpadSensitivity = $0
                            manager.saveConfig()
                            TrackpadGestureEngine.shared.applyPreferences(manager.config.menuPrefs)
                        }
                    ), in: 0.5...2.0, step: 0.1)
                    Text(String(format: "%.1fx", manager.config.menuPrefs.trackpadSensitivity))
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 36, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.trackpadGesturesEnabled)

                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("• Sağ kenar (yukarı/aşağı): Ses açma / kısma", "• Right edge (up/down): Volume up / down"))
                    Text(lang.t("• Sol kenar (yukarı/aşağı): Ekran parlaklığı (ışık)", "• Left edge (up/down): Screen brightness"))
                    Text(lang.t("• Üst kenar (yatay kaydır): \(manager.config.menuPrefs.trackpadTopAction.label(lang))", "• Top edge (horizontal swipe): \(manager.config.menuPrefs.trackpadTopAction.label(lang))"))
                    Text(lang.t("• Alt kenar (yatay kaydır): \(manager.config.menuPrefs.trackpadBottomAction.label(lang))", "• Bottom edge (horizontal swipe): \(manager.config.menuPrefs.trackpadBottomAction.label(lang))"))
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }

            Section(lang.t("Ekran Görüntüsü Askısı", "Screenshot Clothesline")) {
                Toggle(lang.t("Ekran görüntüsü alınca çentik altında askıda göster (⌘⇧3 / 4 / 5)", "Show recent screenshots on clothesline below notch (⌘⇧3 / 4 / 5)"), isOn: Binding(
                    get: { manager.config.menuPrefs.screenshotShelfEnabled },
                    set: {
                        manager.config.menuPrefs.screenshotShelfEnabled = $0
                        manager.saveConfig()
                        ScreenshotShelfController.shared.applyPreferences(manager.config.menuPrefs)
                    }
                ))

                HStack {
                    Text(lang.t("Ekranda Kalma Süresi", "Display Duration"))
                    Slider(value: Binding(
                        get: { manager.config.menuPrefs.screenshotShelfDuration },
                        set: {
                            manager.config.menuPrefs.screenshotShelfDuration = $0
                            manager.saveConfig()
                            ScreenshotShelfController.shared.applyPreferences(manager.config.menuPrefs)
                        }
                    ), in: 5...30, step: 1)
                    Text("\(Int(round(manager.config.menuPrefs.screenshotShelfDuration)))s")
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 34, alignment: .trailing)
                }
                .disabled(!manager.config.menuPrefs.screenshotShelfEnabled)

                Picker(lang.t("Askıdaki Maksimum Kart", "Max Hanging Cards"), selection: Binding(
                    get: { manager.config.menuPrefs.screenshotShelfMaxItems },
                    set: {
                        manager.config.menuPrefs.screenshotShelfMaxItems = $0
                        manager.saveConfig()
                        ScreenshotShelfController.shared.applyPreferences(manager.config.menuPrefs)
                    }
                )) {
                    ForEach([3, 4, 5, 6], id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .disabled(!manager.config.menuPrefs.screenshotShelfEnabled)

                HStack {
                    Button(lang.t("Askıyı Göster / Test Et", "Show / Test Clothesline")) {
                        ScreenshotShelfController.shared.showRecentOrPreview()
                    }
                    .disabled(!manager.config.menuPrefs.screenshotShelfEnabled)
                    Spacer()
                    Text(lang.t("Kartı sürükleyip bırakın · Fare üzerindeyken süre durur", "Drag & drop cards · Timer pauses on hover"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }

    private func binding(_ keyPath: WritableKeyPath<MenuPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { manager.config.menuPrefs[keyPath: keyPath] },
            set: {
                manager.config.menuPrefs[keyPath: keyPath] = $0
                manager.saveConfig()
            }
        )
    }
}

// MARK: - Tab 4: Ekranlar

struct DisplayArrangementCard: View {
    @ObservedObject var manager: DisplayAutomationManager
    @State private var selectedDisplayID: CGDirectDisplayID? = nil
    @State private var dragDisplayID: CGDirectDisplayID? = nil
    @State private var dragOffset: CGSize = .zero

    private var activeDisplay: DisplayInfo? {
        if let id = selectedDisplayID, let found = manager.displays.first(where: { $0.id == id }) {
            return found
        }
        return manager.displays.first(where: { !$0.isBuiltIn }) ?? manager.displays.first
    }

    var body: some View {
        let lang = manager.lang
        let accent = manager.config.accentTheme.swiftUIColor
        let displays = manager.displays

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(lang.t("Ekran Yerleşimi (Sürükle & Hizala)", "Display Arrangement (Drag & Align)"), systemImage: "rectangle.split.2x1")
                    .font(.subheadline.bold())
                Spacer()
                if displays.count > 1, let sel = activeDisplay {
                    Text(lang.t("Seçili: \(lang.localizeSystemName(sel.name))", "Selected: \(lang.localizeSystemName(sel.name))"))
                        .font(.caption)
                        .foregroundColor(accent)
                }
            }

            // Etkileşimli Görsel Kanvas
            GeometryReader { geo in
                let canvasW = geo.size.width
                let canvasH = geo.size.height

                let rects: [(DisplayInfo, CGRect)] = displays.map { d in
                    (d, CGRect(x: CGFloat(d.originX), y: CGFloat(d.originY), width: CGFloat(max(d.logicalWidth, 640)), height: CGFloat(max(d.logicalHeight, 400))))
                }
                let unionRect = rects.reduce(CGRect.null) { $0.union($1.1) }
                let safeW = max(unionRect.width, 1)
                let safeH = max(unionRect.height, 1)
                let scale = min((canvasW - 44) / safeW, (canvasH - 36) / safeH)
                let offsetX = (canvasW - safeW * scale) / 2.0 - unionRect.minX * scale
                let offsetY = (canvasH - safeH * scale) / 2.0 - unionRect.minY * scale

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
                        )

                    ForEach(rects, id: \.0.id) { pair in
                        let disp = pair.0
                        let r = pair.1
                        let isSelected = activeDisplay?.id == disp.id
                        let isDragging = dragDisplayID == disp.id
                        let x = r.minX * scale + offsetX + (isDragging ? dragOffset.width : 0)
                        let y = r.minY * scale + offsetY + (isDragging ? dragOffset.height : 0)
                        let w = max(r.width * scale, 56)
                        let h = max(r.height * scale, 38)

                        ZStack(alignment: .top) {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? accent.opacity(0.24) : Color.primary.opacity(0.10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(isSelected ? accent : Color.primary.opacity(0.28), lineWidth: isSelected ? 1.8 : 1.0)
                                )

                            if disp.isMain {
                                Rectangle()
                                    .fill(accent.opacity(0.85))
                                    .frame(height: 5)
                                    .clipShape(RoundedRectangle(cornerRadius: 2))
                                    .padding(.horizontal, 4)
                                    .padding(.top, 3)
                            }

                            VStack(spacing: 2) {
                                Spacer(minLength: 8)
                                Text(lang.localizeSystemName(disp.name))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .lineLimit(1)
                                    .padding(.horizontal, 4)
                                Text("\(disp.logicalWidth)×\(disp.logicalHeight) • \(disp.rotationDegrees)°")
                                    .font(.system(size: 8).monospacedDigit())
                                    .foregroundColor(.secondary)
                                Spacer(minLength: 4)
                            }
                        }
                        .frame(width: w, height: h)
                        .offset(x: x, y: y)
                        .zIndex(isDragging ? 10 : (isSelected ? 5 : 1))
                        .onTapGesture {
                            selectedDisplayID = disp.id
                        }
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    guard displays.count > 1 else { return }
                                    selectedDisplayID = disp.id
                                    dragDisplayID = disp.id
                                    dragOffset = value.translation
                                }
                                .onEnded { value in
                                    guard displays.count > 1 else { return }
                                    let dx = value.translation.width / max(scale, 0.01)
                                    let dy = value.translation.height / max(scale, 0.01)
                                    let proposedX = CGFloat(disp.originX) + dx
                                    let proposedY = CGFloat(disp.originY) + dy
                                    dragDisplayID = nil
                                    dragOffset = .zero
                                    if let anchor = displays.first(where: { $0.id != disp.id }) {
                                        // En yakın kenara yapıştırarak temiz yerleşim sağla
                                        let anchorCenterX = CGFloat(anchor.originX) + CGFloat(anchor.logicalWidth) / 2.0
                                        let anchorCenterY = CGFloat(anchor.originY) + CGFloat(anchor.logicalHeight) / 2.0
                                        let targetCenterX = proposedX + CGFloat(disp.logicalWidth) / 2.0
                                        let targetCenterY = proposedY + CGFloat(disp.logicalHeight) / 2.0
                                        let relX = targetCenterX - anchorCenterX
                                        let relY = targetCenterY - anchorCenterY
                                        let snapped: CGPoint
                                        if abs(relX) >= abs(relY) {
                                            let sx = relX < 0 ? CGFloat(anchor.originX - disp.logicalWidth) : CGFloat(anchor.originX + anchor.logicalWidth)
                                            snapped = CGPoint(x: sx, y: proposedY)
                                        } else {
                                            let sy = relY < 0 ? CGFloat(anchor.originY - disp.logicalHeight) : CGFloat(anchor.originY + anchor.logicalHeight)
                                            snapped = CGPoint(x: proposedX, y: sy)
                                        }
                                        manager.applyDisplayOrigins([disp.id: snapped])
                                    }
                                }
                        )
                    }
                }
            }
            .frame(height: 156)

            if displays.count > 1, let sel = activeDisplay, let anchor = displays.first(where: { $0.id != sel.id }) {
                HStack(spacing: 6) {
                    Text(lang.t("Hızlı Konum:", "Quick Align:"))
                        .font(.caption)
                        .foregroundColor(.secondary)

                    ForEach(DisplayArrangementSide.allCases) { side in
                        Button {
                            manager.arrangeDisplay(sel, relativeTo: anchor, side: side)
                        } label: {
                            Label(side.label(lang), systemImage: side.iconName)
                                .font(.caption)
                        }
                    }

                    Spacer()

                    if !sel.isMain {
                        Button(lang.t("Ana Ekran Yap", "Set as Main")) {
                            manager.setMainDisplay(sel)
                        }
                        .font(.caption)
                    }

                    Button(sel.isMirrored ? lang.t("Genişlet", "Extend") : lang.t("Yansıt", "Mirror")) {
                        manager.toggleMirroring(target: sel, source: anchor)
                    }
                    .font(.caption)
                }
            } else {
                Text(lang.t(
                    "İkinci bir monitör bağlandığında ekranları yukarıdaki alanda sürükleyerek veya Sol/Sağ/Üst/Alt düğmeleriyle hizalayabilirsin.",
                    "Connect a second monitor to drag displays above or align them with Left/Right/Top/Bottom buttons."
                ))
                .font(.caption)
                .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 14)
    }
}

struct DisplaysSettingsTab: View {
    @ObservedObject var manager: DisplayAutomationManager

    var body: some View {
        let lang = manager.lang
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text(lang.t("Bağlı Ekranlar & Netlik Denetimi", "Connected Displays & Sharpness"))
                        .font(.headline)
                    Spacer()
                    if NightShiftBridge.shared.isAvailable {
                        Button(lang.t("Night Shift'i Kapat", "Disable Night Shift")) {
                            manager.disableNightShiftNow()
                        }
                    }
                    Button(lang.t("Yenile", "Refresh")) {
                        manager.refreshHardwareState()
                    }
                }

                DisplayArrangementCard(manager: manager)

                ForEach(manager.displays) { display in
                    let mode = manager.controlModes[display.id] ?? (display.isBuiltIn ? .appleNative : .softwareGamma)
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                            .font(.system(size: 34, weight: .light))
                            .foregroundColor(.secondary)
                            .frame(width: 50)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(lang.localizeSystemName(display.name))
                                    .font(.title3.bold())
                                Spacer()
                                Button(lang.t("Parlaklığı %75 Yap", "Set Brightness 75%")) {
                                    manager.setBrightness(0.75, for: display)
                                }
                                .disabled(manager.isSoftwareGammaBlocked(for: display))
                            }
                            Divider()
                            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                                GridRow {
                                    Text(lang.t("Tanımlayıcı:", "Identifier:")).foregroundColor(.secondary)
                                    Text("\(display.id) (\(display.uniqueKey))").font(.caption.monospaced())
                                }
                                GridRow {
                                    Text(lang.t("Ekran tipi:", "Display type:")).foregroundColor(.secondary)
                                    Text(display.isBuiltIn ? lang.t("Dahili Ekran", "Built-in Display") : lang.t("Harici Ekran", "External Display"))
                                }
                                GridRow {
                                    Text(lang.t("Kontrol yöntemi:", "Control method:")).foregroundColor(.secondary)
                                    Text(mode.label(lang))
                                }
                                GridRow {
                                    Text(lang.t("Çözünürlük & Hz:", "Resolution & Hz:")).foregroundColor(.secondary)
                                    HStack(spacing: 6) {
                                        Text("\(display.resolutionSummary) • \(display.refreshRateHz) Hz")
                                        if display.isHiDPI {
                                            Text(lang.t("En Net", "Sharpest"))
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.green.opacity(0.18))
                                                .foregroundColor(.green)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                                GridRow {
                                    Text(lang.t("Aktif görüntü:", "Active profile:")).foregroundColor(.secondary)
                                    Text(lang.localizeSystemName(display.supportsReferenceModes
                                         ? (display.activeReferenceMode ?? "-")
                                         : (display.activeICCProfileName ?? "-")))
                                }
                                if display.availableRefreshRates.count > 1 {
                                    GridRow {
                                        Text(lang.t("Yenileme (Hz / FPS):", "Refresh (Hz / FPS):")).foregroundColor(.secondary)
                                        Picker("", selection: Binding(
                                            get: { display.refreshRateHz },
                                            set: { manager.setRefreshRate($0, for: display) }
                                        )) {
                                            ForEach(display.availableRefreshRates, id: \.self) { hz in
                                                Text("\(hz) Hz (\(hz) FPS)").tag(hz)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(width: 170)
                                    }
                                }
                                if display.canRotate {
                                    GridRow {
                                        Text(lang.t("Ekran Döndürme:", "Display Rotation:")).foregroundColor(.secondary)
                                        HStack(spacing: 8) {
                                            Picker("", selection: Binding(
                                                get: { display.rotationDegrees },
                                                set: { manager.setRotation($0, for: display) }
                                            )) {
                                                Text("0°").tag(0)
                                                Text("90°").tag(90)
                                                Text("180°").tag(180)
                                                Text("270°").tag(270)
                                            }
                                            .pickerStyle(.segmented)
                                            .labelsHidden()
                                            .frame(width: 210)
                                            if display.rotationDegrees != 0 {
                                                Button(lang.t("Sıfırla", "Reset")) {
                                                    manager.setRotation(0, for: display)
                                                }
                                                .font(.caption)
                                            }
                                        }
                                    }
                                }
                            }
                            .font(.callout)

                            if let note = display.qualityNote(lang) {
                                Label(note, systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                                    .padding(.top, 2)
                            }
                        }
                    }
                    .padding(14)
                    .glassCard(cornerRadius: 14)
                }
            }
            .padding(18)
        }
    }
}

// MARK: - Crash & Feedback Manager (Çökme & Geri Bildirim Modülü)

final class CrashFeedbackManager: ObservableObject {
    static let shared = CrashFeedbackManager()
    static let githubRepo = "oerium/NotchDisplay"
    static let appDisplayName = "NotchDisplay"
    static let maxLogBytes: UInt64 = 1_500_000

    @Published var hasCrashLog: Bool = false
    @Published var crashLogPreview: String = ""
    @Published var appLogPreview: String = ""
    @Published var systemCrashFiles: [String] = []

    private let queue = DispatchQueue(label: "com.notchdisplay.crashlogger", qos: .utility)
    private var installed = false

    var logsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent(AppIsolation.configFolderName, isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
    }

    var crashLogURL: URL { logsDirectory.appendingPathComponent("crash.log") }
    var appLogURL: URL { logsDirectory.appendingPathComponent("app.log") }

    var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    func install() {
        guard !installed else { return }
        installed = true
        ensureLogDir()

        NSSetUncaughtExceptionHandler { exception in
            let stack = exception.callStackSymbols.joined(separator: "\n")
            let body = """
            === UNCAUGHT EXCEPTION ===
            Tarih: \(CrashFeedbackManager.isoTimestamp())
            Ad: \(exception.name.rawValue)
            Neden: \(exception.reason ?? "Bilinmiyor")
            Yığın:
            \(stack)
            """
            CrashFeedbackManager.shared.writeCrashSync(body)
        }

        refreshAsync()
    }

    func logEvent(_ message: String, level: String = "INFO") {
        let line = "[\(Self.isoTimestamp())] [\(level)] \(Self.maskSensitive(message))\n"
        queue.async { [weak self] in
            guard let self = self else { return }
            self.ensureLogDir()
            self.appendWithRotation(line, to: self.appLogURL)
        }
    }

    func recordError(_ context: String, details: String) {
        let block = "[\(Self.isoTimestamp())] [ERROR] \(context): \(details)\n"
        queue.async { [weak self] in
            guard let self = self else { return }
            self.ensureLogDir()
            self.appendWithRotation(Self.maskSensitive(block), to: self.crashLogURL)
            self.refreshAsync()
        }
    }

    func writeCrashSync(_ text: String) {
        ensureLogDir()
        appendWithRotation(Self.maskSensitive(text) + "\n", to: crashLogURL)
    }

    func refreshAsync() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let crashText = self.readTail(url: self.crashLogURL, maxLines: 120)
            let appText = self.readTail(url: self.appLogURL, maxLines: 80)
            let diagFiles = self.scanDiagnosticReports()
            DispatchQueue.main.async {
                self.crashLogPreview = crashText
                self.appLogPreview = appText
                self.systemCrashFiles = diagFiles
                self.hasCrashLog = !crashText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !diagFiles.isEmpty
            }
        }
    }

    func clearCrashLog() {
        queue.async { [weak self] in
            guard let self = self else { return }
            try? FileManager.default.removeItem(at: self.crashLogURL)
            try? FileManager.default.removeItem(at: self.appLogURL)
            self.refreshAsync()
        }
    }

    func buildDiagnosticReport(userNote: String) -> String {
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let arch = Self.cpuArchitecture()
        let cleanNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines: [String] = [
            "=== \(Self.appDisplayName) — Tanılama & Geri Bildirim Raporu ===",
            "Tarih: \(Self.isoTimestamp())",
            "Uygulama Sürümü: v\(appVersion)",
            "macOS: \(osVer)",
            "Mimari: \(arch)",
            "Çökme Kaydı Durumu: \(hasCrashLog ? "Tespit Edildi" : "Temiz")"
        ]
        if !cleanNote.isEmpty {
            lines.append("\n--- Kullanıcı Notu ---")
            lines.append(Self.maskSensitive(cleanNote))
        }
        if !systemCrashFiles.isEmpty {
            lines.append("\n--- macOS DiagnosticReports ---")
            lines.append(systemCrashFiles.joined(separator: "\n"))
        }
        if !crashLogPreview.isEmpty {
            lines.append("\n--- Uygulama Çökme Kaydı (crash.log) ---")
            lines.append(crashLogPreview)
        }
        if !appLogPreview.isEmpty {
            lines.append("\n--- Son Uygulama Olayları (app.log) ---")
            lines.append(appLogPreview)
        }
        return lines.joined(separator: "\n")
    }

    func copySummaryToPasteboard(userNote: String) {
        let text = buildDiagnosticReport(userNote: userNote)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func exportReportPanel(userNote: String) {
        let panel = NSSavePanel()
        panel.title = DisplayAutomationManager.shared.lang.t("Tanılama ve Çökme Raporunu Dışa Aktar", "Export Diagnostic & Crash Report")
        panel.nameFieldStringValue = "NotchDisplay-Rapor-\(Self.fileDateStamp()).txt"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dest = panel.url {
            let report = buildDiagnosticReport(userNote: userNote)
            try? report.write(to: dest, atomically: true, encoding: .utf8)
        }
    }

    func openGitHubIssue(userNote: String) {
        let cleanNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = hasCrashLog
            ? "[Çökme Raporu] \(Self.appDisplayName) v\(appVersion)"
            : "[Geri Bildirim] \(Self.appDisplayName) v\(appVersion)"
        let snippet = String(buildDiagnosticReport(userNote: cleanNote).prefix(3200))
        var comps = URLComponents(string: "https://github.com/\(Self.githubRepo)/issues/new")
        comps?.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "body", value: snippet)
        ]
        if let url = comps?.url {
            NSWorkspace.shared.open(url)
        }
    }

    private func ensureLogDir() {
        try? FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
    }

    private func appendWithRotation(_ text: String, to url: URL) {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? UInt64, size > Self.maxLogBytes {
            let backup = url.appendingPathExtension("1")
            try? fm.removeItem(at: backup)
            try? fm.moveItem(at: url, to: backup)
        }
        guard let data = text.data(using: .utf8) else { return }
        if fm.fileExists(atPath: url.path), let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func readTail(url: URL, maxLines: Int) -> String {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        let lines = content.components(separatedBy: .newlines).filter { !$0.isEmpty }
        return lines.suffix(maxLines).joined(separator: "\n")
    }

    private func scanDiagnosticReports() -> [String] {
        let diagURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: diagURL.path) else { return [] }
        return files.filter {
            let lower = $0.lowercased()
            return lower.contains("notchdisplay") && (lower.hasSuffix(".ips") || lower.hasSuffix(".crash"))
        }.sorted().suffix(5).map { String($0) }
    }

    static func maskSensitive(_ raw: String) -> String {
        let user = NSUserName()
        var out = raw
        if !user.isEmpty {
            out = out.replacingOccurrences(of: "/Users/\(user)", with: "/Users/<kullanici>")
        }
        return out
    }

    static func isoTimestamp() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: Date())
    }

    static func fileDateStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HHmm"
        return f.string(from: Date())
    }

    static func cpuArchitecture() -> String {
        #if arch(arm64)
        return "Apple Silicon (arm64)"
        #else
        return "Intel (x86_64)"
        #endif
    }
}

// MARK: - GitHub Releases SHA-256 Verified Auto-Updater (macOS)

final class NotchUpdateManager: ObservableObject {
    static let shared = NotchUpdateManager()
    private let repo = "oerium/NotchDisplay"

    @Published var isChecking = false
    @Published var isDownloading = false
    @Published var hasUpdate = false
    @Published var latestVersion = ""
    @Published var downloadURL: URL? = nil
    @Published var assetName = ""
    @Published var expectedSHA256: String? = nil
    @Published var releasePageURL = URL(string: "https://github.com/oerium/NotchDisplay/releases/latest")!
    @Published var statusMessage: String? = nil
    @Published var errorMessage: String? = nil

    private var timer: Timer?
    private var idleTimer: Timer?
    private var started = false
    private(set) var isApplying = false
    /// İndirilmiş, SHA-256 + Zip-Slip + kimlik + imza denetiminden geçmiş, kurulmayı bekleyen sürüm
    private var staged: (app: URL, stageDir: URL, version: String)?

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    private init() {}

    /// C2: AppDelegate.applicationDidFinishLaunching içinden çağrılır; Ayarlar açılmasa da arka planda çalışır.
    func start() {
        guard AppIsolation.isOTAEnabled else { return }
        guard !started else { return }
        started = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            self?.checkForUpdates(interactive: false)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { [weak self] _ in
            self?.checkForUpdates(interactive: false)
        }
        idleTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.applyIfUserIdle()
        }
    }

    private func isNewer(_ remote: String, than current: String) -> Bool {
        let a = remote.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").map { Int($0) ?? 0 }
        let b = current.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private func ui(_ block: @escaping () -> Void) { DispatchQueue.main.async(execute: block) }

    func checkForUpdates(interactive: Bool) {
        let lang = DisplayAutomationManager.shared.lang
        guard AppIsolation.isOTAEnabled else {
            if interactive {
                statusMessage = lang.t("İzole Mac25 deneme sürümünde canlı güncelleme kapalıdır.", "Live OTA updates are disabled in isolated Mac25 test build.")
            }
            return
        }
        if staged != nil {
            if interactive { applyStaged(relaunch: true) }
            return
        }
        guard !isChecking, !isDownloading, let latestURL = URL(string: "https://github.com/\(repo)/releases/latest") else { return }
        isChecking = true
        errorMessage = nil
        if interactive { statusMessage = lang.t("Güncellemeler kontrol ediliyor…", "Checking for updates…") }

        var req = URLRequest(url: latestURL, timeoutInterval: 20)
        req.httpMethod = "HEAD"
        req.setValue("NotchDisplay/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.cachePolicy = .reloadIgnoringLocalCacheData

        URLSession.shared.dataTask(with: req) { [weak self] _, resp, err in
            guard let self else { return }
            guard err == nil, let finalURL = resp?.url, finalURL.path.contains("/releases/tag/"),
                  let rawTag = finalURL.path.components(separatedBy: "/releases/tag/").last?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")),
                  rawTag.range(of: #"^v?[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil else {
                self.ui {
                    self.isChecking = false
                    if interactive { self.errorMessage = lang.t("Sürüm bilgisi alınamadı.", "Could not read release info.") }
                }
                return
            }
            let remote = rawTag.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            guard self.isNewer(remote, than: self.currentVersion) else {
                self.ui {
                    self.isChecking = false
                    self.hasUpdate = false
                    if interactive {
                        self.statusMessage = lang.t("En güncel sürümü kullanıyorsun (v\(self.currentVersion)).", "You are on the latest version (v\(self.currentVersion)).")
                    }
                }
                return
            }
            self.ui {
                self.latestVersion = remote
                self.releasePageURL = finalURL
                self.hasUpdate = true
            }
            self.fetchSumsAndDownload(tag: rawTag, version: remote, interactive: interactive)
        }.resume()
    }

    /// C3: SHA256SUMS.txt ZORUNLU; yoksa veya tek bir macOS .zip satırı yoksa hiçbir şey kurulmaz.
    private func fetchSumsAndDownload(tag: String, version: String, interactive: Bool) {
        let lang = DisplayAutomationManager.shared.lang
        let base = "https://github.com/\(repo)/releases/download/\(tag)/"
        guard let shaURL = URL(string: base + "SHA256SUMS.txt") else { return }
        URLSession.shared.dataTask(with: URLRequest(url: shaURL, timeoutInterval: 30)) { [weak self] data, resp, _ in
            guard let self else { return }
            var picked: (sha: String, name: String)? = nil
            if let http = resp as? HTTPURLResponse, http.statusCode == 200, let data, data.count <= 262144, let text = String(data: data, encoding: .utf8) {
                var found: [(String, String)] = []
                for line in text.split(whereSeparator: \.isNewline) {
                    let t = line.trimmingCharacters(in: .whitespaces)
                    guard let sp = t.firstIndex(of: " ") else { continue }
                    let sha = String(t[..<sp]).lowercased()
                    var name = String(t[sp...]).trimmingCharacters(in: .whitespaces)
                    if name.hasPrefix("*") { name.removeFirst() }
                    if sha.count == 64, sha.allSatisfy({ $0.isHexDigit }), name.lowercased().hasSuffix(".zip"), name.lowercased().contains("macos") {
                        found.append((sha, name))
                    }
                }
                if found.count == 1 { picked = (found[0].0, found[0].1) }
            }
            guard let picked, picked.name == "NotchDisplay-v\(version)-macOS.zip" else {
                self.ui {
                    self.isChecking = false
                    self.errorMessage = lang.t("Güncelleme doğrulanamadı (SHA-256 listesi yok); güvenlik nedeniyle kurulmadı.", "Update could not be verified (no SHA-256 list); not installed for safety.")
                }
                return
            }
            let ghName = picked.name.replacingOccurrences(of: " ", with: ".")
            guard let encoded = ghName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let zipURL = URL(string: base + encoded) else { return }
            self.ui {
                self.isChecking = false
                self.isDownloading = true
                self.downloadURL = zipURL
                self.assetName = ghName
                self.expectedSHA256 = picked.sha
                self.statusMessage = lang.t("v\(version) arka planda indiriliyor ve doğrulanıyor…", "Downloading and verifying v\(version) in the background…")
            }
            URLSession.shared.downloadTask(with: zipURL) { tmp, resp, err in
                guard err == nil, let tmp, let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                    self.ui {
                        self.isDownloading = false
                        self.errorMessage = lang.t("Güncelleme indirilemedi; daha sonra yeniden denenecek.", "Update download failed; will retry later.")
                    }
                    return
                }
                do {
                    let result = try self.verifyAndExtract(zip: tmp, expectedSHA256: picked.sha, version: version)
                    self.ui {
                        self.staged = result
                        self.isDownloading = false
                        self.statusMessage = lang.t(
                            "✓ v\(version) hazır — bilgisayar boştayken veya uygulama kapanırken otomatik kurulacak.",
                            "✓ v\(version) is ready — it will install automatically when the Mac is idle or the app quits."
                        )
                        if interactive { self.applyStaged(relaunch: true) }
                    }
                } catch {
                    CrashFeedbackManager.shared.recordError("Güncelleme doğrulaması", details: error.localizedDescription)
                    self.ui {
                        self.isDownloading = false
                        self.errorMessage = lang.t("Güncelleme doğrulamadan geçemedi ve kurulmadı: ", "Update failed verification and was not installed: ") + error.localizedDescription
                    }
                }
            }.resume()
        }.resume()
    }

    private struct UpdateError: LocalizedError {
        let errorDescription: String?
        init(_ m: String) { errorDescription = m }
    }

    private func run(_ path: String, _ args: [String]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    private func verifyAndExtract(zip tmp: URL, expectedSHA256: String, version: String) throws -> (app: URL, stageDir: URL, version: String) {
        let fm = FileManager.default
        let bundleURL = Bundle.main.bundleURL
        // H1: hedefle aynı diskte geçici klasör (taşıma atomik, EXDEV yok)
        let stageDir = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: bundleURL, create: true)
            .appendingPathComponent("notch-update-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
        let zipURL = stageDir.appendingPathComponent("update.zip")
        try fm.moveItem(at: tmp, to: zipURL)
        func fail(_ m: String) -> Error { try? fm.removeItem(at: stageDir); return UpdateError(m) }

        // Akış halinde SHA-256 (büyük dosyada bellek şişmez)
        let h = try FileHandle(forReadingFrom: zipURL)
        var hasher = SHA256()
        while true {
            let chunk = h.readData(ofLength: 4 * 1024 * 1024)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        try? h.close()
        let actual = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard actual == expectedSHA256.lowercased() else { throw fail("SHA-256") }

        // Zip-Slip: girdiler tek bir .app altında ve göreli olmalı
        let list = run("/usr/bin/zipinfo", ["-1", zipURL.path])
        guard list.status == 0 else { throw fail("zipinfo") }
        let entries = list.out.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.hasPrefix("__MACOSX/") }
        guard let top = entries.first?.split(separator: "/").first.map(String.init), top.hasSuffix(".app") else { throw fail(".app") }
        for e in entries where e.hasPrefix("/") || e.split(separator: "/").contains("..") || !(e == top || e.hasPrefix(top + "/")) {
            throw fail("Zip-Slip: \(e)")
        }
        let x = stageDir.appendingPathComponent("x", isDirectory: true)
        try fm.createDirectory(at: x, withIntermediateDirectories: true)
        guard run("/usr/bin/ditto", ["-x", "-k", zipURL.path, x.path]).status == 0 else { throw fail("ditto") }
        let newApp = x.appendingPathComponent(top)
        guard let nb = Bundle(url: newApp), nb.bundleIdentifier == Bundle.main.bundleIdentifier else { throw fail("Bundle ID") }
        let nv = nb.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard nv == version, isNewer(nv, than: currentVersion) else { throw fail("version \(nv)") }
        guard run("/usr/bin/codesign", ["--verify", "--deep", "--strict", newApp.path]).status == 0 else { throw fail("codesign") }
        try? fm.removeItem(at: zipURL)
        return (newApp, stageDir, version)
    }

    /// Kullanıcı 2 dakikadır klavye/fare kullanmıyorsa hazır güncelleme sessizce kurulur ve uygulama yeniden açılır.
    private func applyIfUserIdle() {
        guard staged != nil, !isApplying else { return }
        let idle = min(
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved),
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        )
        if idle >= 120 { applyStaged(relaunch: true) }
    }

    /// Uygulama kapanırken hazır güncelleme varsa yeniden açmadan kurulur.
    func applyStagedOnQuit() {
        guard staged != nil, !isApplying else { return }
        applyStaged(relaunch: false, terminate: false)
    }

    /// Eski sürüm .bak olarak tutulur; yeni sürüm yerleşmezse geri alınır (H1).
    func applyStaged(relaunch: Bool, terminate: Bool = true) {
        let lang = DisplayAutomationManager.shared.lang
        guard let staged, !isApplying else { return }
        let target = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path),
              !target.path.hasPrefix("/Volumes/"), !target.path.contains("/AppTranslocation/") else {
            errorMessage = lang.t("Uygulama yazılabilir bir klasörde değil (DMG veya İndirilenler). Lütfen Uygulamalar klasörüne taşıyın.",
                                  "The app is not in a writable folder (DMG/Downloads). Please move it to Applications.")
            return
        }
        isApplying = true
        do {
            try UpdateExchange.schedule(staged.app, version: staged.version, relaunch: relaunch)
            self.staged = nil
            statusMessage = lang.t("✓ v\(staged.version) kuruluyor…", "✓ Installing v\(staged.version)…")
            if terminate { NSApp.terminate(nil) }
        } catch {
            isApplying = false
            errorMessage = error.localizedDescription
        }
    }

    /// Ayarlar'daki "İndir ve Kur" düğmesi: hazırsa hemen kurar, değilse indirip kurar.
    func downloadAndOpenUpdate() {
        if staged != nil { applyStaged(relaunch: true) } else { checkForUpdates(interactive: true) }
    }
}

// MARK: - Tab: Çökme & Destek

struct CrashFeedbackSettingsTab: View {
    @ObservedObject private var manager = DisplayAutomationManager.shared
    @ObservedObject private var crashManager = CrashFeedbackManager.shared
    @ObservedObject private var updater = NotchUpdateManager.shared
    @State private var axTrusted: Bool = MediaKeyEngine.shared.isAccessibilityTrusted
    @State private var userNote: String = ""
    @State private var statusBanner: String? = nil

    var body: some View {
        let lang = manager.lang
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Uygulama Güncellemeleri Kartı (SHA-256 Doğrulamalı)
                HStack(spacing: 12) {
                    Image(systemName: updater.hasUpdate ? "arrow.down.circle.fill" : "checkmark.seal.fill")
                        .font(.system(size: 26))
                        .foregroundColor(updater.hasUpdate ? .accentColor : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(lang.t("Uygulama Güncellemeleri", "App Updates"))
                                .font(.headline)
                            Text("v\(updater.currentVersion)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.18))
                                .foregroundColor(.accentColor)
                                .clipShape(Capsule())
                        }
                        if let err = updater.errorMessage {
                            Text(err).font(.caption).foregroundColor(.red)
                        } else if let msg = updater.statusMessage {
                            Text(msg).font(.caption).foregroundColor(updater.hasUpdate ? .accentColor : .secondary)
                        } else {
                            Text(lang.t(
                                "GitHub Releases üzerinden SHA-256 doğrulamalı otomatik güncelleme kontrolü.",
                                "SHA-256 verified automatic update checks via GitHub Releases."
                            ))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    Spacer()
                    if updater.hasUpdate {
                        Button(updater.isDownloading ? lang.t("İndiriliyor…", "Downloading…") : lang.t("v\(updater.latestVersion) İndir ve Kur", "Download v\(updater.latestVersion)")) {
                            updater.downloadAndOpenUpdate()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(updater.isDownloading)
                    } else {
                        Button(updater.isChecking ? lang.t("Kontrol Ediliyor…", "Checking…") : lang.t("Güncellemeleri Kontrol Et", "Check for Updates")) {
                            updater.checkForUpdates(interactive: true)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(updater.isChecking)
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 14)

                // H6: Erişilebilirlik izni durumu ve tek tık izin rehberi (medya/parlaklık tuşları için şart)
                HStack(spacing: 12) {
                    Image(systemName: axTrusted ? "keyboard.badge.ellipsis" : "exclamationmark.triangle.fill")
                        .font(.system(size: 26))
                        .foregroundColor(axTrusted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.t("Klavye Tuşları (Erişilebilirlik İzni)", "Keyboard Keys (Accessibility Permission)"))
                            .font(.headline)
                        Text(axTrusted
                             ? lang.t("İzin verildi: parlaklık ve ses tuşları NotchDisplay ile çalışıyor.", "Granted: brightness and volume keys work with NotchDisplay.")
                             : lang.t("İzin yok: parlaklık/ses tuşları çalışmaz. Sistem Ayarları > Gizlilik ve Güvenlik > Erişilebilirlik'ten NotchDisplay'i açın.", "Not granted: brightness/volume keys won't work. Enable NotchDisplay in System Settings > Privacy & Security > Accessibility."))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if !axTrusted {
                        Button(lang.t("İzin Ver", "Grant Access")) {
                            MediaKeyEngine.shared.requestAccessibilityPermission()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 14)
                .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
                    let now = MediaKeyEngine.shared.isAccessibilityTrusted
                    if now != axTrusted { axTrusted = now }
                }

                HStack(spacing: 12) {
                    Image(systemName: crashManager.hasCrashLog ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                        .font(.system(size: 26))
                        .foregroundColor(crashManager.hasCrashLog ? .orange : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(lang.t("Geri Bildirim & Çökme Raporu", "Feedback & Crash Report"))
                                .font(.headline)
                            Text(crashManager.hasCrashLog ? lang.t("Çökme Kaydı Var", "Crash Log Found") : lang.t("Sistem Stabil", "System Healthy"))
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background((crashManager.hasCrashLog ? Color.orange : Color.green).opacity(0.18))
                                .foregroundColor(crashManager.hasCrashLog ? .orange : .green)
                                .clipShape(Capsule())
                        }
                        Text(lang.t(
                            "Kişisel yollar otomatik maskelenir. Hata veya önerini aşağıya yazıp tek tıkla raporlayabilirsin.",
                            "Personal paths are automatically masked. Write your bug or suggestion below and report with one click."
                        ))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(lang.t("Yenile", "Refresh")) {
                        crashManager.refreshAsync()
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 14)

                VStack(alignment: .leading, spacing: 8) {
                    Text(lang.t("Geri Bildirim / Hata Açıklaması", "Feedback / Bug Description"))
                        .font(.subheadline.bold())
                    TextEditor(text: $userNote)
                        .font(.callout)
                        .frame(height: 76)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.7))
                }
                .padding(14)
                .glassCard(cornerRadius: 14)

                HStack(spacing: 10) {
                    Button(lang.t("Log Dışa Aktar (.txt)", "Export Log (.txt)")) {
                        crashManager.exportReportPanel(userNote: userNote)
                        statusBanner = lang.t("Rapor dışa aktarma penceresi açıldı.", "Report export dialog opened.")
                    }
                    Button(lang.t("Sistem & Hata Özetini Kopyala", "Copy System Summary")) {
                        crashManager.copySummaryToPasteboard(userNote: userNote)
                        statusBanner = lang.t("Tanılama özeti panoya kopyalandı.", "Diagnostic summary copied to clipboard.")
                    }
                    Button(lang.t("GitHub'da Hata / Çökme Bildir", "Report on GitHub")) {
                        crashManager.openGitHubIssue(userNote: userNote)
                        statusBanner = lang.t("GitHub Issue sayfası açıldı.", "GitHub Issue page opened.")
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                    if crashManager.hasCrashLog {
                        Button(lang.t("Kaydı Temizle", "Clear Log"), role: .destructive) {
                            crashManager.clearCrashLog()
                            statusBanner = lang.t("Çökme kaydı temizlendi.", "Crash log cleared.")
                        }
                    }
                }

                if let banner = statusBanner {
                    Text(banner)
                        .font(.caption)
                        .foregroundColor(.accentColor)
                }

            }
            .padding(18)
        }
        .onAppear {
            crashManager.refreshAsync()
        }
    }
}

// MARK: - Tab 5: Hakkında

struct AboutSettingsTab: View {
    @ObservedObject private var manager = DisplayAutomationManager.shared
    @ObservedObject private var updater = NotchUpdateManager.shared

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    var body: some View {
        let lang = manager.lang
        VStack(spacing: 14) {
            Spacer()
            Group {
                if let appIcon = NSApp.applicationIconImage {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 88, height: 88)
                        .shadow(color: .black.opacity(0.28), radius: 12, x: 0, y: 5)
                } else {
                    PrismEmblemView(size: 64)
                }
            }

            Text("NotchDisplay")
                .font(.title.bold())
            Text(lang.t("Sürüm v\(appVersion) — Dinamik Çentik & Monitör Kontrolü", "Version v\(appVersion) — Dynamic Notch & Monitor Control"))
                .font(.callout)
                .foregroundColor(.secondary)
            Text(lang.t(
                "Dinamik Çentik Merkezi (Evrensel Medya, Takvim, AirDrop Dosya Rafı), Göz Sağlığı Beyaz Kısma, Donanım DDC/CI parlaklık/kontrast kontrolü ve otomatik monitör kuralları.",
                "Dynamic Notch Hub (Universal Media, Calendar, AirDrop File Tray), Eye Comfort White Dimming, Hardware DDC/CI brightness/contrast control, and automatic monitor rules."
            ))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: 10) {
                if updater.hasUpdate {
                    Button(updater.isDownloading ? lang.t("İndiriliyor…", "Downloading…") : lang.t("v\(updater.latestVersion) İndir ve Kur", "Download v\(updater.latestVersion)")) {
                        updater.downloadAndOpenUpdate()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(updater.isDownloading)
                } else {
                    Button(updater.isChecking ? lang.t("Kontrol Ediliyor…", "Checking…") : lang.t("Güncellemeleri Kontrol Et", "Check for Updates")) {
                        updater.checkForUpdates(interactive: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(updater.isChecking)
                }
            }
            if let msg = updater.errorMessage ?? updater.statusMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundColor(updater.errorMessage != nil ? .red : .secondary)
            }
            Spacer()
        }
        .padding(24)
    }
}

// MARK: - Target Picker & Rule Editor Sheet

struct TargetPicker: View {
    @ObservedObject private var manager = DisplayAutomationManager.shared
    @Binding var selection: ColorTarget
    let referenceModes: [String]
    let iccProfiles: [ICCProfileInfo]

    var body: some View {
        let lang = manager.lang
        Picker("", selection: $selection) {
            Text(lang.t("Değiştirme", "Do Not Change")).tag(ColorTarget.none)

            if !referenceModes.isEmpty {
                Section(lang.t("Apple Referans Modları", "Apple Reference Modes")) {
                    ForEach(referenceModes, id: \.self) { mode in
                        Text(lang.localizeSystemName(mode)).tag(ColorTarget(type: .referenceMode, value: mode, displayName: mode))
                    }
                }
            }

            if !iccProfiles.isEmpty {
                Section(lang.t("ColorSync RGB Profilleri", "ColorSync RGB Profiles")) {
                    ForEach(iccProfiles) { profile in
                        Text(lang.localizeSystemName(profile.name)).tag(ColorTarget(type: .iccProfile, value: profile.id, displayName: profile.name))
                    }
                }
            }
        }
        .labelsHidden()
    }
}

struct RuleEditorSheet: View {
    @ObservedObject var manager: DisplayAutomationManager
    let existingRule: MonitorRule?
    @Binding var isPresented: Bool

    @State private var ruleName: String = ""
    @State private var selectedMonitorKey: String = MonitorRule.anyExternalKey
    @State private var builtInTarget: ColorTarget = .none
    @State private var externalTarget: ColorTarget = .none

    @State private var setBuiltInBrightness = false
    @State private var builtInBrightness: Double = 0.7
    @State private var setExternalBrightness = false
    @State private var externalBrightness: Double = 0.7

    @State private var selectedAudioUID: String = ""
    @State private var setAudioVolume = false
    @State private var audioVolume: Double = 0.5

    private var externalDisplays: [DisplayInfo] {
        manager.displays.filter { !$0.isBuiltIn }
    }

    private var builtInDisplay: DisplayInfo? {
        manager.displays.first(where: { $0.isBuiltIn })
    }

    private var selectedExternalDisplay: DisplayInfo? {
        externalDisplays.first(where: { $0.uniqueKey == selectedMonitorKey })
    }

    private var hasAnyAction: Bool {
        builtInTarget.type != .none
            || externalTarget.type != .none
            || setBuiltInBrightness
            || setExternalBrightness
            || !selectedAudioUID.isEmpty
            || setAudioVolume
    }

    var body: some View {
        let lang = manager.lang
        VStack(alignment: .leading, spacing: 14) {
            Text(existingRule == nil ? lang.t("Yeni Monitör Kuralı", "New Monitor Rule") : lang.t("Monitör Kuralını Düzenle", "Edit Monitor Rule"))
                .font(.title3.bold())

            TextField(lang.t("Kural Adı (örn: Stüdyo / Kurgu Masası)", "Rule Name (e.g., Studio / Editing Desk)"), text: $ruleName)

            Picker(lang.t("Tetikleyici Monitör:", "Trigger Monitor:"), selection: $selectedMonitorKey) {
                Text(lang.t("Herhangi Bir Harici Monitör", "Any External Monitor")).tag(MonitorRule.anyExternalKey)
                ForEach(externalDisplays) { ext in
                    Text("\(ext.name) \(lang.t("(Bağlı)", "(Connected)"))").tag(ext.uniqueKey)
                }
                if let existing = existingRule,
                   existing.monitorKey != MonitorRule.anyExternalKey,
                   !externalDisplays.contains(where: { $0.uniqueKey == existing.monitorKey }) {
                    Text("\(existing.monitorDisplayName) \(lang.t("(Bağlı Değil)", "(Disconnected)"))").tag(existing.monitorKey)
                }
            }

            Divider()

            HStack {
                Text(lang.t("MacBook Referans Modu:", "MacBook Reference Mode:"))
                Spacer()
                TargetPicker(
                    selection: $builtInTarget,
                    referenceModes: builtInDisplay?.availableReferenceModes ?? [],
                    iccProfiles: manager.iccProfiles
                )
                .frame(width: 260)
            }

            HStack {
                Text(lang.t("Harici Monitör Profili:", "External Monitor Profile:"))
                Spacer()
                TargetPicker(
                    selection: $externalTarget,
                    referenceModes: selectedExternalDisplay?.availableReferenceModes ?? [],
                    iccProfiles: manager.iccProfiles
                )
                .frame(width: 260)
            }

            Divider()

            HStack {
                Toggle(lang.t("MacBook parlaklığı:", "MacBook brightness:"), isOn: $setBuiltInBrightness)
                Spacer()
                Slider(value: $builtInBrightness, in: 0.1...1.0)
                    .frame(width: 190)
                    .disabled(!setBuiltInBrightness)
                Text("\(Int(builtInBrightness * 100))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34)
            }

            HStack {
                Toggle(lang.t("Harici monitör parlaklığı:", "External monitor brightness:"), isOn: $setExternalBrightness)
                Spacer()
                Slider(value: $externalBrightness, in: 0.1...1.0)
                    .frame(width: 190)
                    .disabled(!setExternalBrightness)
                Text("\(Int(externalBrightness * 100))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34)
            }

            Divider()

            HStack {
                Text(lang.t("Ses Çıkış Kanalı:", "Audio Output Channel:"))
                Spacer()
                Picker("", selection: $selectedAudioUID) {
                    Text(lang.t("Değiştirme", "Do Not Change")).tag("")
                    ForEach(manager.audioDevices) { dev in
                        Text(dev.name).tag(dev.uid)
                    }
                }
                .labelsHidden()
                .frame(width: 260)
            }

            HStack {
                Toggle(lang.t("Ses seviyesi:", "Audio volume:"), isOn: $setAudioVolume)
                Spacer()
                Slider(value: $audioVolume, in: 0.0...1.0)
                    .frame(width: 190)
                    .disabled(!setAudioVolume)
                Text("\(Int(audioVolume * 100))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34)
            }

            HStack {
                Spacer()
                Button(lang.t("İptal", "Cancel")) {
                    isPresented = false
                }
                Button(lang.t("Kaydet ve Uygula", "Save & Apply")) {
                    let monitorLabel = selectedExternalDisplay?.name
                        ?? (existingRule?.monitorKey == selectedMonitorKey ? existingRule?.monitorDisplayName : nil)
                        ?? lang.t("Herhangi Bir Harici Monitör", "Any External Monitor")
                    let finalName = ruleName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? monitorLabel
                        : ruleName
                    let saved = MonitorRule(
                        id: existingRule?.id ?? UUID(),
                        name: finalName,
                        monitorKey: selectedMonitorKey,
                        monitorDisplayName: monitorLabel,
                        builtInTargetOnConnect: builtInTarget,
                        externalTargetOnConnect: externalTarget,
                        builtInBrightnessOnConnect: setBuiltInBrightness ? builtInBrightness : nil,
                        externalBrightnessOnConnect: setExternalBrightness ? externalBrightness : nil,
                        audioOutputUIDOnConnect: selectedAudioUID.isEmpty ? nil : selectedAudioUID,
                        audioVolumeOnConnect: setAudioVolume ? audioVolume : nil,
                        isEnabled: existingRule?.isEnabled ?? true
                    )
                    manager.upsertRule(saved)
                    manager.evaluateAndApply(force: true, reason: existingRule == nil ? lang.t("Yeni kural eklendi", "New rule added") : lang.t("Kural güncellendi", "Rule updated"))
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(!hasAnyAction)
            }
            .padding(.top, 6)
        }
        .padding(20)
        .frame(width: 540)
        .onAppear {
            guard let r = existingRule else { return }
            ruleName = r.name
            selectedMonitorKey = r.monitorKey
            builtInTarget = r.builtInTargetOnConnect
            externalTarget = r.externalTargetOnConnect
            if let b = r.builtInBrightnessOnConnect {
                setBuiltInBrightness = true
                builtInBrightness = b
            }
            if let e = r.externalBrightnessOnConnect {
                setExternalBrightness = true
                externalBrightness = e
            }
            selectedAudioUID = r.audioOutputUIDOnConnect ?? ""
            if let v = r.audioVolumeOnConnect {
                setAudioVolume = true
                audioVolume = v
            }
        }
    }
}

// The helper runs from this bundle before AppKit starts. It rechecks the candidate after the original process exits.
enum UpdateExchange {
    private static let fm = FileManager.default
    private static var target: URL { Bundle.main.bundleURL }
    private static var backup: URL {
        target.deletingLastPathComponent().appendingPathComponent("." + target.lastPathComponent + ".previous")
    }
    private static var logDirectory: URL {
        fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/" + (Bundle.main.bundleIdentifier ?? "OER"))
    }

    static func log(_ message: String) {
        try? fm.createDirectory(at: logDirectory, withIntermediateDirectories: true)
        let url = logDirectory.appendingPathComponent("updater.log")
        let line = Data("\(Date()) \(message)\n".utf8)
        if let file = try? FileHandle(forWritingTo: url) {
            defer { try? file.close() }
            file.seekToEndOfFile()
            file.write(line)
        } else { try? line.write(to: url) }
    }

    static func confirmStartup() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--oer-health"), index + 1 < args.count,
              let token = UUID(uuidString: args[index + 1]) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            try? version.write(to: logDirectory.appendingPathComponent(token.uuidString), atomically: true, encoding: .utf8)
        }
    }

    private static func executableDigest(_ url: URL) throws -> String {
        let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
        return Data(SHA256.hash(data: bytes)).base64EncodedString()
    }

    static func schedule(_ next: URL, version: String, relaunch: Bool) throws {
        guard let executable = Bundle(url: next)?.executableURL else { throw CocoaError(.fileNoSuchFile) }
        let digest = try executableDigest(executable)
        let child = Process()
        child.executableURL = Bundle.main.executableURL
        child.arguments = ["--oer-exchange", String(getpid()), next.path, version, relaunch ? "1" : "0", digest]
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        try child.run()
        log("Scheduled \(version)")
    }

    private static func openApp(_ token: UUID) -> Bool {
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-g", "-n", target.path, "--args", "--oer-health", token.uuidString]
        do { try open.run() } catch { return false }
        open.waitUntilExit()
        return open.terminationStatus == 0
    }

    static func runIfRequested() {
        let args = CommandLine.arguments
        guard args.dropFirst().first == "--oer-exchange" else { return }
        guard args.count == 7, let pid = Int32(args[2]), pid > 1 else { exit(1) }
        let next = URL(fileURLWithPath: args[3])
        let version = args[4]
        for _ in 0..<300 {
            if kill(pid, 0) != 0 { break }
            usleep(200000)
        }
        guard kill(pid, 0) != 0, errno == ESRCH else { log("Exit timeout"); exit(1) }
        guard let bundle = Bundle(url: next), next.pathExtension == "app",
              let executable = bundle.executableURL, (try? executableDigest(executable)) == args[6],
              bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
              bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version,
              let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
              version.compare(current, options: .numeric) == .orderedDescending else {
            log("Identity mismatch"); exit(1)
        }
        let verify = Process()
        verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verify.arguments = ["--verify", "--deep", "--strict", next.path]
        do { try verify.run() } catch { log(error.localizedDescription); exit(1) }
        verify.waitUntilExit()
        guard verify.terminationStatus == 0,
              renamex_np(next.path, target.path, UInt32(RENAME_SWAP)) == 0 else {
            log("Exchange failed \(errno)")
            if args[5] == "1" { _ = openApp(UUID()) }
            exit(1)
        }
        log("Installed \(version)")
        if args[5] == "1" {
            let token = UUID()
            let marker = logDirectory.appendingPathComponent(token.uuidString)
            if openApp(token) {
                for _ in 0..<240 {
                    if (try? String(contentsOf: marker, encoding: .utf8)) == version {
                        try? fm.removeItem(at: marker)
                        try? fm.removeItem(at: next)
                        log("Startup confirmed \(version)")
                        exit(0)
                    }
                    usleep(250000)
                }
            }
            if renamex_np(next.path, target.path, UInt32(RENAME_SWAP)) == 0 {
                log("Rolled back \(version)")
                _ = openApp(UUID())
            } else { log("Recovery copy at \(next.path)") }
            exit(1)
        }
        // Normal quit must stay closed. Preserve the previous build for recovery.
        do {
            let saved = backup
            if fm.fileExists(atPath: saved.path) {
                guard Bundle(url: saved)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
                    log("Backup conflict, previous build at \(next.path)")
                    exit(0)
                }
                guard renamex_np(next.path, saved.path, UInt32(RENAME_SWAP)) == 0 else {
                    log("Previous build at \(next.path)")
                    exit(0)
                }
            } else {
                try fm.moveItem(at: next, to: saved)
            }
            log("Previous build at \(saved.path)")
        } catch { log("Previous build at \(next.path)") }
        exit(0)
    }
}
