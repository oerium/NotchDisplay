import Cocoa
import SwiftUI

// MARK: - Main Entry Point

@main
struct MonitorStudyoMain {
    static func main() {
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
        print("=== Monitör Stüdyo — Ekran & Ses Tanılama ===")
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
}

// MARK: - Custom Minimalist Prism Menu Bar Icon

private func makePrismMenuBarImage() -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size, flipped: false) { _ in
        NSColor.labelColor.setStroke()
        NSColor.labelColor.setFill()

        // Geometrik prizma üçgeni
        let prism = NSBezierPath()
        prism.move(to: NSPoint(x: 9.0, y: 15.2))
        prism.line(to: NSPoint(x: 2.8, y: 3.6))
        prism.line(to: NSPoint(x: 15.2, y: 3.6))
        prism.close()
        prism.lineWidth = 1.65
        prism.lineJoinStyle = .round
        prism.stroke()

        // Prizma iç ışık kırılma çizgisi
        let facet = NSBezierPath()
        facet.move(to: NSPoint(x: 9.0, y: 14.8))
        facet.line(to: NSPoint(x: 10.6, y: 3.8))
        facet.lineWidth = 1.2
        facet.stroke()

        // Prizmadan çıkan ince ışık huzmesi
        let ray = NSBezierPath()
        ray.move(to: NSPoint(x: 12.6, y: 9.2))
        ray.line(to: NSPoint(x: 16.5, y: 10.6))
        ray.lineWidth = 1.3
        ray.lineCapStyle = .round
        ray.stroke()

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
        MediaKeyEngine.shared.start()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "com.monitorstudyo.statusitem"
        item.isVisible = true
        if let button = item.button {
            button.image = makePrismMenuBarImage()
            button.imagePosition = .imageOnly
            button.toolTip = "Monitör Stüdyo"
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
        manager.scheduleReevaluation(reason: "Uygulama başlatıldı", delay: 0.8)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "Monitör Stüdyo")
        let settingsItem = NSMenuItem(title: "Ayarlar…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(NSMenuItem(title: "Monitör Stüdyo'dan Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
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
        removeGlobalClickMonitor()
        manager.flushConfigNow()
        MediaKeyEngine.shared.stop()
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
        window.title = "Monitör Stüdyo"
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
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: PreferencesWindowView(manager: manager))
        let window = NSWindow(contentViewController: hosting)
        window.title = "Monitör Stüdyo — Ayarlar"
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
            Image(systemName: "triangle")
                .font(.system(size: size, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, theme.swiftUIColor.opacity(0.92), theme.secondarySwiftUIColor.opacity(0.88)],
                        startPoint: .top,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.42, weight: .medium))
                .foregroundColor(.white.opacity(0.92))
                .offset(x: size * 0.34, y: -size * 0.14)
        }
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

    private var visibleDisplays: [DisplayInfo] {
        let externals = manager.displays.filter { !$0.isBuiltIn }
        let builtIns = manager.config.menuPrefs.showBuiltInDisplay
            ? manager.displays.filter { $0.isBuiltIn }
            : []
        return externals + builtIns
    }

    var body: some View {
        let lang = manager.lang
        let accent = manager.config.accentTheme.swiftUIColor
        VStack(alignment: .leading, spacing: 11) {
            // Üst Minimalist Cam Başlık
            HStack(spacing: 6) {
                PrismEmblemView(size: 15)
                Text("Monitör Stüdyo")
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
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(manager.config.autoSwitchEnabled ? accent : Color.secondary.opacity(0.45))
                            .frame(width: 6, height: 6)
                        Text(manager.config.autoSwitchEnabled ? lang.t("Otomatik", "Auto") : lang.t("Manuel", "Manual"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.primary.opacity(0.85))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .help(lang.t("Otomatik referans geçişini aç/kapat", "Toggle automatic reference switching"))
            }
            .padding(.horizontal, 3)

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

struct GlassDisplayCard: View {
    let display: DisplayInfo
    @ObservedObject var manager: DisplayAutomationManager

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
        if display.supportsReferenceModes {
            return display.activeReferenceMode ?? "Referans"
        }
        return display.activeICCProfileName ?? "Varsayılan"
    }

    private var subtitleTag: String {
        let base = display.isBuiltIn ? "Dahili" : (mode == .ddcHardware ? "DDC" : "Harici")
        return display.isHiDPI ? "\(base) • HiDPI" : base
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(display.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary.opacity(0.92))
                        .lineLimit(1)
                    Text(subtitleTag)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.secondary)
                }

                Spacer()

                if manager.config.menuPrefs.showReferenceModePicker {
                    Menu {
                        if display.supportsReferenceModes {
                            ForEach(display.availableReferenceModes, id: \.self) { refName in
                                Button {
                                    manager.applyManualTarget(
                                        ColorTarget(type: .referenceMode, value: refName, displayName: refName),
                                        to: display
                                    )
                                } label: {
                                    if refName == display.activeReferenceMode {
                                        Label(refName, systemImage: "checkmark")
                                    } else {
                                        Text(refName)
                                    }
                                }
                            }
                        } else {
                            ForEach(manager.iccProfiles.prefix(20)) { profile in
                                Button {
                                    manager.applyManualTarget(
                                        ColorTarget(type: .iccProfile, value: profile.id, displayName: profile.name),
                                        to: display
                                    )
                                } label: {
                                    if profile.name == display.activeICCProfileName {
                                        Label(profile.name, systemImage: "checkmark")
                                    } else {
                                        Text(profile.name)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "triangle")
                                .font(.system(size: 8.5, weight: .medium))
                            Text(currentReferenceLabel)
                                .font(.system(size: 10, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65))
                    }
                    .menuStyle(.borderlessButton)
                    .frame(maxWidth: 162, alignment: .trailing)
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
                    isDisabled: isBrightnessLocked || isGammaProtected,
                    disabledHint: isBrightnessLocked
                        ? "Seçili referans modunda parlaklık kilitli."
                        : "Renk koruması aktif (DDC/CI gerekli)."
                ) { newVal in
                    manager.setBrightness(newVal, for: display)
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

            // Ekran bazlı Beyaz Kısma (Yüksek Eşikli Highlight Roll-Off + Modlar)
            VStack(alignment: .leading, spacing: 6) {
                let profile = manager.whiteDimmingProfile(for: display)
                HStack(spacing: 6) {
                    Image(systemName: "sun.haze")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(profile.enabled ? .accentColor : .secondary)
                        .frame(width: 20, height: 18)

                    Text("Beyaz Kısma")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.primary.opacity(0.86))

                    Spacer()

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
                                        Label(preset.rawValue, systemImage: "checkmark")
                                    } else {
                                        Text(preset.rawValue)
                                    }
                                }
                            }
                        } label: {
                            Text(profile.preset.rawValue)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.primary.opacity(0.86))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }

                    Button {
                        var updated = profile
                        updated.enabled.toggle()
                        manager.updateWhiteDimmingProfile(updated, for: display)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(profile.enabled ? Color.accentColor : Color.secondary.opacity(0.4))
                                .frame(width: 5.5, height: 5.5)
                            Text(profile.enabled ? "Açık" : "Kapalı")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(profile.enabled ? .primary : .secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(profile.enabled ? 0.13 : 0.06)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(profile.enabled ? 0.24 : 0.12), lineWidth: 0.65))
                    }
                    .buttonStyle(.plain)
                    .help("Koyu alanlara ve metin netliğine dokunmadan sadece parlak beyazları yumuşatır")
                }

                if profile.enabled {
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
                    .help("Beyaz kısma şiddeti")

                    if profile.preset == .custom {
                        let normDim = max(0, min(1, profile.overallDim / 0.50))
                        GlassSlimSlider(
                            value: Binding(
                                get: { normDim },
                                set: {
                                    var updated = profile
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
                            updated.overallDim = newNorm * 0.50
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help("Genel Parlaklık Düşüşü: Ekranın genel parlaklığını ek %50'ye kadar azaltır")

                        GlassSlimSlider(
                            value: Binding(
                                get: { profile.clarity },
                                set: {
                                    var updated = profile
                                    updated.clarity = $0
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "sparkles",
                            showPercentage: false,
                            valueLabel: "N:\(Int((profile.clarity * 100).rounded()))%",
                            tintColor: .green.opacity(0.85)
                        ) { newClarity in
                            var updated = profile
                            updated.clarity = newClarity
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help("Netlik: Koyu metin ve kenar keskinliğini artırır")

                        let minT = 0.45
                        let maxT = 0.90
                        let normT = max(0, min(1, (profile.threshold - minT) / (maxT - minT)))
                        GlassSlimSlider(
                            value: Binding(
                                get: { normT },
                                set: {
                                    var updated = profile
                                    updated.threshold = minT + $0 * (maxT - minT)
                                    manager.updateWhiteDimmingProfile(updated, for: display)
                                }
                            ),
                            iconName: "scope",
                            showPercentage: false,
                            valueLabel: "E:\(Int((profile.threshold * 100).rounded()))%",
                            tintColor: .cyan.opacity(0.85)
                        ) { newNorm in
                            var updated = profile
                            updated.threshold = minT + newNorm * (maxT - minT)
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help("Eşik: Hangi parlaklık seviyesinden itibaren beyaz kısılacağını belirler")

                        let normW = max(0, min(1, (profile.warmth + 1.0) / 2.0))
                        let warmthText = profile.warmth > 0.12 ? "Sıcak" : (profile.warmth < -0.12 ? "Serin" : "Nötr")
                        GlassSlimSlider(
                            value: Binding(
                                get: { normW },
                                set: {
                                    var updated = profile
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
                            let raw = (newNorm * 2.0) - 1.0
                            updated.warmth = abs(raw) < 0.08 ? 0.0 : raw
                            manager.updateWhiteDimmingProfile(updated, for: display)
                        }
                        .help("Beyaz Tonu: Yalnızca parlak beyazları serin, nötr veya sıcak kağıt tonuna dengeler")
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
        manager.audioDevices.first(where: { $0.id == manager.activeAudioDeviceID })?.name ?? "Ses Çıkışı"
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
                Text("Ses")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.92))

                Spacer()

                if manager.config.menuPrefs.showAudioChannelPicker {
                    Menu {
                        ForEach(manager.audioDevices) { device in
                            Button {
                                manager.selectAudioDevice(device)
                            } label: {
                                if device.id == manager.activeAudioDeviceID {
                                    Label(device.name, systemImage: "checkmark")
                                } else {
                                    Text(device.name)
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
                        set: { manager.masterVolume = $0 }
                    ),
                    iconName: volumeIconName,
                    showPercentage: true,
                    onIconTap: {
                        manager.toggleMute()
                    }
                ) { newVal in
                    manager.setMasterVolume(newVal)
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
                                Text("Göz Sağlığı İçin Uygun Mod")
                                    .font(.headline)
                                if manager.isWhiteDimmingTemporarilyPaused, let appName = manager.pausedAppName {
                                    Text("\(appName) aktif — duraklatıldı")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.20))
                                        .foregroundColor(.orange)
                                        .clipShape(Capsule())
                                }
                            }
                            Text("Parlak beyazları güçlü şekilde aşağı çekerken metin ve kenar netliğini S-eğrisiyle artırır. After Effects ve Premiere Pro dışında tüm uygulamalarda geçerlidir.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack(spacing: 10) {
                        Button("Göz Sağlığı Modu Uygula") {
                            manager.applyEyeHealthPresetToAll(.eyeHealth)
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Gece / Okuma (Daha Koyu)") {
                            manager.applyEyeHealthPresetToAll(.nightReading)
                        }

                        Button("Kapat") {
                            manager.disableWhiteDimmingAll()
                        }
                        Spacer()
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 14)

                // Ekran Bazlı İnce Ayar
                VStack(alignment: .leading, spacing: 10) {
                    Text("Ekran Bazlı Göz Konforu & Netlik")
                        .font(.headline)

                    ForEach(manager.displays) { display in
                        let profile = manager.whiteDimmingProfile(for: display)
                        let resolved = profile.resolvedParams()
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(display.name)
                                        .font(.subheadline.bold())
                                    Text(display.isBuiltIn ? "Dahili Ekran" : "Harici Monitör")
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
                                        Text(p.rawValue).tag(p)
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
                                    Text("Beyaz Kısma")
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
                                    Text("Parlaklık Düşüşü")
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
                                    Text("Netlik (Keskinlik)")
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
                                    Text("Kısma Eşiği")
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
                                    Text("Beyaz Tonu")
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
                                    Text(w > 0.12 ? "Sıcak" : (w < -0.12 ? "Serin" : "Nötr"))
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
                    Text("Akıllı İstisnalar & Göz Dinlendirme")
                        .font(.headline)

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("After Effects ve Premiere Pro aktifken bu kuralı otomatik duraklat", isOn: Binding(
                            get: { manager.config.pauseWhiteDimmingInCreativeApps },
                            set: {
                                manager.config.pauseWhiteDimmingInCreativeApps = $0
                                manager.saveConfig()
                                manager.updateWhiteDimmingSuspension()
                            }
                        ))

                        Divider()

                        HStack {
                            Toggle("20-20-20 Göz Dinlendirme Hatırlatıcısı (her 20 dk'da 20 sn uzağa bak)", isOn: Binding(
                                get: { manager.config.eyeRestReminderEnabled },
                                set: {
                                    manager.config.eyeRestReminderEnabled = $0
                                    manager.saveConfig()
                                    manager.updateEyeRestTimer()
                                }
                            ))
                            Spacer()
                            Button("Test Et") {
                                OSDHUDController.shared.showEyeRestReminder()
                            }
                        }
                    }
                    .padding(12)
                    .glassCard(cornerRadius: 12)
                }
            }
            .padding(18)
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
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monitör Bağlantı Kuralları")
                        .font(.headline)
                    Text("Harici monitör bağlandığında referans modu, parlaklık ve ses kanalını otomatik ayarlar.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("+ Yeni Kural Ekle") {
                    manager.refreshHardwareState()
                    editingRule = nil
                    showingEditorSheet = true
                }
                .buttonStyle(.borderedProminent)
            }

            if manager.config.rules.isEmpty {
                VStack(spacing: 8) {
                    PrismEmblemView(size: 28)
                    Text("Henüz kural tanımlanmadı")
                        .font(.headline)
                    Text("Monitörünü bağlayıp '+ Yeni Kural Ekle' ile otomatik referans görüntüsü ve ses kuralı oluşturabilirsin.")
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
                                Text("Tetikleyici: \(rule.monitorDisplayName)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                HStack(spacing: 10) {
                                    Text("MacBook: \(rule.builtInTargetOnConnect.displayName)")
                                    Text("Harici: \(rule.externalTargetOnConnect.displayName)")
                                    if let uid = rule.audioOutputUIDOnConnect,
                                       let devName = manager.audioDevices.first(where: { $0.uid == uid })?.name {
                                        Text("Ses: \(devName)")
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
                            .help("Kuralı düzenle")
                            Button(role: .destructive) {
                                manager.deleteRule(id: rule.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Kuralı sil")
                        }
                        .padding(.vertical, 4)
                    }
                }
                .frame(minHeight: 200)
            }

            GroupBox("Son İşlemler") {
                if manager.logs.isEmpty {
                    Text("Henüz kayıt yok.")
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

                Text(lang.t("Donanım çentikli MacBook ekranında bu düzen otomatik uygulanır; çentiksiz harici monitörde aşağıdaki tek parça boyutlar kullanılır.", "Applied automatically on notched MacBook displays; flat external monitors use the single-pill dimensions below."))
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
                    ), in: 22...38, step: 1)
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
                    ), in: 220...420, step: 4)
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

                Toggle(lang.t("Dock'ta uygulama simgesini göster (MacBook çentiği menü simgesini gizlediğinde önerilir)", "Show app icon in Dock (recommended on notched MacBooks)"), isOn: Binding(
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

struct DisplaysSettingsTab: View {
    @ObservedObject var manager: DisplayAutomationManager

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text("Bağlı Ekranlar & Netlik Denetimi")
                        .font(.headline)
                    Spacer()
                    if NightShiftBridge.shared.isAvailable {
                        Button("Night Shift'i Kapat") {
                            manager.disableNightShiftNow()
                        }
                    }
                    Button("Yenile") {
                        manager.refreshHardwareState()
                    }
                }

                ForEach(manager.displays) { display in
                    let mode = manager.controlModes[display.id] ?? (display.isBuiltIn ? .appleNative : .softwareGamma)
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                            .font(.system(size: 34, weight: .light))
                            .foregroundColor(.secondary)
                            .frame(width: 50)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(display.name)
                                    .font(.title3.bold())
                                Spacer()
                                Button("Parlaklığı %75 Yap") {
                                    manager.setBrightness(0.75, for: display)
                                }
                                .disabled(manager.brightnessLockedDisplays.contains(display.id) || manager.isSoftwareGammaBlocked(for: display))
                            }
                            Divider()
                            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                                GridRow {
                                    Text("Tanımlayıcı:").foregroundColor(.secondary)
                                    Text("\(display.id) (\(display.uniqueKey))").font(.caption.monospaced())
                                }
                                GridRow {
                                    Text("Ekran tipi:").foregroundColor(.secondary)
                                    Text(display.isBuiltIn ? "Dahili Ekran" : "Harici Ekran")
                                }
                                GridRow {
                                    Text("Kontrol yöntemi:").foregroundColor(.secondary)
                                    Text(mode.rawValue)
                                }
                                GridRow {
                                    Text("Çözünürlük & Hz:").foregroundColor(.secondary)
                                    HStack(spacing: 6) {
                                        Text("\(display.resolutionSummary) • \(display.refreshRateHz) Hz")
                                        if display.isHiDPI {
                                            Text("En Net")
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
                                    Text("Aktif görüntü:").foregroundColor(.secondary)
                                    Text(display.supportsReferenceModes
                                         ? (display.activeReferenceMode ?? "-")
                                         : (display.activeICCProfileName ?? "-"))
                                }
                            }
                            .font(.callout)

                            if let note = display.qualityNote {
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
    static let githubRepo = "oerium/Monitor-Studyo"
    static let appDisplayName = "Monitör Stüdyo"
    static let maxLogBytes: UInt64 = 1_500_000

    @Published var hasCrashLog: Bool = false
    @Published var crashLogPreview: String = ""
    @Published var appLogPreview: String = ""
    @Published var systemCrashFiles: [String] = []

    private let queue = DispatchQueue(label: "com.monitorstudyo.crashlogger", qos: .utility)
    private var installed = false

    var logsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("MonitorStudyo", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
    }

    var crashLogURL: URL { logsDirectory.appendingPathComponent("crash.log") }
    var appLogURL: URL { logsDirectory.appendingPathComponent("app.log") }

    var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "3.0.0"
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
        panel.title = "Tanılama ve Çökme Raporunu Dışa Aktar"
        panel.nameFieldStringValue = "MonitorStudyo-Rapor-\(Self.fileDateStamp()).txt"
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
            return (lower.contains("monitorstudyo") || lower.contains("monitor_studyo"))
                && (lower.hasSuffix(".ips") || lower.hasSuffix(".crash"))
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

// MARK: - Tab: Çökme & Destek

struct CrashFeedbackSettingsTab: View {
    @ObservedObject private var crashManager = CrashFeedbackManager.shared
    @State private var userNote: String = ""
    @State private var statusBanner: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: crashManager.hasCrashLog ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                        .font(.system(size: 26))
                        .foregroundColor(crashManager.hasCrashLog ? .orange : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text("Geri Bildirim & Çökme Raporu")
                                .font(.headline)
                            Text(crashManager.hasCrashLog ? "Çökme Kaydı Var" : "Sistem Stabil")
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background((crashManager.hasCrashLog ? Color.orange : Color.green).opacity(0.18))
                                .foregroundColor(crashManager.hasCrashLog ? .orange : .green)
                                .clipShape(Capsule())
                        }
                        Text("Kişisel yollar otomatik maskelenir. Hata veya önerini aşağıya yazıp tek tıkla raporlayabilirsin.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Yenile") {
                        crashManager.refreshAsync()
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 14)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Geri Bildirim / Hata Açıklaması")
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
                    Button("Log Dışa Aktar (.txt)") {
                        crashManager.exportReportPanel(userNote: userNote)
                        statusBanner = "Rapor dışa aktarma penceresi açıldı."
                    }
                    Button("Sistem & Hata Özetini Kopyala") {
                        crashManager.copySummaryToPasteboard(userNote: userNote)
                        statusBanner = "Tanılama özeti panoya kopyalandı."
                    }
                    Button("GitHub'da Hata / Çökme Bildir") {
                        crashManager.openGitHubIssue(userNote: userNote)
                        statusBanner = "GitHub Issue sayfası açıldı."
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                    if crashManager.hasCrashLog {
                        Button("Kaydı Temizle", role: .destructive) {
                            crashManager.clearCrashLog()
                            statusBanner = "Çökme kaydı temizlendi."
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
    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "3.0.0"
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.10, green: 0.14, blue: 0.24),
                                Color(red: 0.16, green: 0.12, blue: 0.26)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.38), Color.white.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                    )
                    .frame(width: 82, height: 82)
                    .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 6)

                PrismEmblemView(size: 36)
            }

            Text("Monitör Stüdyo")
                .font(.title.bold())
            Text("Sürüm v\(appVersion) — Dinamik Çentik & Stüdyo")
                .font(.callout)
                .foregroundColor(.secondary)
            Text("Dinamik Çentik Merkezi (Evrensel Medya, Takvim, AirDrop Dosya Rafı), Göz Sağlığı Beyaz Kısma, Donanım DDC/CI parlaklık/kontrast kontrolü ve otomatik monitör kuralları.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Spacer()
        }
        .padding(24)
    }
}

// MARK: - Target Picker & Rule Editor Sheet

struct TargetPicker: View {
    @Binding var selection: ColorTarget
    let referenceModes: [String]
    let iccProfiles: [ICCProfileInfo]

    var body: some View {
        Picker("", selection: $selection) {
            Text("Değiştirme").tag(ColorTarget.none)

            if !referenceModes.isEmpty {
                Section("Apple Referans Modları") {
                    ForEach(referenceModes, id: \.self) { mode in
                        Text(mode).tag(ColorTarget(type: .referenceMode, value: mode, displayName: mode))
                    }
                }
            }

            if !iccProfiles.isEmpty {
                Section("ColorSync RGB Profilleri") {
                    ForEach(iccProfiles) { profile in
                        Text(profile.name).tag(ColorTarget(type: .iccProfile, value: profile.id, displayName: profile.name))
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
        VStack(alignment: .leading, spacing: 14) {
            Text(existingRule == nil ? "Yeni Monitör Kuralı" : "Monitör Kuralını Düzenle")
                .font(.title3.bold())

            TextField("Kural Adı (örn: MateView Stüdyo)", text: $ruleName)

            Picker("Tetikleyici Monitör:", selection: $selectedMonitorKey) {
                Text("Herhangi Bir Harici Monitör").tag(MonitorRule.anyExternalKey)
                ForEach(externalDisplays) { ext in
                    Text("\(ext.name) (Bağlı)").tag(ext.uniqueKey)
                }
                if let existing = existingRule,
                   existing.monitorKey != MonitorRule.anyExternalKey,
                   !externalDisplays.contains(where: { $0.uniqueKey == existing.monitorKey }) {
                    Text("\(existing.monitorDisplayName) (Bağlı Değil)").tag(existing.monitorKey)
                }
            }

            Divider()

            HStack {
                Text("MacBook Referans Modu:")
                Spacer()
                TargetPicker(
                    selection: $builtInTarget,
                    referenceModes: builtInDisplay?.availableReferenceModes ?? [],
                    iccProfiles: manager.iccProfiles
                )
                .frame(width: 260)
            }

            HStack {
                Text("Harici Monitör Profili:")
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
                Toggle("MacBook parlaklığı:", isOn: $setBuiltInBrightness)
                Spacer()
                Slider(value: $builtInBrightness, in: 0.1...1.0)
                    .frame(width: 190)
                    .disabled(!setBuiltInBrightness)
                Text("\(Int(builtInBrightness * 100))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34)
            }

            HStack {
                Toggle("Harici monitör parlaklığı:", isOn: $setExternalBrightness)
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
                Text("Ses Çıkış Kanalı:")
                Spacer()
                Picker("", selection: $selectedAudioUID) {
                    Text("Değiştirme").tag("")
                    ForEach(manager.audioDevices) { dev in
                        Text(dev.name).tag(dev.uid)
                    }
                }
                .labelsHidden()
                .frame(width: 260)
            }

            HStack {
                Toggle("Ses seviyesi:", isOn: $setAudioVolume)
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
                Button("İptal") {
                    isPresented = false
                }
                Button("Kaydet ve Uygula") {
                    let monitorLabel = selectedExternalDisplay?.name
                        ?? (existingRule?.monitorKey == selectedMonitorKey ? existingRule?.monitorDisplayName : nil)
                        ?? "Herhangi Bir Harici Monitör"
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
                    manager.evaluateAndApply(force: true, reason: existingRule == nil ? "Yeni kural eklendi" : "Kural güncellendi")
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
