import Cocoa
import CoreGraphics
import ColorSync
import Foundation

// MARK: - Data Models

enum DisplayArrangementSide: String, CaseIterable, Identifiable {
    case left
    case right
    case top
    case bottom

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .left: return lang.t("Sol", "Left")
        case .right: return lang.t("Sağ", "Right")
        case .top: return lang.t("Üst", "Top")
        case .bottom: return lang.t("Alt", "Bottom")
        }
    }

    var iconName: String {
        switch self {
        case .left: return "arrow.left.to.line"
        case .right: return "arrow.right.to.line"
        case .top: return "arrow.up.to.line"
        case .bottom: return "arrow.down.to.line"
        }
    }
}

struct DisplayInfo: Identifiable, Hashable {
    let id: CGDirectDisplayID
    let uniqueKey: String
    let name: String
    let isBuiltIn: Bool
    let isMain: Bool
    let isMirrored: Bool
    let originX: Int
    let originY: Int
    let logicalWidth: Int
    let logicalHeight: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let refreshRateHz: Int
    let availableRefreshRates: [Int]
    let rotationDegrees: Int
    let canRotate: Bool
    let isHiDPI: Bool
    let supportsReferenceModes: Bool
    let availableReferenceModes: [String]
    let activeReferenceMode: String?
    let activeICCProfileName: String?

    var resolutionSummary: String {
        if isHiDPI {
            return "\(logicalWidth)×\(logicalHeight) (\(pixelWidth)×\(pixelHeight) HiDPI)"
        }
        return "\(pixelWidth)×\(pixelHeight) (1x)"
    }

    func qualityNote(_ lang: AppLanguage) -> String? {
        if !isBuiltIn && refreshRateHz > 0 && refreshRateHz < 50 {
            return lang.t(
                "Yenileme hızı düşük (\(refreshRateHz) Hz) — USB-C/DP kablo veya bağlantı ayarını kontrol edin.",
                "Low refresh rate (\(refreshRateHz) Hz) — check your USB-C/DisplayPort cable or display settings."
            )
        }
        if !isBuiltIn && !isHiDPI && pixelWidth >= 2560 {
            return lang.t(
                "HiDPI (Retina) kapalı — en net yazı ve arayüz için Sistem Ayarları > Ekranlar'dan HiDPI ölçek seçin.",
                "HiDPI (Retina) is off — pick a HiDPI scaled resolution in System Settings > Displays for sharpest text."
            )
        }
        return nil
    }
}

struct ICCProfileInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
}

enum ColorTargetType: String, Codable, Hashable {
    case none
    case referenceMode
    case iccProfile
}

struct ColorTarget: Codable, Hashable {
    var type: ColorTargetType
    var value: String
    var displayName: String

    static let none = ColorTarget(type: .none, value: "", displayName: "Değiştirme")

    func localizedDisplayName(_ lang: AppLanguage) -> String {
        type == .none ? lang.t("Değiştirme", "Do Not Change") : displayName
    }
}

// MARK: - Private MonitorPanel.framework Bridge (Dynamic, Header-Free, Memory-Safe)

final class MonitorPanelBridge {
    static let shared = MonitorPanelBridge()
    private var isLoaded = false

    private typealias SetActivePresetIMP = @convention(c) (AnyObject, Selector, AnyObject) -> ObjCBool
    private typealias SetOrientationIMP = @convention(c) (AnyObject, Selector, Int32) -> Void

    private init() {
        let path = "/System/Library/PrivateFrameworks/MonitorPanel.framework"
        if let bundle = Bundle(path: path) {
            isLoaded = bundle.load()
        }
    }

