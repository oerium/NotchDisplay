import Cocoa
import CoreGraphics
import Darwin
import Foundation
import IOKit

// MARK: - Brightness Control Mode

enum BrightnessControlMode: String {
    case appleNative = "Donanım (Apple)"
    case ddcHardware = "Donanım (DDC)"
    case softwareGamma = "Yazılım (Gamma)"

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .appleNative: return lang.t("Donanım (Apple)", "Hardware (Apple)")
        case .ddcHardware: return lang.t("Donanım (DDC)", "Hardware (DDC)")
        case .softwareGamma: return lang.t("Yazılım (Gamma)", "Software (Gamma)")
        }
    }
}

// MARK: - Built-in Display Brightness (DisplayServices.framework via dlopen)

final class BuiltInBrightnessBridge {
    static let shared = BuiltInBrightnessBridge()

    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChangeBrightnessFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias BrightnessChangedFn = @convention(c) (CGDirectDisplayID, Double) -> Void

    private var getFn: GetBrightnessFn?
    private var setFn: SetBrightnessFn?
    private var canChangeFn: CanChangeBrightnessFn?
    private var changedFn: BrightnessChangedFn?

    private init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_NOW) else { return }

        if let sym = dlsym(handle, "DisplayServicesGetBrightness") {
            getFn = unsafeBitCast(sym, to: GetBrightnessFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesSetBrightness") {
            setFn = unsafeBitCast(sym, to: SetBrightnessFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesCanChangeBrightness") {
            canChangeFn = unsafeBitCast(sym, to: CanChangeBrightnessFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesBrightnessChanged") {
            changedFn = unsafeBitCast(sym, to: BrightnessChangedFn.self)
        }
    }

    func canChangeBrightness(for displayID: CGDirectDisplayID) -> Bool {
        guard let canChangeFn = canChangeFn else { return true }
        return canChangeFn(displayID)
    }

    func getBrightness(for displayID: CGDirectDisplayID) -> Float? {
        guard let getFn = getFn else { return nil }
        var value: Float = 0
        guard getFn(displayID, &value) == 0 else { return nil }
        return max(0, min(1, value))
    }

    @discardableResult
    func setBrightness(_ value: Float, for displayID: CGDirectDisplayID) -> Bool {
        guard let setFn = setFn else { return false }
        let clamped = max(0, min(1, value))
        let rc = setFn(displayID, clamped)
        if rc == 0 {
            changedFn?(displayID, Double(clamped))
            return true
        }
        return false
    }
}

// MARK: - External Monitor DDC/CI over IOAVService (Apple Silicon, zero link-time private deps)

final class DDCController {
    static let shared = DDCController()

    private typealias CreateAVServiceFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<AnyObject>?
    private typealias WriteI2CFn = @convention(c) (AnyObject, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private typealias ReadI2CFn = @convention(c) (AnyObject, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    private var createFn: CreateAVServiceFn?
    private var writeFn: WriteI2CFn?
    private var readFn: ReadI2CFn?

    private let ddcQueue = DispatchQueue(label: "com.refswitch.ddc.serial")
    private let flagLock = NSLock()
    private var cachedHasExternalDDC: Bool = false
    private var cachedServices: [AnyObject] = []
    private var pendingWrites: [String: DispatchWorkItem] = [:]

    static let vcpBrightness: UInt8 = 0x10
    static let vcpContrast: UInt8 = 0x12
    static let vcpAudioVolume: UInt8 = 0x62
    static let vcpAudioMute: UInt8 = 0x8D

    private init() {
        _ = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY)
        let handle = dlopen(nil, RTLD_LAZY)
        if let sym = dlsym(handle, "IOAVServiceCreateWithService") {
            createFn = unsafeBitCast(sym, to: CreateAVServiceFn.self)
        }
        if let sym = dlsym(handle, "IOAVServiceWriteI2C") {
            writeFn = unsafeBitCast(sym, to: WriteI2CFn.self)
        }
        if let sym = dlsym(handle, "IOAVServiceReadI2C") {
            readFn = unsafeBitCast(sym, to: ReadI2CFn.self)
        }
        ddcQueue.async { [weak self] in
            self?.refreshServicesLocked()
        }
    }

    var hasExternalDDC: Bool {
        flagLock.lock()
        let value = cachedHasExternalDDC
        flagLock.unlock()
        return value
    }

    func refreshServices() {
        ddcQueue.sync {
            refreshServicesLocked()
        }
    }

    private func refreshServicesLocked() {
        cachedServices = discoverExternalAVServices()
        let available = createFn != nil && writeFn != nil && !cachedServices.isEmpty
        flagLock.lock()
        cachedHasExternalDDC = available
        flagLock.unlock()
    }

    private func discoverExternalAVServices() -> [AnyObject] {
        guard let createFn = createFn else { return [] }
        var services: [AnyObject] = []
        var iterator: io_iterator_t = 0

        let matching = IOServiceMatching("DCPAVServiceProxy")
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        while true {
            let entry = IOIteratorNext(iterator)
            if entry == 0 { break }
            defer { IOObjectRelease(entry) }

            if let locProp = IORegistryEntryCreateCFProperty(
                entry,
                "Location" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? String, locProp == "External" {
                if let avService = createFn(kCFAllocatorDefault, entry)?.takeRetainedValue() {
                    services.append(avService)
                }
            }
        }
        return services
    }

    func readVCP(_ vcp: UInt8, externalIndex: Int) -> (current: Int, max: Int)? {
        guard let writeFn = writeFn, let readFn = readFn else { return nil }
        return ddcQueue.sync {
            guard !cachedServices.isEmpty else { return nil }
            let idx = min(max(0, externalIndex), cachedServices.count - 1)
            let service = cachedServices[idx]

            var request: [UInt8] = [0x82, 0x01, vcp, 0x00]
            var checksum: UInt8 = 0x6E ^ 0x51
            for i in 0..<(request.count - 1) { checksum ^= request[i] }
            request[request.count - 1] = checksum

            let writeRC = request.withUnsafeMutableBytes { ptr in
                writeFn(service, 0x37, 0x51, ptr.baseAddress!, UInt32(ptr.count))
            }
            guard writeRC == KERN_SUCCESS else { return nil }

            usleep(45_000)

            var reply = [UInt8](repeating: 0, count: 12)
            let readRC = reply.withUnsafeMutableBytes { ptr in
                readFn(service, 0x37, 0x51, ptr.baseAddress!, UInt32(ptr.count))
            }
            guard readRC == KERN_SUCCESS, reply[0] == 0x6E else { return nil }

            let maxVal = (Int(reply[6]) << 8) | Int(reply[7])
            let curVal = (Int(reply[8]) << 8) | Int(reply[9])
            guard maxVal > 0 else { return nil }
            return (curVal, maxVal)
        }
    }

    func writeVCPCoalesced(_ vcp: UInt8, value: UInt16, externalIndex: Int) {
        let key = "\(externalIndex)-\(vcp)"
        ddcQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingWrites[key]?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.performWriteVCP(vcp, value: value, externalIndex: externalIndex)
            }
            self.pendingWrites[key] = item
            self.ddcQueue.asyncAfter(deadline: .now() + 0.04, execute: item)
        }
    }

    @discardableResult
    private func performWriteVCP(_ vcp: UInt8, value: UInt16, externalIndex: Int) -> Bool {
        guard let writeFn = writeFn, !cachedServices.isEmpty else { return false }
        let idx = min(max(0, externalIndex), cachedServices.count - 1)
        let service = cachedServices[idx]

        let hi = UInt8((value >> 8) & 0xFF)
        let lo = UInt8(value & 0xFF)
        var packet: [UInt8] = [0x84, 0x03, vcp, hi, lo, 0x00]
        var checksum: UInt8 = 0x6E ^ 0x51
        for i in 0..<(packet.count - 1) { checksum ^= packet[i] }
        packet[packet.count - 1] = checksum

        let rc = packet.withUnsafeMutableBytes { ptr in
            writeFn(service, 0x37, 0x51, ptr.baseAddress!, UInt32(ptr.count))
        }
        usleep(45_000)
        return rc == KERN_SUCCESS
    }
}

// MARK: - Unified Brightness & Contrast Engine (Apple Native + DDC/CI + Per-Display Gamma)

struct WhiteDimmingParams: Equatable {
    var enabled: Bool = false
    var strength: Float = 0.72    // 0.0 ... 1.0 (parlak beyazları kısma şiddeti)
    var overallDim: Float = 0.18  // 0.0 ... 0.50 (genel parlaklık düşüşü)
    var clarity: Float = 0.55     // 0.0 ... 1.0 (koyu metin keskinliği & mikro-kontrast)
    var threshold: Float = 0.65   // 0.45 ... 0.90 (kısmaya başlama eşiği)
    var warmth: Float = 0.35      // -1.0 (serin) ... 0.0 (nötr) ... +1.0 (sıcak kağıt)
}

enum WhiteDimmingApplyStatus: Equatable {
    case off
    case applied
    case suspended
    case hdrBlocked
    case failed(Int32)

    var isEffectivelyActive: Bool {
        self == .applied
    }

    func warningMessage(_ lang: AppLanguage) -> String? {
        switch self {
        case .hdrBlocked:
            return lang.t(
                "Bu ekranda HDR/EDR veya referans kilidi aktif; macOS beyaz yumuşatma eğrisini sınırlandırıyor olabilir.",
                "HDR/EDR or reference lock is active on this display; macOS may restrict white-softening curves."
            )
        case .failed(let code):
            return lang.t(
                "macOS bu ekranda beyaz yumuşatma tablosunu reddetti (hata \(code)). HDR veya renk yönetimini kontrol edin.",
                "macOS rejected the white-softening transfer table on this display (error \(code)). Check HDR or color settings."
            )
        default:
            return nil
        }
    }
}

final class BrightnessEngine {
    static let shared = BrightnessEngine()

    private let stateLock = NSLock()
    private var softwareLevels: [CGDirectDisplayID: Float] = [:]
    private var whiteDimmingSettings: [CGDirectDisplayID: WhiteDimmingParams] = [:]
    private var lastApplyStatus: [CGDirectDisplayID: WhiteDimmingApplyStatus] = [:]
    private var transitionGeneration: [CGDirectDisplayID: UInt64] = [:]
    private let transitionQueue = DispatchQueue(label: "com.notchdisplay.gamma.transition", qos: .userInteractive)
    private var isWhiteDimmingSuspended: Bool = false
    private var ddcSupportedCache: [CGDirectDisplayID: Bool] = [:]
    private var ddcMaxBrightness: [CGDirectDisplayID: Int] = [:]
    private var ddcMaxContrast: [CGDirectDisplayID: Int] = [:]
    /// H5: DDC "desteklenmiyor" sonucu kalıcı değildir; 60 sn sonra veya uyanma / monitör tak-çıkar sonrası yeniden denenir
    private var ddcFailedAt: [CGDirectDisplayID: Date] = [:]

    private init() {
        let wake = NSWorkspace.shared.notificationCenter
        wake.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
            self?.invalidateDDCCache()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: nil) { [weak self] _ in
            self?.invalidateDDCCache()
        }
    }

    func invalidateDDCCache() {
        stateLock.lock()
        ddcSupportedCache.removeAll()
        ddcFailedAt.removeAll()
        stateLock.unlock()
        DDCController.shared.refreshServices()
    }

    func refreshDisplays() {
        DDCController.shared.refreshServices()
    }

    func externalIndex(for displayID: CGDirectDisplayID, allDisplays: [DisplayInfo]) -> Int {
        let externals = allDisplays.filter { !$0.isBuiltIn }
        return externals.firstIndex(where: { $0.id == displayID }) ?? 0
    }

    func isBrightnessLocked(for display: DisplayInfo) -> Bool {
        guard display.isBuiltIn else { return false }
        return !BuiltInBrightnessBridge.shared.canChangeBrightness(for: display.id)
    }

    func controlMode(for display: DisplayInfo, allDisplays: [DisplayInfo], useDDC: Bool = true) -> BrightnessControlMode {
        if display.isBuiltIn {
            return .appleNative
        }
        guard useDDC else { return .softwareGamma }

        stateLock.lock()
        var cached = ddcSupportedCache[display.id]
        if cached == false, let failed = ddcFailedAt[display.id], Date().timeIntervalSince(failed) > 60 {
            ddcSupportedCache[display.id] = nil
            cached = nil
        }
        stateLock.unlock()
        if let cached = cached {
            return cached ? .ddcHardware : .softwareGamma
        }

        let idx = externalIndex(for: display.id, allDisplays: allDisplays)
        if let reading = DDCController.shared.readVCP(DDCController.vcpBrightness, externalIndex: idx) {
            stateLock.lock()
            ddcSupportedCache[display.id] = true
            ddcMaxBrightness[display.id] = reading.max
            stateLock.unlock()
            return .ddcHardware
        }

        stateLock.lock()
        ddcSupportedCache[display.id] = false
        ddcFailedAt[display.id] = Date()
        stateLock.unlock()
        return .softwareGamma
    }

    func getBrightness(for display: DisplayInfo, allDisplays: [DisplayInfo], useDDC: Bool = true) -> Float {
        if display.isBuiltIn {
            return BuiltInBrightnessBridge.shared.getBrightness(for: display.id) ?? 0.75
        }
        let mode = controlMode(for: display, allDisplays: allDisplays, useDDC: useDDC)
        if mode == .ddcHardware {
            let idx = externalIndex(for: display.id, allDisplays: allDisplays)
            if let reading = DDCController.shared.readVCP(DDCController.vcpBrightness, externalIndex: idx),
               reading.max > 0 {
                stateLock.lock()
                ddcMaxBrightness[display.id] = reading.max
                stateLock.unlock()
                return Float(reading.current) / Float(reading.max)
            }
        }
        stateLock.lock()
        let fallback = softwareLevels[display.id] ?? 1.0
        stateLock.unlock()
        return fallback
    }

    func softwareBrightness(for displayID: CGDirectDisplayID) -> Float? {
        stateLock.lock()
        let val = softwareLevels[displayID]
        stateLock.unlock()
        return val
    }

    func clearSoftwareBrightness(for displayID: CGDirectDisplayID) {
        stateLock.lock()
        let had = softwareLevels.removeValue(forKey: displayID) != nil
        let params = whiteDimmingSettings[displayID] ?? WhiteDimmingParams(enabled: false)
        let suspended = isWhiteDimmingSuspended
        stateLock.unlock()
        if had {
            applyCombinedTransferTable(
                for: displayID,
                softwareLevel: 1.0,
                params: suspended ? WhiteDimmingParams(enabled: false) : params
            )
        }
    }

    func setBrightness(_ level: Float, for display: DisplayInfo, allDisplays: [DisplayInfo], useDDC: Bool = true) {
        let clamped = max(0.0, min(1.0, level))

        if display.isBuiltIn {
            let canHW = BuiltInBrightnessBridge.shared.canChangeBrightness(for: display.id)
            if canHW, BuiltInBrightnessBridge.shared.setBrightness(clamped, for: display.id) {
                clearSoftwareBrightness(for: display.id)
                return
            }
            // Referans modu donanım parlaklığını kilitlediğinde yazılım kısma ile kesintisiz çalış.
            applyGammaBrightness(max(0.10, clamped), to: display.id)
            return
        }

        // Ana iş parçacığında asla senkron DDC okuma (usleep) yapma; önbellekteki modu kullan.
        stateLock.lock()
        let cachedDDC = ddcSupportedCache[display.id]
        let maxVal = ddcMaxBrightness[display.id] ?? 100
        stateLock.unlock()

        let useHardwareDDC = useDDC && (cachedDDC ?? DDCController.shared.hasExternalDDC)
        if useHardwareDDC {
            let idx = externalIndex(for: display.id, allDisplays: allDisplays)
            let rawValue = UInt16((Double(clamped) * Double(maxVal)).rounded())
            DDCController.shared.writeVCPCoalesced(DDCController.vcpBrightness, value: rawValue, externalIndex: idx)
        } else {
            applyGammaBrightness(max(0.05, clamped), to: display.id)
        }
    }

    func getContrast(for display: DisplayInfo, allDisplays: [DisplayInfo]) -> Float? {
        guard !display.isBuiltIn else { return nil }
        let idx = externalIndex(for: display.id, allDisplays: allDisplays)
        if let reading = DDCController.shared.readVCP(DDCController.vcpContrast, externalIndex: idx),
           reading.max > 0 {
            stateLock.lock()
            ddcMaxContrast[display.id] = reading.max
            stateLock.unlock()
            return Float(reading.current) / Float(reading.max)
        }
        return nil
    }

    func setContrast(_ level: Float, for display: DisplayInfo, allDisplays: [DisplayInfo]) {
        guard !display.isBuiltIn else { return }
        let clamped = max(0.0, min(1.0, level))
        let idx = externalIndex(for: display.id, allDisplays: allDisplays)
        stateLock.lock()
        let maxVal = ddcMaxContrast[display.id] ?? 100
        stateLock.unlock()
        let rawValue = UInt16((Double(clamped) * Double(maxVal)).rounded())
        DDCController.shared.writeVCPCoalesced(DDCController.vcpContrast, value: rawValue, externalIndex: idx)
    }

    func whiteDimmingStatus(for displayID: CGDirectDisplayID) -> WhiteDimmingApplyStatus {
        stateLock.lock()
        let status = lastApplyStatus[displayID] ?? .off
        stateLock.unlock()
        return status
    }

    @discardableResult
    func setWhiteDimming(_ params: WhiteDimmingParams, for displayID: CGDirectDisplayID) -> WhiteDimmingApplyStatus {
        var clean = params
        clean.strength = max(0.0, min(1.0, params.strength))
        clean.overallDim = max(0.0, min(0.50, params.overallDim))
        clean.clarity = max(0.0, min(1.0, params.clarity))
        clean.threshold = max(0.45, min(0.90, params.threshold))
        clean.warmth = max(-1.0, min(1.0, params.warmth))

        stateLock.lock()
        whiteDimmingSettings[displayID] = clean
        transitionGeneration[displayID] = (transitionGeneration[displayID] ?? 0) &+ 1
        let swLevel = softwareLevels[displayID] ?? 1.0
        let suspended = isWhiteDimmingSuspended
        stateLock.unlock()

        if !clean.enabled {
            let st = applyCombinedTransferTable(for: displayID, softwareLevel: swLevel, params: WhiteDimmingParams(enabled: false))
            let finalSt: WhiteDimmingApplyStatus = (st == .applied || st == .off) ? .off : st
            stateLock.lock()
            lastApplyStatus[displayID] = finalSt
            stateLock.unlock()
            return finalSt
        }

        if suspended {
            _ = applyCombinedTransferTable(for: displayID, softwareLevel: swLevel, params: WhiteDimmingParams(enabled: false))
            stateLock.lock()
            lastApplyStatus[displayID] = .suspended
            stateLock.unlock()
            return .suspended
        }

        let st = applyCombinedTransferTable(for: displayID, softwareLevel: swLevel, params: clean)
        stateLock.lock()
        lastApplyStatus[displayID] = st
        stateLock.unlock()
        return st
    }

    func setWhiteDimmingSuspended(_ suspended: Bool, displayIDs: [CGDirectDisplayID], smooth: Bool = true) {
        stateLock.lock()
        if isWhiteDimmingSuspended == suspended {
            stateLock.unlock()
            return
        }
        isWhiteDimmingSuspended = suspended
        let snapshotSettings = whiteDimmingSettings
        let snapshotLevels = softwareLevels
        stateLock.unlock()

        for id in displayIDs {
            let params = snapshotSettings[id] ?? WhiteDimmingParams(enabled: false)
            guard params.enabled else { continue }
            let swLevel = snapshotLevels[id] ?? 1.0

            stateLock.lock()
            let gen = (transitionGeneration[id] ?? 0) &+ 1
            transitionGeneration[id] = gen
            stateLock.unlock()

            if !smooth {
                let st = applyCombinedTransferTable(
                    for: id,
                    softwareLevel: swLevel,
                    params: suspended ? WhiteDimmingParams(enabled: false) : params
                )
                stateLock.lock()
                lastApplyStatus[id] = suspended ? .suspended : st
                stateLock.unlock()
                continue
            }

            // Uygulama geçişinde ani beyaz parlamayı önlemek için 5 adımlı yumuşak geçiş (~125ms)
            let steps = 5
            for step in 1...steps {
                let progress = Float(step) / Float(steps)
                let factor: Float = suspended ? (1.0 - progress) : progress
                let delay = Double(step - 1) * 0.025
                transitionQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self = self else { return }
                    self.stateLock.lock()
                    let currentGen = self.transitionGeneration[id] ?? 0
                    self.stateLock.unlock()
                    guard currentGen == gen else { return }

                    var stepParams = params
                    if factor <= 0.001 {
                        stepParams.enabled = false
                    } else {
                        stepParams.strength = params.strength * factor
                        stepParams.overallDim = params.overallDim * factor
                        stepParams.clarity = params.clarity * factor
                        stepParams.warmth = params.warmth * factor
                    }
                    let st = self.applyCombinedTransferTable(for: id, softwareLevel: swLevel, params: stepParams)
                    if step == steps {
                        self.stateLock.lock()
                        if (self.transitionGeneration[id] ?? 0) == gen {
                            self.lastApplyStatus[id] = suspended ? .suspended : st
                        }
                        self.stateLock.unlock()
                    }
                }
            }
        }
    }

    func resetGamma() {
        stateLock.lock()
        softwareLevels.removeAll()
        whiteDimmingSettings.removeAll()
        lastApplyStatus.removeAll()
        transitionGeneration.removeAll()
        isWhiteDimmingSuspended = false
        stateLock.unlock()
        CGDisplayRestoreColorSyncSettings()
    }

    private func isDisplayInActiveHDR(_ displayID: CGDirectDisplayID) -> Bool {
        let check: () -> Bool = {
            for screen in NSScreen.screens {
                guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                      num.uint32Value == displayID else { continue }
                return screen.maximumExtendedDynamicRangeColorComponentValue > 1.08
            }
            return false
        }
        return Thread.isMainThread ? check() : DispatchQueue.main.sync(execute: check)
    }

    private func applyGammaBrightness(_ level: Float, to displayID: CGDirectDisplayID) {
        stateLock.lock()
        softwareLevels[displayID] = level
        let params = whiteDimmingSettings[displayID] ?? WhiteDimmingParams(enabled: false)
        let suspended = isWhiteDimmingSuspended
        stateLock.unlock()

        _ = applyCombinedTransferTable(
            for: displayID,
            softwareLevel: level,
            params: suspended ? WhiteDimmingParams(enabled: false) : params
        )
    }

    /// 4 aşamalı monotonik göz konforu ve netlik LUT eğrisi:
    /// 1) Netlik (Clarity S-eğrisi): koyu metin ve kenar kontrastını derinleştirerek algılanan netliği artırır.
    /// 2) Beyaz Kısma (Soft-Knee Roll-Off): parlak beyaz tavanını %42'ye kadar yumuşakça aşağı çeker.
    /// 3) Genel Parlaklık Düşüşü: genel ekran ışımasını ek %50'ye kadar düşürür.
    /// 4) Beyaz Tonu (Sıcaklık): mavi-beyaz parlamayı koyu metinleri bozmadan dengeler.
    @discardableResult
    private func applyCombinedTransferTable(
        for displayID: CGDirectDisplayID,
        softwareLevel: Float,
        params: WhiteDimmingParams
    ) -> WhiteDimmingApplyStatus {
        let tableSize = 256
        var redTable = [CGGammaValue](repeating: 0, count: tableSize)
        var greenTable = [CGGammaValue](repeating: 0, count: tableSize)
        var blueTable = [CGGammaValue](repeating: 0, count: tableSize)

        let swScale: Float = softwareLevel >= 0.995 ? 1.0 : softwareLevel
        let active = params.enabled && (params.strength > 0.005 || params.overallDim > 0.005 || params.clarity > 0.005 || abs(params.warmth) > 0.005)

        let clarity = params.clarity
        let strength = params.strength
        let overallScale = 1.0 - params.overallDim
        let whiteCap = max(0.45, 1.0 - 0.42 * strength)
        let kneeStart = min(params.threshold, whiteCap * 0.82)
        let kneeSpan = max(0.04, whiteCap - kneeStart)
        let shoulderA: Float = 1.8 * strength
        let warmth = params.warmth
        let pivot: Float = 0.52

        for i in 0..<tableSize {
            let x = Float(i) / Float(tableSize - 1)
            var yR = x
            var yG = x
            var yB = x

            if active {
                // 1. Netlik (S-Curve): Koyu metinleri derinleştirip orta ton ayrımını keskinleştir
                var c = x
                if clarity > 0.005 {
                    if x < pivot {
                        c = pivot * powf(x / pivot, 1.0 + 0.48 * clarity)
                    } else {
                        c = 1.0 - (1.0 - pivot) * powf((1.0 - x) / (1.0 - pivot), 1.0 + 0.24 * clarity)
                    }
                }

                // 2. Beyaz Kısma (Monotonik Soft-Knee Roll-Off)
                var baseY = c
                if strength > 0.005 && c > kneeStart {
                    let u = (c - kneeStart) / max(0.001, 1.0 - kneeStart)
                    let compressed = ((1.0 + shoulderA) * u) / (1.0 + shoulderA * u)
                    baseY = kneeStart + kneeSpan * compressed
                }

                // 3. Genel Parlaklık Düşüşü
                baseY *= overallScale

                // 4. Beyaz Tonu / Sıcaklık (aydınlık alanlarda yumuşak mavi ışık dengeleme)
                let tintWeight = powf(max(0.0, (x - 0.20) / 0.80), 1.25)
                if warmth > 0.005 {
                    yR = baseY
                    yG = baseY * (1.0 - 0.045 * warmth * tintWeight)
                    yB = baseY * (1.0 - 0.165 * warmth * tintWeight)
                } else if warmth < -0.005 {
                    let cool = -warmth
                    yR = baseY * (1.0 - 0.10 * cool * tintWeight)
                    yG = baseY * (1.0 - 0.03 * cool * tintWeight)
                    yB = baseY
                } else {
                    yR = baseY
                    yG = baseY
                    yB = baseY
                }
            }

            redTable[i] = max(0.0, min(1.0, yR * swScale))
            greenTable[i] = max(0.0, min(1.0, yG * swScale))
            blueTable[i] = max(0.0, min(1.0, yB * swScale))
        }

        let err = CGSetDisplayTransferByTable(displayID, UInt32(tableSize), redTable, greenTable, blueTable)
        if err != .success {
            return isDisplayInActiveHDR(displayID) ? .hdrBlocked : .failed(err.rawValue)
        }
        if !active {
            return .off
        }
        if isDisplayInActiveHDR(displayID) {
            return .hdrBlocked
        }
        return .applied
    }
}
