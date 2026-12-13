import Cocoa
import IOKit.ps
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shelf & Notch Models

struct ShelfFileItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var name: String { url.lastPathComponent }
}

enum NotchTab: String, CaseIterable, Identifiable {
    case monitor = "Ekran & Göz"
    case shelf = "Dosya Rafı"
    case tools = "Stüdyo"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .monitor: return "eye"
        case .shelf: return "tray.and.arrow.down"
        case .tools: return "sparkles"
        }
    }
}

final class NotchHubState: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isPinned: Bool = false
    @Published var selectedTab: NotchTab = .monitor
    @Published var shelfItems: [ShelfFileItem] = []
    @Published var isDropTargeted: Bool = false

    // Inline Notch HUD state (Boring Notch style)
    @Published var hudVisible: Bool = false
    @Published var hudKind: OSDKind = .volume
    @Published var hudTitle: String = ""
    @Published var hudSubtitle: String = ""
    @Published var hudValue: Double = 0.5
    @Published var hudMuted: Bool = false

    // Studio Tools: Pomodoro + Color Eyedropper
    @Published var pomodoroRunning: Bool = false
    @Published var pomodoroIsBreak: Bool = false
    @Published var pomodoroSecondsLeft: Int = 25 * 60
    @Published var lastPickedHex: String? = nil
    @Published var batteryPercent: Int? = nil
    @Published var isCharging: Bool = false
    @Published var clockText: String = ""

    private var timer: Timer?

    init() {
        refreshClockAndBattery()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    deinit {
        timer?.invalidate()
    }

    private func tick() {
        refreshClockAndBattery()
        if pomodoroRunning {
            if pomodoroSecondsLeft > 0 {
                pomodoroSecondsLeft -= 1
            } else {
                pomodoroRunning = false
                pomodoroIsBreak.toggle()
                pomodoroSecondsLeft = pomodoroIsBreak ? 5 * 60 : 25 * 60
                NotchHubController.shared.showInlineHUD(
                    kind: .eyeRest,
                    title: pomodoroIsBreak ? "Mola Zamanı (5 dk)" : "Odak Başlıyor (25 dk)",
                    subtitle: "Gözlerini 20 saniye uzağa odakla",
                    value: 1.0,
                    isMuted: false,
                    duration: 4.5
                )
            }
        }
    }

    func togglePomodoro() {
        pomodoroRunning.toggle()
    }

    func resetPomodoro() {
        pomodoroRunning = false
        pomodoroIsBreak = false
        pomodoroSecondsLeft = 25 * 60
    }

    var pomodoroFormatted: String {
        let m = pomodoroSecondsLeft / 60
        let s = pomodoroSecondsLeft % 60
        return String(format: "%02d:%02d", m, s)
    }

    func addShelfURLs(_ urls: [URL]) {
        for url in urls {
            if !shelfItems.contains(where: { $0.url == url }) {
                shelfItems.append(ShelfFileItem(url: url))
            }
        }
    }

    func removeShelfItem(_ item: ShelfFileItem) {
        shelfItems.removeAll { $0.id == item.id }
    }

    func pickColorFromScreen() {
        let sampler = NSColorSampler()
        sampler.show { [weak self] selectedColor in
            guard let color = selectedColor?.usingColorSpace(.sRGB) else { return }
            let r = Int(round(color.redComponent * 255))
            let g = Int(round(color.greenComponent * 255))
            let b = Int(round(color.blueComponent * 255))
            let hex = String(format: "#%02X%02X%02X", r, g, b)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(hex, forType: .string)
            DispatchQueue.main.async {
                self?.lastPickedHex = hex
            }
        }
    }

    private func refreshClockAndBattery() {
        let df = DateFormatter()
        df.locale = Locale(identifier: "tr_TR")
        df.dateFormat = "HH:mm"
        clockText = df.string(from: Date())

        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
           let first = list.first,
           let desc = IOPSGetPowerSourceDescription(blob, first)?.takeUnretainedValue() as? [String: Any] {
            if let cap = desc[kIOPSCurrentCapacityKey as String] as? Int,
               let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int, maxCap > 0 {
                batteryPercent = Int(round(Double(cap) / Double(maxCap) * 100.0))
            }
            if let state = desc[kIOPSPowerSourceStateKey as String] as? String {
                isCharging = (state == kIOPSACPowerValue as String)
            }
        }
    }
}

