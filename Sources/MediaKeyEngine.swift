import ApplicationServices
import Cocoa
import CoreGraphics

final class MediaKeyEngine {
    static let shared = MediaKeyEngine()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isObservingAccessibility = false
    private var isObservingWake = false

    private init() {}

    var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    /// H6: İzin ister ve Sistem Ayarları > Gizlilik > Erişilebilirlik bölümünü açar.
    func requestAccessibilityPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// H6: İlk açılışta (yalnızca bir kez) izin yoksa kullanıcıdan istenir; sessizce ölü kalmaz.
    func startWithFirstRunPrompt() {
        let key = "NotchDisplay.didPromptAccessibility"
        let defaults = AppIsolation.userDefaults
        let prompted = defaults.bool(forKey: key)
        if !AXIsProcessTrusted() && !prompted {
            defaults.set(true, forKey: key)
            start(promptIfNeeded: true)
        } else {
            start(promptIfNeeded: false)
        }
    }

    func start(promptIfNeeded: Bool = false) {
        observeAccessibilityChanges()
        observeSystemWake()

        let axTrusted = AXIsProcessTrusted()
        let listenTrusted = CGPreflightListenEventAccess()

        if promptIfNeeded && !axTrusted {
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }

        guard axTrusted else {
            stopTapOnly()
            logStatus("Klavye dinleyici beklemede: Erişilebilirlik izni yok (InputMonitoring=\(listenTrusted ? "Var" : "Yok")).")
            return
        }

        guard eventTap == nil else { return }

        // Yalnızca NX_SYSDEFINED (1 << 14) + keyDown (F1/F2 parlaklık 144/145) — gereksiz flagsChanged yükü yok
        let mask = CGEventMask(1 << 14) | CGEventMask(1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo = userInfo else { return Unmanaged.passUnretained(event) }
                let engine = Unmanaged<MediaKeyEngine>.fromOpaque(userInfo).takeUnretainedValue()
                return engine.handleEvent(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            logStatus("Klavye dinleyici başlatılamadı (CGEvent.tapCreate nil döndü; Giriş İzleme izni gerekebilir).")
            return
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        if let src = source {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            logStatus("Klavye medya tuşları aktif (F1/F2 parlaklık, F10/F11/F12 ses).")
        }
    }

    func stop() {
        stopTapOnly()
        if isObservingAccessibility {
            DistributedNotificationCenter.default().removeObserver(self)
            isObservingAccessibility = false
        }
        if isObservingWake {
            NSWorkspace.shared.notificationCenter.removeObserver(self)
            isObservingWake = false
        }
    }

    /// Madde 15: Tap timeout/uyku sonrası sessizce devre dışı kaldıysa yeniden kurar
    private func restartTap() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.stopTapOnly()
            if AXIsProcessTrusted() {
                self.start(promptIfNeeded: false)
            }
        }
    }