    func snapshotMPDisplays() -> [CGDirectDisplayID: NSObject] {
        guard isLoaded,
              let cls = NSClassFromString("MPDisplayMgr") as? NSObject.Type else {
            return [:]
        }
        let mgr = cls.init()
        guard mgr.responds(to: NSSelectorFromString("displays")),
              let list = mgr.value(forKey: "displays") as? [NSObject] else {
            return [:]
        }
        var map: [CGDirectDisplayID: NSObject] = [:]
        for disp in list {
            if disp.responds(to: NSSelectorFromString("displayID")),
               let num = disp.value(forKey: "displayID") as? NSNumber {
                map[num.uint32Value] = disp
            }
        }
        return map
    }

    func supportsReferenceModes(mpDisplay: NSObject?) -> Bool {
        guard let disp = mpDisplay,
              disp.responds(to: NSSelectorFromString("hasPresets")),
              let has = disp.value(forKey: "hasPresets") as? NSNumber else {
            return false
        }
        return has.boolValue
    }

    func availableReferenceModes(mpDisplay: NSObject?) -> [String] {
        guard let disp = mpDisplay,
              disp.responds(to: NSSelectorFromString("presets")),
              let presets = disp.value(forKey: "presets") as? [NSObject] else {
            return []
        }
        var names: [String] = []
        for preset in presets {
            if preset.responds(to: NSSelectorFromString("isValid")),
               let valid = preset.value(forKey: "isValid") as? NSNumber,
               !valid.boolValue {
                continue
            }
            if preset.responds(to: NSSelectorFromString("presetName")),
               let name = preset.value(forKey: "presetName") as? String,
               !name.isEmpty {
                names.append(name)
            }
        }
        return names
    }

    func activeReferenceMode(mpDisplay: NSObject?) -> String? {
        guard let disp = mpDisplay,
              disp.responds(to: NSSelectorFromString("activePreset")),
              let active = disp.value(forKey: "activePreset") as? NSObject,
              active.responds(to: NSSelectorFromString("presetName")) else {
            return nil
        }
        return active.value(forKey: "presetName") as? String
    }

    func displayName(mpDisplay: NSObject?) -> String? {
        guard let disp = mpDisplay,
              disp.responds(to: NSSelectorFromString("displayName")) else {
            return nil
        }
        return disp.value(forKey: "displayName") as? String
    }

    @discardableResult
    func setReferenceMode(named targetName: String, for displayID: CGDirectDisplayID) -> Bool {
        guard let disp = snapshotMPDisplays()[displayID],
              disp.responds(to: NSSelectorFromString("presets")),
              let presets = disp.value(forKey: "presets") as? [NSObject] else {
            return false
        }

        guard let match = presets.first(where: { preset in
            guard preset.responds(to: NSSelectorFromString("presetName")),
                  let name = preset.value(forKey: "presetName") as? String else {
                return false
            }
            return name == targetName
        }) else {
            return false
        }

        let sel = NSSelectorFromString("setActivePreset:")
        guard disp.responds(to: sel), let imp = disp.method(for: sel) else {
            return false
        }
        let fn = unsafeBitCast(imp, to: SetActivePresetIMP.self)
        let success = fn(disp, sel, match).boolValue

        DistributedNotificationCenter.default().post(
            name: NSNotification.Name("com.apple.ControlCenter.DisplayChanged"),
            object: nil
        )
        return success
    }

    func canChangeOrientation(mpDisplay: NSObject?) -> Bool {
        guard let disp = mpDisplay,
              disp.responds(to: NSSelectorFromString("canChangeOrientation")),
              let val = disp.value(forKey: "canChangeOrientation") as? NSNumber else {
            return true
        }
        return val.boolValue
    }

    func orientation(mpDisplay: NSObject?) -> Int? {
        guard let disp = mpDisplay,
              disp.responds(to: NSSelectorFromString("orientation")),
              let val = disp.value(forKey: "orientation") as? NSNumber else {
            return nil
        }
        let norm = ((val.intValue % 360) + 360) % 360
        return [0, 90, 180, 270].contains(norm) ? norm : 0
    }