// MARK: - Dynamic Notch Hub SwiftUI View

struct NotchHubView: View {
    @ObservedObject var state: NotchHubState
    @ObservedObject var manager: DisplayAutomationManager
    let onOpenSettings: () -> Void
    let onHoverChanged: (Bool) -> Void

    private var pillWidth: CGFloat {
        if state.isExpanded { return 540 }
        if state.hudVisible { return 336 }
        return 204
    }

    private var pillHeight: CGFloat {
        if state.isExpanded { return 212 }
        if state.hudVisible { return 46 }
        return 32
    }

    private var primaryDisplay: DisplayInfo? {
        manager.displays.first(where: { !$0.isBuiltIn }) ?? manager.displays.first
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: state.isExpanded ? 24 : 16,
                    bottomTrailingRadius: state.isExpanded ? 24 : 16,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .fill(Color.black.opacity(0.95))
                .overlay(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: state.isExpanded ? 24 : 16,
                        bottomTrailingRadius: state.isExpanded ? 24 : 16,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                state.isDropTargeted ? Color.cyan.opacity(0.85) : Color.white.opacity(state.isExpanded ? 0.22 : 0.08),
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: state.isDropTargeted ? 1.5 : 0.8
                    )
                )
                .shadow(color: .black.opacity(state.isExpanded || state.hudVisible ? 0.45 : 0.15), radius: 18, x: 0, y: 8)

