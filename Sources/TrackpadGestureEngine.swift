import Foundation
import Cocoa
import CoreGraphics

// MARK: - MultitouchSupport.framework C ABI (64-bit macOS)

private struct MTPoint {
    var x: Float
    var y: Float
}

private struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var zTotal: Float
    var field9: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteVector: MTVector
    var field14: Int32
    var field15: Int32
    var zDensity: Float
}

private typealias MTContactCallbackFunction = @convention(c) (
    UnsafeMutableRawPointer?,
    UnsafeMutableRawPointer?,
    Int32,
    Double,
    Int32
) -> Int32

private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
private typealias MTRegisterCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallbackFunction) -> Void
private typealias MTUnregisterCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallbackFunction) -> Void
private typealias MTDeviceStartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void
private typealias MTDeviceStopFn = @convention(c) (UnsafeMutableRawPointer) -> Void

private func trackpadMTCallback(
    device: UnsafeMutableRawPointer?,
    data: UnsafeMutableRawPointer?,
    numFingers: Int32,
    timestamp: Double,
    frame: Int32
) -> Int32 {
    guard let data = data, numFingers > 0 else {
        TrackpadGestureEngine.shared.handleEmptyFrame()
        return 0
    }
    let count = Int(numFingers)
    let ptr = data.assumingMemoryBound(to: MTTouch.self)
    var touches: [(x: Float, y: Float, size: Float, major: Float)] = []
    touches.reserveCapacity(count)
    for i in 0..<count {
        let t = ptr[i]
        // state 3..5 = active touch on surface; palm rejection via zTotal/majorAxis
        if t.state >= 3 && t.state <= 5 && t.zTotal < 2.4 && t.majorAxis < 24.0 {
            touches.append((
                x: t.normalizedVector.position.x,
                y: t.normalizedVector.position.y,
                size: t.zTotal,
                major: t.majorAxis
            ))
        }
    }
    TrackpadGestureEngine.shared.handleTouches(touches, timestamp: timestamp)
    return 0
}

// MARK: - Trackpad Gesture Zones & Actions

enum TrackpadEdgeAction: String, Codable, CaseIterable, Identifiable {
    case mediaNextPrev = "mediaNextPrev"
    case playPause = "playPause"
    case muteToggle = "muteToggle"
    case nightShift = "nightShift"
    case notchToggle = "notchToggle"
    case missionControl = "missionControl"
    case showDesktop = "showDesktop"
    case spaceSwitch = "spaceSwitch"
    case screenshot = "screenshot"
    case lockScreen = "lockScreen"
    case disabled = "disabled"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .mediaNextPrev: return lang.t("Müzik Değiştir (Sonraki / Önceki Parça)", "Change Track (Next / Previous)")
        case .playPause: return lang.t("Oynat / Duraklat (Play / Pause)", "Play / Pause")
        case .muteToggle: return lang.t("Sesi Kapat / Aç (Mute)", "Mute / Unmute")
        case .nightShift: return lang.t("Gece Işığı (Night Shift) Aç / Kapat", "Toggle Night Shift")
        case .notchToggle: return lang.t("Çentik Panelini Aç / Kapat", "Toggle Notch Panel")
        case .missionControl: return lang.t("Mission Control (Açık Pencereler)", "Mission Control")
        case .showDesktop: return lang.t("Masaüstünü Göster", "Show Desktop")
        case .spaceSwitch: return lang.t("Masaüstü (Space) Değiştir (Sağ / Sol)", "Switch Desktop Space (Right / Left)")
        case .screenshot: return lang.t("Ekran Görüntüsü Al (Seçimli)", "Take Screenshot (Selection)")
        case .lockScreen: return lang.t("Ekranı Kilitle", "Lock Screen")
        case .disabled: return lang.t("Kapalı (Devre Dışı)", "Disabled")
        }
    }
}

typealias TrackpadBottomAction = TrackpadEdgeAction