    @discardableResult
    func setOrientation(_ degrees: Int, for displayID: CGDirectDisplayID) -> Bool {
        let valid = [0, 90, 180, 270]
        guard valid.contains(degrees), let disp = snapshotMPDisplays()[displayID] else {
            return false
        }
        let sel = NSSelectorFromString("setOrientation:")
        guard disp.responds(to: sel), let imp = disp.method(for: sel) else {
            return false
        }
        let fn = unsafeBitCast(imp, to: SetOrientationIMP.self)
        fn(disp, sel, Int32(degrees))
        DistributedNotificationCenter.default().post(
            name: NSNotification.Name("com.apple.ControlCenter.DisplayChanged"),
            object: nil
        )
        return true
    }
}

// MARK: - Night Shift Control (CoreBrightness.framework via Safe IMP)

final class NightShiftBridge {
    static let shared = NightShiftBridge()
    private var client: NSObject?

    private typealias SetEnabledIMP = @convention(c) (AnyObject, Selector, ObjCBool) -> ObjCBool

    private init() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework"
        if let bundle = Bundle(path: path), bundle.load(),
           let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type {
            client = cls.init()
        }
    }

    var isAvailable: Bool {
        client != nil
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        guard let client = client else { return false }
        let sel = NSSelectorFromString("setEnabled:")
        guard client.responds(to: sel), let imp = client.method(for: sel) else {
            return false
        }
        let fn = unsafeBitCast(imp, to: SetEnabledIMP.self)
        return fn(client, sel, ObjCBool(enabled)).boolValue
    }
}

// MARK: - Public ColorSync ICC Profile Controller (Strict RGB Display Validation)

final class ColorSyncBridge {
    static let shared = ColorSyncBridge()
    private let cacheLock = NSLock()
    private var cachedProfiles: [ICCProfileInfo]? = nil
    private init() {}

    /// Yalnızca macOS WindowServer için güvenli, 3 kanallı RGB monitör/renk uzayı ICC profillerini kabul eder.
    /// GRAY, CMYK, Lab, XYZ veya yazıcı (prtr) profillerini kesinlikle reddeder.
    func isSafeRGBDisplayProfile(at url: URL) -> Bool {
        return validatedRGBProfileName(at: url) != nil
    }

    private func validatedRGBProfileName(at url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 24), header.count >= 20 else {
            return nil
        }

        let profileClass = String(bytes: header[12..<16], encoding: .ascii)
        let colorSpace = String(bytes: header[16..<20], encoding: .ascii)

        let allowedClasses: Set<String> = ["mntr", "spac"]
        guard let cls = profileClass, allowedClasses.contains(cls), colorSpace == "RGB " else {
            return nil
        }