                if state.isExpanded {
                    expandedContent
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else if state.hudVisible {
                    inlineHUDContent
                        .transition(.opacity)
                } else {
                    collapsedContent
                }
            }
            .frame(width: pillWidth, height: pillHeight)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: state.isExpanded)
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: state.hudVisible)
            .onHover { hovering in
                onHoverChanged(hovering)
            }
            .onDrop(of: [.fileURL], isTargeted: $state.isDropTargeted) { providers in
                handleDrop(providers: providers)
                return true
            }
            .onChange(of: state.isDropTargeted) { targeted in
                if targeted {
                    state.selectedTab = .shelf
                    NotchHubController.shared.expand()
                }
            }

            Spacer(minLength: 0)
        }
        .frame(width: 580, height: 240, alignment: .top)
    }

    // MARK: - Collapsed Pill

    private var collapsedContent: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(manager.isWhiteDimmingTemporarilyPaused ? Color.orange : Color.cyan.opacity(0.75))
                .frame(width: 5, height: 5)
            Spacer()
            if !state.shelfItems.isEmpty {
                Text("\(state.shelfItems.count)")
                    .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                    .foregroundColor(.cyan)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.cyan.opacity(0.18)))
            }
            if state.pomodoroRunning {
                Text(state.pomodoroFormatted)
                    .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(.green)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Inline Notch HUD (Brightness / Volume / Eye Rest)

    private var inlineHUDContent: some View {
        HStack(spacing: 12) {
            Image(systemName: hudIconName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(state.hudKind == .eyeRest ? .green : (state.hudMuted ? .red : .white))
                .frame(width: 22)

            if state.hudKind == .eyeRest {
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.hudTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(state.hudSubtitle)
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.72))
                        .lineLimit(1)
                }
                Spacer()
            } else {
                Text(state.hudTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                    .frame(maxWidth: 96, alignment: .leading)

                GeometryReader { geo in
                    let clamped = state.hudMuted && state.hudKind != .brightness ? 0.0 : max(0, min(1, state.hudValue))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18)).frame(height: 5)
                        Capsule()
                            .fill(Color.white)
                            .frame(width: max(clamped > 0.01 ? 5 : 0, geo.size.width * CGFloat(clamped)), height: 5)
                            .animation(.interpolatingSpring(stiffness: 340, damping: 28), value: clamped)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 16)

                Text(state.hudMuted && state.hudKind != .brightness ? "Sessiz" : "\(Int((state.hudValue * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))
                    .frame(width: 38, alignment: .trailing)
            }
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hudIconName: String {
        switch state.hudKind {
        case .brightness: return state.hudValue < 0.35 ? "sun.min" : "sun.max"
        case .mute: return "speaker.slash"
        case .eyeRest: return "eye"
        case .volume:
            if state.hudMuted || state.hudValue < 0.01 { return "speaker.slash" }
            if state.hudValue < 0.35 { return "speaker.wave.1" }
            if state.hudValue < 0.70 { return "speaker.wave.2" }
            return "speaker.wave.3"
        }
    }

    // MARK: - Expanded Dynamic Notch Content

    private var expandedContent: some View {
        VStack(spacing: 10) {
            // Top bar inside Notch
            HStack(spacing: 8) {
                PrismEmblemView(size: 13)
                Text("Monitör Stüdyo")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))

                Spacer()

                HStack(spacing: 4) {
                    ForEach(NotchTab.allCases) { tab in
                        Button {
                            state.selectedTab = tab
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 10, weight: .medium))
                                Text(tab.rawValue)
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundColor(state.selectedTab == tab ? .white : .white.opacity(0.58))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(state.selectedTab == tab ? Color.white.opacity(0.16) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                Button {
                    state.isPinned.toggle()
                } label: {
                    Image(systemName: state.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5))
                        .foregroundColor(state.isPinned ? .cyan : .white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .help(state.isPinned ? "Sabitlemeyi kaldır" : "Çentiği açık sabitle")

                Button {
                    NotchHubController.shared.collapse(force: true)
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.68))
                }
                .buttonStyle(.plain)
                .help("Ayarları aç")
            }
            .padding(.top, 12)
            .padding(.horizontal, 18)

            Divider().background(Color.white.opacity(0.12)).padding(.horizontal, 16)

            Group {
                switch state.selectedTab {
                case .monitor:
                    monitorTabContent
                case .shelf:
                    shelfTabContent
                case .tools:
                    toolsTabContent
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Tab 1: Monitor & Eye Health

    private var monitorTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    manager.applyEyeHealthPresetToAll(.eyeHealth)
                } label: {
                    Label("Göz Sağlığı", systemImage: "eye.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.green.opacity(0.30)))
                        .overlay(Capsule().strokeBorder(Color.green.opacity(0.55), lineWidth: 0.8))
                }
                .buttonStyle(.plain)

                Button {
                    manager.applyEyeHealthPresetToAll(.nightReading)
                } label: {
                    Label("Gece / Okuma", systemImage: "moon.stars.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.indigo.opacity(0.32)))
                }
                .buttonStyle(.plain)

                Button {
                    manager.disableWhiteDimmingAll()
                } label: {
                    Text("Kapat")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)

                Spacer()

                if manager.isWhiteDimmingTemporarilyPaused, let app = manager.pausedAppName {
                    Text("\(app) — Duraklatıldı")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.orange.opacity(0.18)))
                }
            }

            if let disp = primaryDisplay {
                HStack(spacing: 10) {
                    Image(systemName: "sun.max")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.78))
                        .frame(width: 18)
                    Text(disp.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)
                        .frame(width: 110, alignment: .leading)
                    Slider(
                        value: Binding(
                            get: { manager.brightnessValues[disp.id] ?? 0.75 },
                            set: { manager.setBrightness($0, for: disp) }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(.cyan)
                    Text("\(Int(((manager.brightnessValues[disp.id] ?? 0.75) * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 34, alignment: .trailing)
                }
            }

            HStack(spacing: 10) {
                Button {
                    manager.toggleMute()
                } label: {
                    Image(systemName: manager.isMuted ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 12))
                        .foregroundColor(manager.isMuted ? .red : .white.opacity(0.78))
                        .frame(width: 18)
                }
                .buttonStyle(.plain)

                Text("Ses Seviyesi")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 110, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { manager.isMuted ? 0.0 : manager.masterVolume },
                        set: { manager.setMasterVolume($0) }
                    ),
                    in: 0.0...1.0
                )
                .tint(.purple)

                Text(manager.isMuted ? "Sessiz" : "\(Int((manager.masterVolume * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 34, alignment: .trailing)
            }
        }
    }

    // MARK: - Tab 2: Shelf 2.0 (Drag & Drop File Holding Area)

    private var shelfTabContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if state.shelfItems.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(state.isDropTargeted ? .cyan : .white.opacity(0.55))
                    Text("Dosyaları buraya sürükleyip bırak (Shelf)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                    Text("After Effects, Premiere Pro, Finder veya tarayıcıya buradan sürükleyebilirsin.")
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.50))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundColor(state.isDropTargeted ? .cyan : .white.opacity(0.20))
                )
            } else {
                HStack {
                    Text("\(state.shelfItems.count) dosya rafta — dışarı sürükle veya çift tıkla")
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.65))
                    Spacer()
                    Button("Tümünü Temizle") {
                        state.shelfItems.removeAll()
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.red.opacity(0.88))
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(state.shelfItems) { item in
                            VStack(spacing: 5) {
                                ZStack(alignment: .topTrailing) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 40, height: 40)
                                        .padding(.top, 4)

                                    Button {
                                        state.removeShelfItem(item)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundColor(.white.opacity(0.7))
                                    }
                                    .buttonStyle(.plain)
                                    .offset(x: 8, y: -2)
                                }

                                Text(item.name)
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.88))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(width: 78)
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                            .onTapGesture(count: 2) {
                                NSWorkspace.shared.open(item.url)
                            }
                            .onDrag {
                                NSItemProvider(object: item.url as NSURL)
                            }
                            .contextMenu {
                                Button("Aç") { NSWorkspace.shared.open(item.url) }
                                Button("Finder'da Göster") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                                Divider()
                                Button("Raftan Kaldır") { state.removeShelfItem(item) }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Studio Tools (Pomodoro + Eyedropper + System Glance)

    private var toolsTabContent: some View {
        HStack(spacing: 12) {
            // Pomodoro Card
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "timer")
                        .foregroundColor(.green)
                    Text(state.pomodoroIsBreak ? "Mola (5 dk)" : "Odak (25 dk)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                }
                Text(state.pomodoroFormatted)
                    .font(.system(size: 26, weight: .bold).monospacedDigit())
                    .foregroundColor(.white)
                HStack(spacing: 6) {
                    Button(state.pomodoroRunning ? "Duraklat" : "Başlat") {
                        state.togglePomodoro()
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.green))
                    .buttonStyle(.plain)

                    Button("Sıfırla") {
                        state.resetPomodoro()
                    }
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.12)))
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))

            // Eyedropper + System Info Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(state.clockText)
                        .font(.system(size: 16, weight: .bold).monospacedDigit())
                        .foregroundColor(.white)
                    Spacer()
                    if let bat = state.batteryPercent {
                        HStack(spacing: 3) {
                            Image(systemName: state.isCharging ? "battery.100.bolt" : "battery.75")
                                .font(.system(size: 11))
                                .foregroundColor(state.isCharging ? .green : .white.opacity(0.8))
                            Text("\(bat)%")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                }

                Button {
                    state.pickColorFromScreen()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eyedropper")
                            .font(.system(size: 11.5))
                        Text(state.lastPickedHex.map { "Kopyalandı: \($0)" } ?? "Ekrandan Renk Seç (HEX)")
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.cyan.opacity(0.24)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cyan.opacity(0.45), lineWidth: 0.8))
                }
                .buttonStyle(.plain)

                Button {
                    NotchHubController.shared.showInlineHUD(
                        kind: .eyeRest,
                        title: "20-20-20 Göz Dinlendirme",
                        subtitle: "20 saniye uzağa bak",
                        value: 1.0,
                        isMuted: false,
                        duration: 4.5
                    )
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eye")
                            .font(.system(size: 11))
                        Text("Göz Dinlendirme Uyarısı")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundColor(.white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url = url {
                        DispatchQueue.main.async {
                            state.addShelfURLs([url])
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Dynamic Notch Hub Controller

final class NotchHubController {
    static let shared = NotchHubController()

    let state = NotchHubState()
    private var panel: NSPanel?
    private var hoverCollapseWorkItem: DispatchWorkItem?
    private var hudHideWorkItem: DispatchWorkItem?
    private var dragMonitor: Any?
    private var onOpenSettings: (() -> Void)?

    private let panelSize = NSSize(width: 580, height: 240)

    private init() {}

    func configure(onOpenSettings: @escaping () -> Void) {
        self.onOpenSettings = onOpenSettings
        syncVisibility()
    }

    func syncVisibility() {
        DispatchQueue.main.async {
            if DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled {
                self.showPanel()
                self.startDragMonitor()
            } else {
                self.stopDragMonitor()
                self.panel?.orderOut(nil)
            }
        }
    }

    func expand() {
        DispatchQueue.main.async {
            self.hoverCollapseWorkItem?.cancel()
            guard DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled else { return }
            self.showPanel()
            if !self.state.isExpanded {
                DisplayAutomationManager.shared.refreshHardwareState()
                self.state.isExpanded = true
            }
        }
    }

    func collapse(force: Bool = false) {
        DispatchQueue.main.async {
            self.hoverCollapseWorkItem?.cancel()
            if self.state.isPinned && !force { return }
            self.state.isExpanded = false
        }
    }

    func showInlineHUD(kind: OSDKind, title: String, subtitle: String = "", value: Double, isMuted: Bool, duration: TimeInterval = 1.45) {
        DispatchQueue.main.async {
            guard DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled else { return }
            self.showPanel()
            self.hudHideWorkItem?.cancel()

            self.state.hudKind = kind
            self.state.hudTitle = title
            self.state.hudSubtitle = subtitle
            self.state.hudValue = max(0.0, min(1.0, value))
            self.state.hudMuted = isMuted
            self.state.hudVisible = true

            let item = DispatchWorkItem { [weak self] in
                self?.state.hudVisible = false
            }
            self.hudHideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
        }
    }

    private func showPanel() {
        let p = ensurePanel()
        repositionPanel(p)
        if !p.isVisible {
            p.orderFrontRegardless()
        }
    }

    private func repositionPanel(_ panel: NSPanel) {
        let targetScreen = NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen = targetScreen else { return }
        let frame = screen.frame
        let x = frame.midX - panelSize.width / 2
        let y = frame.maxY - panelSize.height
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel { return existing }

        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let root = NotchHubView(
            state: state,
            manager: DisplayAutomationManager.shared,
            onOpenSettings: { [weak self] in self?.onOpenSettings?() },
            onHoverChanged: { [weak self] hovering in
                self?.handleHover(hovering)
            }
        )
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(origin: .zero, size: panelSize)
        p.contentView = hosting
        panel = p
        return p
    }

    private func handleHover(_ hovering: Bool) {
        hoverCollapseWorkItem?.cancel()
        if hovering {
            expand()
        } else {
            let item = DispatchWorkItem { [weak self] in
                self?.collapse(force: false)
            }
            hoverCollapseWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
        }
    }

    private func startDragMonitor() {
        guard dragMonitor == nil else { return }
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged]) { [weak self] _ in
            guard let self = self else { return }
            let loc = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main {
                let nearTop = loc.y >= screen.frame.maxY - 26
                let nearCenter = abs(loc.x - screen.frame.midX) <= 180
                if nearTop && nearCenter && !self.state.isExpanded {
                    DispatchQueue.main.async {
                        self.state.selectedTab = .shelf
                        self.expand()
                    }
                }
            }
        }
    }

    private func stopDragMonitor() {
        if let m = dragMonitor {
            NSEvent.removeMonitor(m)
            dragMonitor = nil
        }
    }
}