    private func observeSystemWake() {
        guard !isObservingWake else { return }
        isObservingWake = true
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    @objc private func handleSystemDidWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            guard AXIsProcessTrusted() else { return }
            if let tap = self.eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
                if !CGEvent.tapIsEnabled(tap: tap) {
                    self.restartTap()
                }
            } else {
                self.start(promptIfNeeded: false)
            }
        }
    }

    private func stopTapOnly() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        if let src = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            runLoopSource = nil
        }
    }

    private func logStatus(_ message: String) {
        print("[RefSwitch MediaKey] \(message)")
        DispatchQueue.main.async {
            DisplayAutomationManager.shared.appendLog(message)
        }
    }

    private func observeAccessibilityChanges() {
        guard !isObservingAccessibility else { return }
        isObservingAccessibility = true
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleAccessibilityChanged),
            name: NSNotification.Name("com.apple.accessibility.api"),
            object: nil
        )
    }

    @objc private func handleAccessibilityChanged() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self = self else { return }
            if AXIsProcessTrusted() {
                self.start(promptIfNeeded: false)
            } else {
                self.stopTapOnly()
            }
        }
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByUserInput {
            // H6 / Madde 15: Güvenli giriş bitince dinleyici yeniden etkinleştirilir; açılmazsa tap yeniden kurulur
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self else { return }
                if AXIsProcessTrusted(), let tap = self.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                    if !CGEvent.tapIsEnabled(tap: tap) {
                        self.restartTap()
                    }
                } else {
                    self.stopTapOnly()
                }
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .tapDisabledByTimeout {
            if AXIsProcessTrusted(), let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
                if !CGEvent.tapIsEnabled(tap: tap) {
                    restartTap()
                }
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.stopTapOnly()
                }
            }
            return Unmanaged.passUnretained(event)
        }

        // Apple Silicon / bazı klavyelerde F1/F2 keyDown 145/144 — normal yazma tuşlarında sıfır ek yük
        if type == .keyDown {
            if !event.flags.intersection([.maskAlternate, .maskShift, .maskControl, .maskCommand]).isEmpty {
                return Unmanaged.passUnretained(event)
            }
            let vk = event.getIntegerValueField(.keyboardEventKeycode)
            if vk == 144 {
                DispatchQueue.main.async { self.dispatchMediaKey(2) }
                return nil
            } else if vk == 145 {
                DispatchQueue.main.async { self.dispatchMediaKey(3) }
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        guard type.rawValue == 14,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }

        // H6: Option/Shift/Control/Command ile basılan sistem kısayolları (ör. Option+Parlaklık = Ekran ayarları) yutulmaz
        let mods = nsEvent.modifierFlags.intersection([.option, .shift, .control, .command])
        if !mods.isEmpty {
            return Unmanaged.passUnretained(event)
        }

        let data1 = nsEvent.data1
        let keyCode = (data1 & 0xFFFF0000) >> 16
        let keyFlags = data1 & 0x0000FFFF
        let keyState = (keyFlags & 0xFF00) >> 8
        let isKeyDown = (keyState == 0x0A)
        let isKeyUp = (keyState == 0x0B)

        // 0: VolUp, 1: VolDown, 2: BrightUp, 3: BrightDown, 7: Mute
        let handledCodes = [0, 1, 2, 3, 7]
        guard handledCodes.contains(keyCode) else {
            return Unmanaged.passUnretained(event)
        }

        if isKeyDown {
            DispatchQueue.main.async {
                self.dispatchMediaKey(keyCode)
            }
        }

        if isKeyDown || isKeyUp {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func dispatchMediaKey(_ keyCode: Int) {
        let manager = DisplayAutomationManager.shared
        // Küçük adımlı ("tık tık tık") hassas ses/parlaklık adımı (%2.5)
        let step = 0.025

        // Madde 15: Ses tuşlarına basıldığında varsayılan ses cihazı ve canlı ses düzeyi bayat kalmış olabilir; önce yenile
        if keyCode == 0 || keyCode == 1 || keyCode == 7 {
            if let liveID = AudioEngine.shared.defaultOutputDeviceID() {
                if manager.activeAudioDeviceID != liveID {
                    manager.refreshAudioState()
                } else if let liveVol = AudioEngine.shared.getSystemVolumeInstant(for: liveID), liveVol.isFinite {
                    let liveDouble = Double(liveVol)
                    if abs(manager.masterVolume - liveDouble) > 0.015 {
                        manager.masterVolume = liveDouble
                    }
                    manager.isMuted = AudioEngine.shared.isMuted(for: liveID)
                }
            }
        }

        let rawAudioName = manager.audioDevices.first(where: { $0.id == manager.activeAudioDeviceID })?.name
        let activeAudioName = rawAudioName.map { manager.lang.localizeSystemName($0) } ?? manager.lang.t("Ses", "Sound")

        switch keyCode {
        case 0:
            let base = manager.isMuted ? 0.0 : manager.masterVolume
            let next = min(1.0, base + step)
            manager.setMasterVolume(next, userInitiated: true)
            OSDHUDController.shared.showVolume(deviceName: activeAudioName, value: next, isMuted: false)
        case 1:
            let next = max(0.0, manager.masterVolume - step)
            manager.setMasterVolume(next, userInitiated: true)
            OSDHUDController.shared.showVolume(deviceName: activeAudioName, value: next, isMuted: next < 0.005)
        case 7:
            manager.toggleMute()
            OSDHUDController.shared.showVolume(
                deviceName: activeAudioName,
                value: manager.isMuted ? 0.0 : manager.masterVolume,
                isMuted: manager.isMuted
            )
        case 2, 3:
            let mouseLoc = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
            let screenID = (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            let target = manager.displays.first(where: { $0.id == screenID }) ?? manager.displays.first
            if let display = target {
                let current = manager.brightnessValues[display.id] ?? 0.5
                let delta = (keyCode == 2) ? step : -step
                let next = min(1.0, max(0.0, current + delta))
                manager.setBrightness(next, for: display)
                OSDHUDController.shared.showBrightness(displayName: manager.lang.localizeSystemName(display.name), value: next, on: screen)
            }
        default:
            break
        }
    }
}