        var unmanagedError: Unmanaged<CFError>?
        guard let profile = ColorSyncProfileCreateWithURL(url as CFURL, &unmanagedError)?.takeRetainedValue() else {
            return nil
        }
        let desc = ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() as String?
        return (desc?.isEmpty == false ? desc : nil) ?? url.deletingPathExtension().lastPathComponent
    }

    func installedICCProfiles(forceRefresh: Bool = false) -> [ICCProfileInfo] {
        if !forceRefresh {
            cacheLock.lock()
            let hit = cachedProfiles
            cacheLock.unlock()
            if let hit = hit { return hit }
        }

        let searchPaths = [
            "/System/Library/ColorSync/Profiles",
            "/Library/ColorSync/Profiles",
            (NSHomeDirectory() as NSString).appendingPathComponent("Library/ColorSync/Profiles")
        ]

        var results: [ICCProfileInfo] = []
        var seenPaths = Set<String>()
        let fm = FileManager.default

        for basePath in searchPaths {
            let baseURL = URL(fileURLWithPath: basePath)
            guard let enumerator = fm.enumerator(
                at: baseURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for case let fileURL as URL in enumerator {
                let ext = fileURL.pathExtension.lowercased()
                guard ext == "icc" || ext == "icm" else { continue }
                let canonical = fileURL.standardizedFileURL.path
                guard !seenPaths.contains(canonical) else { continue }

                guard let profileName = validatedRGBProfileName(at: fileURL) else { continue }
                seenPaths.insert(canonical)
                results.append(ICCProfileInfo(id: canonical, name: profileName, url: fileURL))
            }
        }

        let sorted = results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        cacheLock.lock()
        cachedProfiles = sorted
        cacheLock.unlock()
        return sorted
    }

    private func readProfileDescription(at url: URL) -> String? {
        var unmanagedError: Unmanaged<CFError>?
        guard let profile = ColorSyncProfileCreateWithURL(url as CFURL, &unmanagedError)?.takeRetainedValue() else {
            return nil
        }
        return ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() as String?
    }

    private func extractURL(_ value: Any?) -> URL? {
        if let url = value as? URL { return url }
        if let cfURL = value as? NSURL { return cfURL as URL }
        if let str = value as? String {
            if let url = URL(string: str), url.isFileURL { return url }
            return URL(fileURLWithPath: str)
        }
        return nil
    }

    func activeICCProfileName(for displayID: CGDirectDisplayID) -> String? {
        // 1. Birincil ve en güvenilir yöntem: ColorSyncProfileCreateWithDisplayID (macOS 14/15/26 tam uyumlu)
        if let profile = ColorSyncProfileCreateWithDisplayID(displayID)?.takeRetainedValue(),
           let desc = ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() as String?,
           !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return desc
        }

        // 2. Yedek: ColorSyncDeviceCopyDeviceInfo (özel veya fabrika profili URL'si)
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() {
            let deviceClass = kColorSyncDisplayDeviceClass.takeUnretainedValue()
            if let info = ColorSyncDeviceCopyDeviceInfo(deviceClass, uuid)?.takeRetainedValue() as? [String: Any] {
                let customKey = kColorSyncCustomProfiles.takeUnretainedValue() as String
                let factoryKey = kColorSyncFactoryProfiles.takeUnretainedValue() as String
                let defaultScope = kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String

                if let customProfiles = info[customKey] as? [String: Any],
                   let url = extractURL(customProfiles[defaultScope]) {
                    return readProfileDescription(at: url) ?? url.deletingPathExtension().lastPathComponent
                }

                if let factoryProfiles = info[factoryKey] as? [String: Any],
                   let defaultDict = factoryProfiles[defaultScope] as? [String: Any],
                   let url = extractURL(defaultDict[kColorSyncDeviceProfileURL.takeUnretainedValue() as String]) {
                    return readProfileDescription(at: url) ?? url.deletingPathExtension().lastPathComponent
                }
            }
        }

        // 3. Son yedek: CGDisplayCopyColorSpace ICC verisi
        let cs = CGDisplayCopyColorSpace(displayID)
        if let iccData = cs.copyICCData() {
            var err: Unmanaged<CFError>?
            if let profile = ColorSyncProfileCreate(iccData, &err)?.takeRetainedValue(),
               let desc = ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() as String?,
               !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return desc
            }
        }

        return nil
    }

    func factoryICCProfile(for displayID: CGDirectDisplayID) -> ICCProfileInfo? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else {
            return nil
        }
        let deviceClass = kColorSyncDisplayDeviceClass.takeUnretainedValue()
        guard let info = ColorSyncDeviceCopyDeviceInfo(deviceClass, uuid)?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        let factoryKey = kColorSyncFactoryProfiles.takeUnretainedValue() as String
        let defaultScope = kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String
        if let factoryProfiles = info[factoryKey] as? [String: Any],
           let defaultDict = factoryProfiles[defaultScope] as? [String: Any],
           let url = extractURL(defaultDict[kColorSyncDeviceProfileURL.takeUnretainedValue() as String]) {
            let name = readProfileDescription(at: url) ?? url.deletingPathExtension().lastPathComponent
            return ICCProfileInfo(id: url.standardizedFileURL.path, name: name, url: url)
        }
        return nil
    }

    @discardableResult
    func setICCProfile(at path: String, for displayID: CGDirectDisplayID) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path),
              isSafeRGBDisplayProfile(at: url) else {
            return false
        }
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else {
            return false
        }
        let deviceClass = kColorSyncDisplayDeviceClass.takeUnretainedValue()
        let scope = kColorSyncDeviceDefaultProfileID.takeUnretainedValue()
        let dict: CFDictionary = [scope: url as CFURL] as CFDictionary
        return ColorSyncDeviceSetCustomProfiles(deviceClass, uuid, dict)
    }
}

