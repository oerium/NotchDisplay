import Cocoa
import SwiftUI

// MARK: - HUD State & Minimalist Glass SwiftUI View

enum OSDKind: Equatable {
    case volume
    case mute
    case brightness
    case eyeRest
}

final class OSDState: ObservableObject {
    @Published var kind: OSDKind = .volume
    @Published var title: String = ""
    @Published var subtitle: String = ""
    @Published var value: Double = 0.5
    @Published var isMuted: Bool = false
    @Published var isVisible: Bool = false
}

struct OSDHUDView: View {
    @ObservedObject var state: OSDState

    private var iconName: String {
        switch state.kind {
        case .brightness:
            return state.value < 0.35 ? "sun.min" : "sun.max"
        case .mute:
            return "speaker.slash"
        case .eyeRest:
            return "eye"
        case .volume:
            if state.isMuted || state.value < 0.01 {
                return "speaker.slash"
            } else if state.value < 0.35 {
                return "speaker.wave.1"
            } else if state.value < 0.70 {
                return "speaker.wave.2"
            }
            return "speaker.wave.3"
        }
    }

    private var iconColor: Color {
        if state.kind == .eyeRest {
            return .green.opacity(0.92)
        }
        if state.isMuted && state.kind != .brightness {
            return .red.opacity(0.92)
        }
        return .white
    }

    private var valueLabel: String {
        if state.kind != .brightness && (state.isMuted || state.value < 0.005) {
            return DisplayAutomationManager.shared.lang.t("Sessiz", "Muted")
        }
        return "\(Int((max(0, min(1, state.value)) * 100).rounded()))%"
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    )
                    .frame(width: 38, height: 38)
                if #available(macOS 14.0, *) {
                    Image(systemName: iconName)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(iconColor)
                        .contentTransition(.symbolEffect(.replace))
                } else {
                    Image(systemName: iconName)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(iconColor)
                }
            }

            if state.kind == .eyeRest {
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .lineLimit(1)
                    Text(state.subtitle)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(.white.opacity(0.76))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text(state.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.94))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                        Text(valueLabel)
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.75))
                    }

                    GeometryReader { geo in
                        let clamped = state.isMuted && state.kind != .brightness ? 0.0 : max(0.0, min(1.0, state.value))
                        let width = max(0, geo.size.width)
                        let fillWidth = width * CGFloat(clamped)

                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.14))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                                )
                                .frame(height: 6)

                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.86), Color.white],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(clamped > 0.005 ? 6 : 0, fillWidth), height: 6)
                                .animation(.interpolatingSpring(stiffness: 340, damping: 28), value: clamped)
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(width: 276, height: 66)
        .background(
            HUDVisualEffectBlur()
                .clipShape(Capsule())
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
        )
        .shadow(color: .black.opacity(0.32), radius: 20, x: 0, y: 10)
        .scaleEffect(state.isVisible ? 1.0 : 0.93)
        .opacity(state.isVisible ? 1.0 : 0.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.84), value: state.isVisible)
        .padding(22)
    }
}

struct HUDVisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: - Non-Activating Floating HUD Controller

final class OSDHUDController {
    static let shared = OSDHUDController()

    private let state = OSDState()
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?
    private var orderOutWorkItem: DispatchWorkItem?

    private let panelSize = NSSize(width: 320, height: 110)

    private init() {}

    func showVolume(deviceName: String, value: Double, isMuted: Bool) {
        let mouseLoc = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
        show(
            kind: isMuted ? .mute : .volume,
            title: deviceName,
            subtitle: "",
            value: value,
            isMuted: isMuted,
            duration: 1.35,
            on: targetScreen
        )
    }

    func showBrightness(displayName: String, value: Double, on screen: NSScreen?) {
        show(
            kind: .brightness,
            title: displayName,
            subtitle: "",
            value: value,
            isMuted: false,
            duration: 1.35,
            on: screen ?? NSScreen.main
        )
    }

    func showEyeRestReminder() {
        let mouseLoc = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
        let lang = DisplayAutomationManager.shared.lang
        show(
            kind: .eyeRest,
            title: lang.t("Gözlerini Dinlendir", "Rest Your Eyes"),
            subtitle: lang.t("20 saniye uzağa bak (20-20-20)", "Look 20 ft away for 20 sec (20-20-20)"),
            value: 1.0,
            isMuted: false,
            duration: 4.5,
            on: targetScreen
        )
    }

    private func show(kind: OSDKind, title: String, subtitle: String = "", value: Double, isMuted: Bool, duration: TimeInterval = 1.35, on screen: NSScreen?) {
        DispatchQueue.main.async {
            let prefs = DisplayAutomationManager.shared.config.menuPrefs
            if prefs.notchHubEnabled && prefs.notchHUDEnabled {
                NotchHubController.shared.showInlineHUD(
                    kind: kind,
                    title: title,
                    subtitle: subtitle,
                    value: value,
                    isMuted: isMuted,
                    duration: duration
                )
                return
            }

            let panel = self.ensurePanel()
            self.hideWorkItem?.cancel()
            self.orderOutWorkItem?.cancel()

            self.state.kind = kind
            self.state.title = title
            self.state.subtitle = subtitle
            self.state.value = max(0.0, min(1.0, value))
            self.state.isMuted = isMuted

            if let screen = screen ?? NSScreen.main {
                let frame = screen.visibleFrame
                let x = frame.midX - self.panelSize.width / 2
                let y = frame.minY + 84
                panel.setFrameOrigin(NSPoint(x: x, y: y))
            }

            if !panel.isVisible {
                self.state.isVisible = false
                panel.orderFrontRegardless()
                DispatchQueue.main.async {
                    self.state.isVisible = true
                }
            } else {
                self.state.isVisible = true
            }

            let hideItem = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.state.isVisible = false
                let outItem = DispatchWorkItem { [weak self] in
                    self?.panel?.orderOut(nil)
                }
                self.orderOutWorkItem = outItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: outItem)
            }
            self.hideWorkItem = hideItem
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: hideItem)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel {
            return existing
        }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let hosting = NSHostingView(rootView: OSDHUDView(state: state))
        hosting.frame = NSRect(origin: .zero, size: panelSize)
        panel.contentView = hosting

        self.panel = panel
        return panel
    }
}