private enum ActiveTrackpadZone {
    case none
    case rightVolume
    case leftBrightness
    case topMedia
    case bottomCustom
}

// MARK: - TrackpadGestureEngine

final class TrackpadGestureEngine: ObservableObject {
    static let shared = TrackpadGestureEngine()

    @Published private(set) var isRunning: Bool = false
    @Published private(set) var connectedDeviceCount: Int = 0
    @Published private(set) var lastStatusText: String = "Hazır"

    private let queue = DispatchQueue(label: "com.oer.notchdisplay.trackpad", qos: .userInteractive)
    private var frameworkHandle: UnsafeMutableRawPointer?
    private var devices: [UnsafeMutableRawPointer] = []

    private var fnCreateList: MTDeviceCreateListFn?
    private var fnRegister: MTRegisterCallbackFn?
    private var fnUnregister: MTUnregisterCallbackFn?
    private var fnStart: MTDeviceStartFn?
    private var fnStop: MTDeviceStopFn?

    // Gesture tracking state (accessed on `queue`)
    private var activeZone: ActiveTrackpadZone = .none
    private var startX: Float = 0
    private var startY: Float = 0
    private var lastX: Float = 0
    private var lastY: Float = 0
    private var accumDeltaY: Float = 0
    private var accumDeltaX: Float = 0
    private var lastMediaTriggerTime: Double = 0
    private var lastBottomTriggerTime: Double = 0
    private var gestureTriggeredInSession: Bool = false

    // Cached preferences (updated from main thread)
    private var enabled: Bool = true
    private var requiredFingers: Int = 1
    private var edgeWidth: Float = 0.16
    private var sensitivity: Float = 1.0
    private var topAction: TrackpadEdgeAction = .mediaNextPrev
    private var bottomAction: TrackpadEdgeAction = .playPause

    private init() {
        loadFramework()
    }