// MARK: - Display Discovery & Image Quality Inspector

final class DisplayEngine {
    static let shared = DisplayEngine()
    private init() {}

    func connectedDisplays() -> [DisplayInfo] {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return []
        }

        var ids = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetOnlineDisplayList(displayCount, &ids, &displayCount) == .success else {
            return []
        }

        // MPDisplayMgr anlık görüntüsünü tek seferde al (WindowServer IPC yükünü en aza indir)
        let mpMap = MonitorPanelBridge.shared.snapshotMPDisplays()

        // H11: NSScreen (AppKit) yalnızca ana iş parçacığında okunur; arka plandan çağrılırsa ana akıştan anlık görüntü alınır
        let readScreens: () -> [CGDirectDisplayID: (name: String, scale: CGFloat)] = {
            var map: [CGDirectDisplayID: (name: String, scale: CGFloat)] = [:]
            for screen in NSScreen.screens {
                guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
                map[num.uint32Value] = (screen.localizedName, screen.backingScaleFactor)
            }
            return map
        }
        let screensByID = Thread.isMainThread ? readScreens() : DispatchQueue.main.sync(execute: readScreens)

        return ids.compactMap { id in
            let isBuiltIn = CGDisplayIsBuiltin(id) != 0
            let vendor = CGDisplayVendorNumber(id)
            let model = CGDisplayModelNumber(id)
            let serial = CGDisplaySerialNumber(id)

            let uniqueKey: String
            if isBuiltIn {
                uniqueKey = "BUILTIN-\(vendor)-\(model)"
            } else if serial != 0 {
                uniqueKey = "EXT-\(vendor)-\(model)-\(serial)"
            } else if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                      let uuidStr = CFUUIDCreateString(nil, uuid) as String? {
                uniqueKey = "EXT-\(vendor)-\(model)-\(uuidStr)"
            } else {
                uniqueKey = "EXT-\(vendor)-\(model)"
            }

            let mpObj = mpMap[id]
            let screenName = screensByID[id]?.name
                ?? MonitorPanelBridge.shared.displayName(mpDisplay: mpObj)
                ?? (isBuiltIn ? "MacBook Dahili Ekran" : "Harici Monitör (\(vendor):\(model))")

            let cgMode = CGDisplayCopyDisplayMode(id)
            let logicalW = cgMode?.width ?? Int(CGDisplayPixelsWide(id))
            let logicalH = cgMode?.height ?? Int(CGDisplayPixelsHigh(id))
            let pixelW = cgMode?.pixelWidth ?? logicalW
            let pixelH = cgMode?.pixelHeight ?? logicalH
            let hz = Int((cgMode?.refreshRate ?? 0).rounded())
            let isHiDPI = (logicalW > 0 && pixelW >= logicalW * 2)
                || ((screensByID[id]?.scale ?? 1.0) >= 2.0)

            let hasRef = MonitorPanelBridge.shared.supportsReferenceModes(mpDisplay: mpObj)
            let refModes = hasRef ? MonitorPanelBridge.shared.availableReferenceModes(mpDisplay: mpObj) : []
            let activeRef = hasRef ? MonitorPanelBridge.shared.activeReferenceMode(mpDisplay: mpObj) : nil
            let activeICC = ColorSyncBridge.shared.activeICCProfileName(for: id)
            let availRates = availableRefreshRates(for: id, logicalW: logicalW, logicalH: logicalH, isHiDPI: isHiDPI, currentHz: hz)
            let rawRot = MonitorPanelBridge.shared.orientation(mpDisplay: mpObj) ?? Int(CGDisplayRotation(id).rounded())
            let normRot = ((rawRot % 360) + 360) % 360
            let canRot = MonitorPanelBridge.shared.canChangeOrientation(mpDisplay: mpObj)
            let bounds = CGDisplayBounds(id)
            let isMain = CGDisplayIsMain(id) != 0
            let isMirrored = CGDisplayIsInMirrorSet(id) != 0

            return DisplayInfo(
                id: id,
                uniqueKey: uniqueKey,
                name: screenName,
                isBuiltIn: isBuiltIn,
                isMain: isMain,
                isMirrored: isMirrored,
                originX: Int(bounds.origin.x.rounded()),
                originY: Int(bounds.origin.y.rounded()),
                logicalWidth: logicalW,
                logicalHeight: logicalH,
                pixelWidth: pixelW,
                pixelHeight: pixelH,
                refreshRateHz: hz,
                availableRefreshRates: availRates,
                rotationDegrees: [0, 90, 180, 270].contains(normRot) ? normRot : 0,
                canRotate: canRot,
                isHiDPI: isHiDPI,
                supportsReferenceModes: hasRef,
                availableReferenceModes: refModes,
                activeReferenceMode: activeRef,
                activeICCProfileName: activeICC
            )
        }
        .sorted { lhs, rhs in
            if lhs.isBuiltIn != rhs.isBuiltIn { return lhs.isBuiltIn }
            return lhs.name < rhs.name
        }
    }

    func availableRefreshRates(for displayID: CGDirectDisplayID, logicalW: Int, logicalH: Int, isHiDPI: Bool, currentHz: Int) -> [Int] {
        let options: CFDictionary = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue!] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] else {
            return currentHz > 0 ? [currentHz] : []
        }
        let sameSize = modes.filter { $0.width == logicalW && $0.height == logicalH }
        let hiDPIMatch = sameSize.filter { ($0.pixelWidth >= $0.width * 2) == isHiDPI }
        let pool = hiDPIMatch.isEmpty ? sameSize : hiDPIMatch
        var rates = Set<Int>()
        for m in pool {
            let r = Int(m.refreshRate.rounded())
            if r > 0 { rates.insert(r) }
        }
        if currentHz > 0 { rates.insert(currentHz) }
        return rates.sorted()
    }

    @discardableResult
    func setRefreshRate(_ targetHz: Int, for displayID: CGDirectDisplayID) -> Bool {
        guard targetHz > 0, let currentMode = CGDisplayCopyDisplayMode(displayID) else {
            return false
        }
        let targetW = currentMode.width
        let targetH = currentMode.height
        let targetHiDPI = currentMode.pixelWidth >= currentMode.width * 2
        let options: CFDictionary = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue!] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] else {
            return false
        }
        let sameSize = modes.filter { $0.width == targetW && $0.height == targetH }
        let hiDPIMatch = sameSize.filter { ($0.pixelWidth >= $0.width * 2) == targetHiDPI }
        let pool = hiDPIMatch.isEmpty ? sameSize : hiDPIMatch
        guard let best = pool.min(by: { abs($0.refreshRate - Double(targetHz)) < abs($1.refreshRate - Double(targetHz)) }),
              abs(best.refreshRate - Double(targetHz)) <= 2.5 else {
            return false
        }
        var configRef: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&configRef) == .success, let cfg = configRef else {
            return false
        }
        let configureStatus = CGConfigureDisplayWithDisplayMode(cfg, displayID, best, nil)
        if configureStatus != .success {
            CGCancelDisplayConfiguration(cfg)
            return false
        }
        return CGCompleteDisplayConfiguration(cfg, .permanently) == .success
    }

    @discardableResult
    func setRotation(_ degrees: Int, for displayID: CGDirectDisplayID) -> Bool {
        return MonitorPanelBridge.shared.setOrientation(degrees, for: displayID)
    }

    @discardableResult
    func setDisplayOrigins(_ origins: [CGDirectDisplayID: CGPoint]) -> Bool {
        guard !origins.isEmpty else { return false }
        var configRef: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&configRef) == .success, let cfg = configRef else {
            return false
        }
        for (dispID, pt) in origins {
            let status = CGConfigureDisplayOrigin(cfg, dispID, Int32(pt.x.rounded()), Int32(pt.y.rounded()))
            if status != .success {
                CGCancelDisplayConfiguration(cfg)
                return false
            }
        }
        return CGCompleteDisplayConfiguration(cfg, .permanently) == .success
    }

    @discardableResult
    func arrangeDisplay(_ targetID: CGDirectDisplayID, relativeTo anchorID: CGDirectDisplayID, side: DisplayArrangementSide) -> Bool {
        guard targetID != anchorID else { return false }
        let anchorBounds = CGDisplayBounds(anchorID)
        let targetBounds = CGDisplayBounds(targetID)
        let newX: CGFloat
        let newY: CGFloat
        switch side {
        case .left:
            newX = anchorBounds.minX - targetBounds.width
            newY = anchorBounds.minY + (anchorBounds.height - targetBounds.height) / 2.0
        case .right:
            newX = anchorBounds.maxX
            newY = anchorBounds.minY + (anchorBounds.height - targetBounds.height) / 2.0
        case .top:
            newX = anchorBounds.minX + (anchorBounds.width - targetBounds.width) / 2.0
            newY = anchorBounds.minY - targetBounds.height
        case .bottom:
            newX = anchorBounds.minX + (anchorBounds.width - targetBounds.width) / 2.0
            newY = anchorBounds.maxY
        }
        return setDisplayOrigins([targetID: CGPoint(x: newX, y: newY)])
    }

    @discardableResult
    func setMainDisplay(_ targetID: CGDirectDisplayID, allDisplays: [DisplayInfo]) -> Bool {
        let targetBounds = CGDisplayBounds(targetID)
        let dx = -targetBounds.origin.x
        let dy = -targetBounds.origin.y
        var origins: [CGDirectDisplayID: CGPoint] = [:]
        for d in allDisplays {
            let b = CGDisplayBounds(d.id)
            origins[d.id] = CGPoint(x: b.origin.x + dx, y: b.origin.y + dy)
        }
        origins[targetID] = .zero
        return setDisplayOrigins(origins)
    }

    @discardableResult
    func setMirroring(enabled: Bool, targetID: CGDirectDisplayID, sourceID: CGDirectDisplayID) -> Bool {
        guard targetID != sourceID else { return false }
        var configRef: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&configRef) == .success, let cfg = configRef else {
            return false
        }
        let status = CGConfigureDisplayMirrorOfDisplay(cfg, targetID, enabled ? sourceID : kCGNullDirectDisplay)
        if status != .success {
            CGCancelDisplayConfiguration(cfg)
            return false
        }
        return CGCompleteDisplayConfiguration(cfg, .permanently) == .success
    }

    @discardableResult
    func apply(target: ColorTarget, to displayID: CGDirectDisplayID) -> Bool {
        switch target.type {
        case .none:
            return true
        case .referenceMode:
            guard !target.value.isEmpty else { return false }
            return MonitorPanelBridge.shared.setReferenceMode(named: target.value, for: displayID)
        case .iccProfile:
            guard !target.value.isEmpty else { return false }
            return ColorSyncBridge.shared.setICCProfile(at: target.value, for: displayID)
        }
    }
}