    private func loadFramework() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_LAZY) else {
            DispatchQueue.main.async {
                self.lastStatusText = "MultitouchSupport bulunamadı"
            }
            return
        }
        frameworkHandle = handle
        if let sym = dlsym(handle, "MTDeviceCreateList") {
            fnCreateList = unsafeBitCast(sym, to: MTDeviceCreateListFn.self)
        }
        if let sym = dlsym(handle, "MTRegisterContactFrameCallback") {
            fnRegister = unsafeBitCast(sym, to: MTRegisterCallbackFn.self)
        }
        if let sym = dlsym(handle, "MTUnregisterContactFrameCallback") {
            fnUnregister = unsafeBitCast(sym, to: MTUnregisterCallbackFn.self)
        }
        if let sym = dlsym(handle, "MTDeviceStart") {
            fnStart = unsafeBitCast(sym, to: MTDeviceStartFn.self)
        }
        if let sym = dlsym(handle, "MTDeviceStop") {
            fnStop = unsafeBitCast(sym, to: MTDeviceStopFn.self)
        }
    }

    func applyPreferences(_ prefs: MenuPreferences) {
        queue.async {
            self.enabled = prefs.trackpadGesturesEnabled
            self.requiredFingers = max(1, min(2, prefs.trackpadFingerCount))
            self.edgeWidth = Float(max(0.10, min(0.28, prefs.trackpadEdgeWidth)))
            self.sensitivity = Float(max(0.5, min(2.0, prefs.trackpadSensitivity)))
            self.topAction = prefs.trackpadTopAction
            self.bottomAction = prefs.trackpadBottomAction
        }
        if prefs.trackpadGesturesEnabled {
            start()
        } else {
            stop()
        }
    }

    func start() {
        queue.async {
            guard self.enabled else { return }
            if !self.devices.isEmpty {
                DispatchQueue.main.async {
                    self.isRunning = true
                    self.connectedDeviceCount = self.devices.count
                }
                return
            }
            guard let createList = self.fnCreateList,
                  let register = self.fnRegister,
                  let startDev = self.fnStart else {
                DispatchQueue.main.async {
                    self.isRunning = false
                    self.lastStatusText = "Trackpad API desteklenmiyor"
                }
                return
            }
            guard let unmanagedList = createList() else {
                DispatchQueue.main.async {
                    self.isRunning = false
                    self.connectedDeviceCount = 0
                    self.lastStatusText = "Trackpad algılanamadı"
                }
                return
            }
            let cfArray = unmanagedList.takeRetainedValue()
            let count = CFArrayGetCount(cfArray)
            var started: [UnsafeMutableRawPointer] = []
            for idx in 0..<count {
                if let rawPtr = CFArrayGetValueAtIndex(cfArray, idx) {
                    let dev = UnsafeMutableRawPointer(mutating: rawPtr)
                    register(dev, trackpadMTCallback)
                    startDev(dev, 0)
                    started.append(dev)
                }
            }
            self.devices = started
            DispatchQueue.main.async {
                self.isRunning = !started.isEmpty
                self.connectedDeviceCount = started.count
                self.lastStatusText = started.isEmpty
                    ? "Trackpad algılanamadı"
                    : "Aktif (\(started.count) Trackpad bağlı)"
            }
        }
    }

    func stop() {
        queue.async {
            let current = self.devices
            self.devices = []
            self.resetSession()
            for dev in current {
                self.fnUnregister?(dev, trackpadMTCallback)
                self.fnStop?(dev)
            }
            DispatchQueue.main.async {
                self.isRunning = false
                self.connectedDeviceCount = 0
                self.lastStatusText = "Kapalı"
            }
        }
    }

    fileprivate func handleEmptyFrame() {
        queue.async {
            self.resetSession()
        }
    }

    private func resetSession() {
        activeZone = .none
        accumDeltaX = 0
        accumDeltaY = 0
        gestureTriggeredInSession = false
    }

    fileprivate func handleTouches(_ touches: [(x: Float, y: Float, size: Float, major: Float)], timestamp: Double) {
        queue.async {
            guard self.enabled else { return }
            guard touches.count == self.requiredFingers else {
                self.resetSession()
                return
            }

            // Compute centroid of active fingers
            var cx: Float = 0
            var cy: Float = 0
            for t in touches {
                cx += t.x
                cy += t.y
            }
            cx /= Float(touches.count)
            cy /= Float(touches.count)

            let edge = self.edgeWidth

            if self.activeZone == .none {
                // Determine if touch started cleanly inside one of the 4 edge strips (excluding corners)
                let inMiddleY = cy > edge && cy < (1.0 - edge)
                let inMiddleX = cx > edge && cx < (1.0 - edge)

                if cx >= (1.0 - edge) && inMiddleY {
                    self.activeZone = .rightVolume
                } else if cx <= edge && inMiddleY {
                    self.activeZone = .leftBrightness
                } else if cy >= (1.0 - edge) && inMiddleX {
                    self.activeZone = .topMedia
                } else if cy <= edge && inMiddleX {
                    self.activeZone = .bottomCustom
                } else {
                    return
                }
                self.startX = cx
                self.startY = cy
                self.lastX = cx
                self.lastY = cy
                self.accumDeltaX = 0
                self.accumDeltaY = 0
                self.gestureTriggeredInSession = false
                return
            }

            let dy = cy - self.lastY
            self.lastX = cx
            self.lastY = cy

            switch self.activeZone {
            case .rightVolume:
                // Stay in right strip; vertical slide adjusts volume
                if cx < (1.0 - edge - 0.08) {
                    self.resetSession()
                    return
                }
                self.accumDeltaY += dy * self.sensitivity
                let stepThreshold: Float = 0.032
                if abs(self.accumDeltaY) >= stepThreshold {
                    let steps = Int(self.accumDeltaY / stepThreshold)
                    self.accumDeltaY -= Float(steps) * stepThreshold
                    let delta = Double(steps) * 0.045
                    self.dispatchVolumeDelta(delta)
                }

            case .leftBrightness:
                // Stay in left strip; vertical slide adjusts brightness
                if cx > (edge + 0.08) {
                    self.resetSession()
                    return
                }
                self.accumDeltaY += dy * self.sensitivity
                let stepThreshold: Float = 0.032
                if abs(self.accumDeltaY) >= stepThreshold {
                    let steps = Int(self.accumDeltaY / stepThreshold)
                    self.accumDeltaY -= Float(steps) * stepThreshold
                    let delta = Double(steps) * 0.05
                    self.dispatchBrightnessDelta(delta)
                }

            case .topMedia:
                // Stay in top strip; horizontal swipe triggers topAction
                if cy < (1.0 - edge - 0.09) {
                    self.resetSession()
                    return
                }
                let totalDX = (cx - self.startX) * self.sensitivity
                let swipeThreshold: Float = 0.14
                if !self.gestureTriggeredInSession && abs(totalDX) >= swipeThreshold && (timestamp - self.lastMediaTriggerTime) > 0.45 {
                    self.gestureTriggeredInSession = true
                    self.lastMediaTriggerTime = timestamp
                    let act = self.topAction
                    self.dispatchEdgeAction(act, isRightSwipe: totalDX > 0, zoneNameTR: "Üst Kenar", zoneNameEN: "Top Edge")
                }

            case .bottomCustom:
                // Stay in bottom strip; horizontal swipe triggers bottomAction
                if cy > (edge + 0.09) {
                    self.resetSession()
                    return
                }
                let totalDX = (cx - self.startX) * self.sensitivity
                let swipeThreshold: Float = 0.14
                if !self.gestureTriggeredInSession && abs(totalDX) >= swipeThreshold && (timestamp - self.lastBottomTriggerTime) > 0.50 {
                    self.gestureTriggeredInSession = true
                    self.lastBottomTriggerTime = timestamp
                    let act = self.bottomAction
                    self.dispatchEdgeAction(act, isRightSwipe: totalDX > 0, zoneNameTR: "Alt Kenar", zoneNameEN: "Bottom Edge")
                }

            case .none:
                break
            }
        }
    }

    private func activeAudioLabel(_ manager: DisplayAutomationManager) -> String {
        let rawAudioName = manager.audioDevices.first(where: { $0.id == manager.activeAudioDeviceID })?.name
        return rawAudioName.map { manager.lang.localizeSystemName($0) } ?? manager.lang.t("Ses", "Sound")
    }

    private func dispatchVolumeDelta(_ delta: Double) {
        DispatchQueue.main.async {
            let manager = DisplayAutomationManager.shared
            if let liveID = AudioEngine.shared.defaultOutputDeviceID(),
               let liveVol = AudioEngine.shared.getSystemVolumeInstant(for: liveID),
               liveVol.isFinite,
               abs(manager.masterVolume - Double(liveVol)) > 0.015 {
                manager.masterVolume = Double(liveVol)
                manager.isMuted = AudioEngine.shared.isMuted(for: liveID)
            }
            let base = manager.isMuted ? 0.0 : manager.masterVolume
            let next = max(0.0, min(1.0, base + delta))
            manager.setMasterVolume(next, userInitiated: true)
            let audioName = self.activeAudioLabel(manager)
            OSDHUDController.shared.showVolume(deviceName: audioName, value: next, isMuted: next < 0.005)
            self.lastStatusText = manager.lang.t("Sağ Kenar · Ses %\(Int(round(next * 100)))", "Right Edge · Volume \(Int(round(next * 100)))%")
        }
    }

    private func dispatchBrightnessDelta(_ delta: Double) {
        DispatchQueue.main.async {
            let manager = DisplayAutomationManager.shared
            let mouseLoc = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
            let screenID = (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            guard let display = manager.displays.first(where: { $0.id == screenID }) ?? manager.displays.first else { return }
            let current = manager.brightnessValues[display.id] ?? 0.5
            let next = max(0.05, min(1.0, current + delta))
            manager.setBrightness(next, for: display)
            OSDHUDController.shared.showBrightness(
                displayName: manager.lang.localizeSystemName(display.name),
                value: next,
                on: screen
            )
            self.lastStatusText = manager.lang.t("Sol Kenar · Parlaklık %\(Int(round(next * 100)))", "Left Edge · Brightness \(Int(round(next * 100)))%")
        }
    }

    private func postKeyCombo(keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    private func dispatchEdgeAction(_ action: TrackpadEdgeAction, isRightSwipe: Bool, zoneNameTR: String, zoneNameEN: String) {
        DispatchQueue.main.async {
            let manager = DisplayAutomationManager.shared
            switch action {
            case .disabled:
                return
            case .mediaNextPrev:
                if isRightSwipe {
                    MediaControllerBridge.shared.nextTrack()
                    self.lastStatusText = manager.lang.t("\(zoneNameTR) · Sonraki Parça ⏭", "\(zoneNameEN) · Next Track ⏭")
                } else {
                    MediaControllerBridge.shared.previousTrack()
                    self.lastStatusText = manager.lang.t("\(zoneNameTR) · Önceki Parça ⏮", "\(zoneNameEN) · Previous Track ⏮")
                }
            case .playPause:
                MediaControllerBridge.shared.togglePlayPause()
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Oynat / Duraklat ⏯", "\(zoneNameEN) · Play / Pause ⏯")
            case .muteToggle:
                manager.toggleMute()
                let audioName = self.activeAudioLabel(manager)
                OSDHUDController.shared.showVolume(
                    deviceName: audioName,
                    value: manager.isMuted ? 0.0 : manager.masterVolume,
                    isMuted: manager.isMuted
                )
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Sessize Al/Aç", "\(zoneNameEN) · Mute Toggle")
            case .nightShift:
                let nextState = manager.nightShiftDisabledByApp
                NightShiftBridge.shared.setEnabled(nextState)
                manager.nightShiftDisabledByApp = !nextState
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Gece Işığı Değiştirildi", "\(zoneNameEN) · Night Shift Toggled")
            case .notchToggle:
                manager.config.menuPrefs.notchHubEnabled.toggle()
                manager.saveConfig()
                NotchHubController.shared.syncVisibility()
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Çentik Paneli Değiştirildi", "\(zoneNameEN) · Notch Panel Toggled")
            case .missionControl:
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Mission Control", "\(zoneNameEN) · Mission Control")
            case .showDesktop:
                // F11 (keyCode 103) toggles Show Desktop on macOS
                self.postKeyCombo(keyCode: 103, flags: [])
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Masaüstünü Göster", "\(zoneNameEN) · Show Desktop")
            case .spaceSwitch:
                // Ctrl + Right Arrow (124) / Ctrl + Left Arrow (123)
                self.postKeyCombo(keyCode: isRightSwipe ? 124 : 123, flags: [.maskControl])
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Masaüstü Değiştirildi", "\(zoneNameEN) · Switched Space")
            case .screenshot:
                // Cmd + Shift + 4 (keyCode 21)
                self.postKeyCombo(keyCode: 21, flags: [.maskCommand, .maskShift])
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Ekran Görüntüsü", "\(zoneNameEN) · Screenshot")
            case .lockScreen:
                // Ctrl + Cmd + Q (keyCode 12)
                self.postKeyCombo(keyCode: 12, flags: [.maskControl, .maskCommand])
                self.lastStatusText = manager.lang.t("\(zoneNameTR) · Ekran Kilitlendi", "\(zoneNameEN) · Screen Locked")
            }
        }
    }
}
