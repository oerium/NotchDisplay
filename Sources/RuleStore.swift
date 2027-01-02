import AudioToolbox
import Cocoa
import Combine
import CoreAudio
import CoreGraphics
import Foundation

// MARK: - Runtime Isolation (Mac25 vs Production)

enum AppIsolation {
    #if MAC25_ISOLATED
    static let isIsolated = true
    static let bundleID = "com.oerium.notchdisplay.mac25"
    static let configFolderName = "NotchDisplay-Mac25"
    static let launchAgentLabel = "com.oerium.notchdisplay.mac25"
    static let statusItemAutosaveName = "com.oerium.notchdisplay.mac25.statusitem"
    static let isOTAEnabled = false
    static let userDefaults: UserDefaults = UserDefaults(suiteName: "com.oerium.notchdisplay.mac25") ?? .standard
    #else
    static let isIsolated = false
    static let bundleID = "com.notchdisplay.app"
    static let configFolderName = "NotchDisplay"
    static let launchAgentLabel = "com.notchdisplay.app"
    static let statusItemAutosaveName = "com.notchdisplay.statusitem"
    static let isOTAEnabled = true
    static let userDefaults: UserDefaults = .standard
    #endif
}

// MARK: - Rule & Settings Models

struct MonitorRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var monitorKey: String
    var monitorDisplayName: String
    var builtInTargetOnConnect: ColorTarget
    var externalTargetOnConnect: ColorTarget
    var builtInBrightnessOnConnect: Double? = nil
    var externalBrightnessOnConnect: Double? = nil
    var audioOutputUIDOnConnect: String? = nil
    var audioVolumeOnConnect: Double? = nil
    var isEnabled: Bool = true

    static let anyExternalKey = "ANY_EXTERNAL"
}

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case tr = "tr"
    case en = "en"

    var id: String { rawValue }
    var shortLabel: String { self == .tr ? "TR" : "EN" }
    var displayName: String { self == .tr ? "Türkçe" : "English" }
    var localeIdentifier: String { self == .tr ? "tr_TR" : "en_US" }

    func t(_ tr: String, _ en: String) -> String {
        self == .tr ? tr : en
    }

    /// macOS donanım, ses aygıtı ve Apple Referans Modu adlarını seçili uygulama diline uyarlar.
    func localizeSystemName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return raw }
        let pairs: [(tr: String, en: String)] = [
            ("Yerleşik Retina Ekran", "Built-in Retina Display"),
            ("Yerleşik Ekran", "Built-in Display"),
            ("MacBook Dahili Ekran", "MacBook Built-in Display"),
            ("Renkli LCD", "Color LCD"),
            ("Genel RGB Profili", "Generic RGB Profile"),
            ("MacBook Pro Hoparlörü", "MacBook Pro Speakers"),
            ("MacBook Air Hoparlörü", "MacBook Air Speakers"),
            ("Harici Kulaklık", "External Headphones"),
            ("Kulaklık", "Headphones"),
            ("Tasarım ve Baskı (P3-D50)", "Design & Print (P3-D50)"),
            ("Fotoğrafçılık (P3-D65)", "Photography (P3-D65)"),
            ("İnternet ve Web (sRGB)", "Internet & Web (sRGB)"),
            ("Apple XDR Ekran (P3-1600 nit)", "Apple XDR Display (P3-1600 nits)"),
            ("Apple Ekran (P3-500 nit)", "Apple Display (P3-500 nits)"),
            ("Dijital Sinema (P3-D65)", "Digital Cinema (P3-D65)"),
            ("Dijital Sinema (P3-DCI)", "Digital Cinema (P3-DCI)"),
            ("Değiştirme", "Do Not Change")
        ]
        for pair in pairs {
            if trimmed.caseInsensitiveCompare(pair.tr) == .orderedSame ||
               trimmed.caseInsensitiveCompare(pair.en) == .orderedSame {
                return self == .tr ? pair.tr : pair.en
            }
        }
        return raw
    }
}

enum AppAccentTheme: String, Codable, CaseIterable, Identifiable {
    case cyan = "cyan"
    case blue = "blue"
    case indigo = "indigo"
    case purple = "purple"
    case pink = "pink"
    case orange = "orange"
    case green = "green"
    case monochrome = "monochrome"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .cyan: return lang.t("Camgöbeği", "Cyan")
        case .blue: return lang.t("Okyanus", "Ocean Blue")
        case .indigo: return lang.t("İndigo", "Indigo")
        case .purple: return lang.t("Stüdyo Moru", "Studio Purple")
        case .pink: return lang.t("Mercan", "Coral Pink")
        case .orange: return lang.t("Gün Batımı", "Sunset")
        case .green: return lang.t("Zümrüt", "Emerald")
        case .monochrome: return lang.t("Monokrom", "Monochrome")
        }
    }

    var rgb: (Double, Double, Double) {
        switch self {
        case .cyan: return (0.18, 0.82, 0.96)
        case .blue: return (0.20, 0.56, 1.00)
        case .indigo: return (0.42, 0.44, 0.98)
        case .purple: return (0.72, 0.42, 0.98)
        case .pink: return (0.98, 0.36, 0.62)
        case .orange: return (1.00, 0.58, 0.22)
        case .green: return (0.20, 0.84, 0.52)
        case .monochrome: return (0.82, 0.84, 0.88)
        }
    }

    var secondaryRGB: (Double, Double, Double) {
        switch self {
        case .cyan: return (0.56, 0.42, 0.98)
        case .blue: return (0.18, 0.82, 0.96)
        case .indigo: return (0.72, 0.42, 0.98)
        case .purple: return (0.98, 0.36, 0.62)
        case .pink: return (1.00, 0.58, 0.22)
        case .orange: return (0.98, 0.36, 0.52)
        case .green: return (0.18, 0.82, 0.96)
        case .monochrome: return (0.55, 0.58, 0.62)
        }
    }
}

enum AppAppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .system: return lang.t("Sistem", "System")
        case .light: return lang.t("Açık", "Light")
        case .dark: return lang.t("Koyu", "Dark")
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum NotchScreenMode: String, Codable, CaseIterable, Identifiable {
    case followActive = "followActive"
    case externalPreferred = "externalPreferred"
    case builtInOnly = "builtInOnly"
    case manual = "manual"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .followActive: return lang.t("Aktif Ekranı Takip Et (Otomatik)", "Follow Active Screen (Auto)")
        case .externalPreferred: return lang.t("İkinci (Harici) Ekranda Sabit", "Pin to External (2nd) Display")
        case .builtInOnly: return lang.t("Ana (MacBook) Ekranda Sabit", "Pin to Built-in Display")
        case .manual: return lang.t("Manuel Seçim", "Manual Selection")
        }
    }
}

enum NotchVisualStyle: String, Codable, CaseIterable, Identifiable {
    case ambientGlow = "ambientGlow"
    case prismVinyl = "prismVinyl"
    case cinematicSplit = "cinematicSplit"
    case minimal = "minimal"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .ambientGlow: return lang.t("A — Mini Kapak + Ortam Parıltısı", "A — Mini Cover + Ambient Glow")
        case .prismVinyl: return lang.t("B — Prizma Çerçeve + Dönen Vinil", "B — Prism Border + Spinning Vinyl")
        case .cinematicSplit: return lang.t("C — Sinematik Çift Kanat", "C — Cinematic Split Wings")
        case .minimal: return lang.t("Klasik (Minimal)", "Classic (Minimal)")
        }
    }
}

enum MacBookNotchLayout: String, Codable, CaseIterable, Identifiable {
    case notchEars = "notchEars"
    case leftWing = "leftWing"
    case underChin = "underChin"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .notchEars: return lang.t("1 — Çift Kanat / Kulakçık (Notch Ears)", "1 — Dual Ears (Notch Ears)")
        case .leftWing: return lang.t("2 — Geniş Sol Kanat + Sağ Ekolayzer", "2 — Wide Left Wing + Right EQ")
        case .underChin: return lang.t("3 — Çentik Altı İnce Şerit", "3 — Under-Notch Chin Strip")
        }
    }
}

/// Madde 13: Seçilebilir özgün çentik görsel formları (Dynamic Island / Alcove / Boring.Notch / NotchNook esintili)
enum NotchShapeForm: String, Codable, CaseIterable, Identifiable {
    case classic = "classic"
    case floatingIsland = "floatingIsland"
    case compactSlim = "compactSlim"
    case studioBar = "studioBar"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .classic: return lang.t("Klasik Çentik (Classic)", "Classic Notch")
        case .floatingIsland: return lang.t("Dinamik Ada (Floating Island)", "Dynamic Island (Floating)")
        case .compactSlim: return lang.t("Minimal Şerit (Compact Slim)", "Compact Slim Strip")
        case .studioBar: return lang.t("Geniş Stüdyo (Studio Bar)", "Wide Studio Bar")
        }
    }

    var shortLabelTR: String {
        switch self {
        case .classic: return "Klasik"
        case .floatingIsland: return "Ada"
        case .compactSlim: return "Şerit"
        case .studioBar: return "Stüdyo"
        }
    }

    var topMargin: CGFloat {
        switch self {
        case .floatingIsland: return 6
        case .classic, .compactSlim, .studioBar: return 0
        }
    }

    var widthDelta: CGFloat {
        switch self {
        case .classic: return 0
        case .floatingIsland: return -8
        case .compactSlim: return -34
        case .studioBar: return 54
        }
    }

    var heightDelta: CGFloat {
        switch self {
        case .classic: return 0
        case .floatingIsland: return 2
        case .compactSlim: return -4
        case .studioBar: return 5
        }
    }
}

/// Madde 16: Çentik görünüm/davranış modu
enum NotchDisplayMode: String, Codable, CaseIterable, Identifiable {
    case alwaysVisible = "alwaysVisible"
    case hoverOnly = "hoverOnly"
    case autoOnActivity = "autoOnActivity"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .alwaysVisible: return lang.t("Sabit (Her Zaman Görünür)", "Always Visible")
        case .hoverOnly: return lang.t("Üzerine Gelince Göster", "Show on Hover Only")
        case .autoOnActivity: return lang.t("Oynatma / Bildirim Olunca Göster", "Show on Media / Activity")
        }
    }

    func shortLabel(_ lang: AppLanguage) -> String {
        switch self {
        case .alwaysVisible: return lang.t("Sabit", "Fixed")
        case .hoverOnly: return lang.t("Hover", "Hover")
        case .autoOnActivity: return lang.t("Otomatik", "Auto")
        }
    }

    var icon: String {
        switch self {
        case .alwaysVisible: return "eye.fill"
        case .hoverOnly: return "cursorarrow.motionlines"
        case .autoOnActivity: return "play.circle.fill"
        }
    }

    var next: NotchDisplayMode {
        switch self {
        case .alwaysVisible: return .hoverOnly
        case .hoverOnly: return .autoOnActivity
        case .autoOnActivity: return .alwaysVisible
        }
    }
}

struct MenuPreferences: Codable {
    var showDockIcon: Bool = false
    var notchHubEnabled: Bool = true
    var notchHUDEnabled: Bool = true
    var notchScreenMode: NotchScreenMode = .followActive
    var notchVisualStyle: NotchVisualStyle = .ambientGlow
    var notchShapeForm: NotchShapeForm = .classic
    var notchDisplayMode: NotchDisplayMode = .alwaysVisible
    var macBookNotchLayout: MacBookNotchLayout = .notchEars
    var notchCollapsedHeight: Double = 25
    var notchCollapsedWidth: Double = 276
    var notchOpenOnHover: Bool = true
    var notchOpenDelay: Double = 0.18
    var notchCloseDelay: Double = 0.45
    var showBrightnessSlider: Bool = true
    var showBuiltInDisplay: Bool = true
    var showContrastSlider: Bool = true
    var showVolumeSlider: Bool = true
    var showReferenceModePicker: Bool = true
    var showAudioChannelPicker: Bool = true
    var showPercentage: Bool = false
    var snapSliders: Bool = false
    var trackpadGesturesEnabled: Bool = true
    var trackpadFingerCount: Int = 1
    var trackpadEdgeWidth: Double = 0.16
    var trackpadSensitivity: Double = 1.0
    var trackpadTopAction: TrackpadEdgeAction = .mediaNextPrev
    var trackpadBottomAction: TrackpadEdgeAction = .playPause
    var screenshotShelfEnabled: Bool = true
    var screenshotShelfDuration: Double = 10.0
    var screenshotShelfMaxItems: Int = 5

    enum CodingKeys: String, CodingKey {
        case showDockIcon, notchHubEnabled, notchHUDEnabled, notchScreenMode,
             notchVisualStyle, notchShapeForm, notchDisplayMode,
             macBookNotchLayout, notchCollapsedHeight, notchCollapsedWidth,
             notchOpenOnHover, notchOpenDelay, notchCloseDelay,
             showBrightnessSlider, showBuiltInDisplay,
             showContrastSlider, showVolumeSlider, showReferenceModePicker,
             showAudioChannelPicker, showPercentage, snapSliders,
             trackpadGesturesEnabled, trackpadFingerCount, trackpadEdgeWidth,
             trackpadSensitivity, trackpadTopAction, trackpadBottomAction,
             screenshotShelfEnabled, screenshotShelfDuration, screenshotShelfMaxItems
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showDockIcon = try c.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? false
        notchHubEnabled = try c.decodeIfPresent(Bool.self, forKey: .notchHubEnabled) ?? true
        notchHUDEnabled = try c.decodeIfPresent(Bool.self, forKey: .notchHUDEnabled) ?? true
        notchScreenMode = try c.decodeIfPresent(NotchScreenMode.self, forKey: .notchScreenMode) ?? .followActive
        notchVisualStyle = try c.decodeIfPresent(NotchVisualStyle.self, forKey: .notchVisualStyle) ?? .ambientGlow
        notchShapeForm = try c.decodeIfPresent(NotchShapeForm.self, forKey: .notchShapeForm) ?? .classic
        notchDisplayMode = try c.decodeIfPresent(NotchDisplayMode.self, forKey: .notchDisplayMode) ?? .alwaysVisible
        macBookNotchLayout = try c.decodeIfPresent(MacBookNotchLayout.self, forKey: .macBookNotchLayout) ?? .notchEars
        notchCollapsedHeight = try c.decodeIfPresent(Double.self, forKey: .notchCollapsedHeight) ?? 25
        notchCollapsedWidth = try c.decodeIfPresent(Double.self, forKey: .notchCollapsedWidth) ?? 276
        notchOpenOnHover = try c.decodeIfPresent(Bool.self, forKey: .notchOpenOnHover) ?? true
        notchOpenDelay = try c.decodeIfPresent(Double.self, forKey: .notchOpenDelay) ?? 0.18
        notchCloseDelay = try c.decodeIfPresent(Double.self, forKey: .notchCloseDelay) ?? 0.45
        showBrightnessSlider = try c.decodeIfPresent(Bool.self, forKey: .showBrightnessSlider) ?? true
        showBuiltInDisplay = try c.decodeIfPresent(Bool.self, forKey: .showBuiltInDisplay) ?? true
        showContrastSlider = try c.decodeIfPresent(Bool.self, forKey: .showContrastSlider) ?? true
        showVolumeSlider = try c.decodeIfPresent(Bool.self, forKey: .showVolumeSlider) ?? true
        showReferenceModePicker = try c.decodeIfPresent(Bool.self, forKey: .showReferenceModePicker) ?? true
        showAudioChannelPicker = try c.decodeIfPresent(Bool.self, forKey: .showAudioChannelPicker) ?? true
        showPercentage = try c.decodeIfPresent(Bool.self, forKey: .showPercentage) ?? false
        snapSliders = try c.decodeIfPresent(Bool.self, forKey: .snapSliders) ?? false
        trackpadGesturesEnabled = try c.decodeIfPresent(Bool.self, forKey: .trackpadGesturesEnabled) ?? true
        trackpadFingerCount = try c.decodeIfPresent(Int.self, forKey: .trackpadFingerCount) ?? 1
        trackpadEdgeWidth = try c.decodeIfPresent(Double.self, forKey: .trackpadEdgeWidth) ?? 0.16
        trackpadSensitivity = try c.decodeIfPresent(Double.self, forKey: .trackpadSensitivity) ?? 1.0
        trackpadTopAction = try c.decodeIfPresent(TrackpadEdgeAction.self, forKey: .trackpadTopAction) ?? .mediaNextPrev
        trackpadBottomAction = try c.decodeIfPresent(TrackpadEdgeAction.self, forKey: .trackpadBottomAction) ?? .playPause
        screenshotShelfEnabled = try c.decodeIfPresent(Bool.self, forKey: .screenshotShelfEnabled) ?? true
        screenshotShelfDuration = try c.decodeIfPresent(Double.self, forKey: .screenshotShelfDuration) ?? 10.0
        screenshotShelfMaxItems = try c.decodeIfPresent(Int.self, forKey: .screenshotShelfMaxItems) ?? 5
    }
}

enum WhiteDimmingPreset: String, Codable, CaseIterable, Identifiable {
    case eyeHealth = "Göz Sağlığı"
    case nightReading = "Gece / Okuma"
    case sharp = "Net Beyaz"
    case paper = "Yumuşak Kağıt"
    case studio = "Stüdyo"
    case custom = "Özel"

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .eyeHealth: return lang.t("Göz Sağlığı", "Eye Health")
        case .nightReading: return lang.t("Gece / Okuma", "Night / Reading")
        case .sharp: return lang.t("Net Beyaz", "Crisp White")
        case .paper: return lang.t("Yumuşak Kağıt", "Soft Paper")
        case .studio: return lang.t("Stüdyo", "Studio")
        case .custom: return lang.t("Özel", "Custom")
        }
    }

    var defaultThreshold: Double {
        switch self {
        case .eyeHealth: return 0.65
        case .nightReading: return 0.55
        case .sharp: return 0.75
        case .paper: return 0.68
        case .studio: return 0.70
        case .custom: return 0.65
        }
    }

    var defaultWarmth: Double {
        switch self {
        case .eyeHealth: return 0.35
        case .nightReading: return 0.55
        case .sharp: return 0.0
        case .paper: return 0.62
        case .studio: return 0.0
        case .custom: return 0.25
        }
    }

    var defaultStrength: Double {
        switch self {
        case .eyeHealth: return 0.72
        case .nightReading: return 0.88
        case .sharp: return 0.55
        case .paper: return 0.68
        case .studio: return 0.80
        case .custom: return 0.72
        }
    }

    var defaultOverallDim: Double {
        switch self {
        case .eyeHealth: return 0.18
        case .nightReading: return 0.28
        case .sharp: return 0.08
        case .paper: return 0.14
        case .studio: return 0.12
        case .custom: return 0.18
        }
    }

    var defaultClarity: Double {
        switch self {
        case .eyeHealth: return 0.55
        case .nightReading: return 0.65
        case .sharp: return 0.50
        case .paper: return 0.42
        case .studio: return 0.50
        case .custom: return 0.55
        }
    }
}

struct WhiteDimmingProfile: Codable, Equatable {
    var enabled: Bool = false
    var preset: WhiteDimmingPreset = .eyeHealth
    var strength: Double = 0.72
    var overallDim: Double = 0.18
    var clarity: Double = 0.55
    var threshold: Double = 0.65
    var warmth: Double = 0.35

    enum CodingKeys: String, CodingKey {
        case enabled, preset, strength, overallDim, clarity, threshold, warmth
    }

    init(
        enabled: Bool = false,
        preset: WhiteDimmingPreset = .eyeHealth,
        strength: Double = 0.72,
        overallDim: Double = 0.18,
        clarity: Double = 0.55,
        threshold: Double = 0.65,
        warmth: Double = 0.35
    ) {
        self.enabled = enabled
        self.preset = preset
        self.strength = strength
        self.overallDim = overallDim
        self.clarity = clarity
        self.threshold = threshold
        self.warmth = warmth
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        preset = try c.decodeIfPresent(WhiteDimmingPreset.self, forKey: .preset) ?? .eyeHealth
        strength = try c.decodeIfPresent(Double.self, forKey: .strength) ?? preset.defaultStrength
        overallDim = try c.decodeIfPresent(Double.self, forKey: .overallDim) ?? preset.defaultOverallDim
        clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? preset.defaultClarity
        threshold = try c.decodeIfPresent(Double.self, forKey: .threshold) ?? preset.defaultThreshold
        warmth = try c.decodeIfPresent(Double.self, forKey: .warmth) ?? preset.defaultWarmth
    }

    func resolvedParams() -> WhiteDimmingParams {
        let effThreshold = preset == .custom ? threshold : preset.defaultThreshold
        let effWarmth = preset == .custom ? warmth : preset.defaultWarmth
        let effOverall = preset == .custom ? overallDim : preset.defaultOverallDim
        let effClarity = preset == .custom ? clarity : preset.defaultClarity
        return WhiteDimmingParams(
            enabled: enabled,
            strength: Float(strength),
            overallDim: Float(effOverall),
            clarity: Float(effClarity),
            threshold: Float(effThreshold),
            warmth: Float(effWarmth)
        )
    }
}

struct AppConfig: Codable {
    var autoSwitchEnabled: Bool = true
    var useDDCForExternal: Bool = true
    /// Tasarımcı / video kurgucu renk koruması: GPU gama tablosunu bozmadan yalnızca donanım parlaklığı kullan.
    var avoidGammaManipulation: Bool = true
    /// Harici monitör bağlandığında beyaz dengesini bozan Night Shift'i otomatik kapat.
    var disableNightShiftOnConnect: Bool = true
    var builtInTargetOnDisconnect: ColorTarget = .none
    var audioOutputUIDOnDisconnect: String? = nil
    var menuPrefs: MenuPreferences = MenuPreferences()
    var rules: [MonitorRule] = []
    /// Ekran bazlı Beyaz Kısma profilleri
    var whiteDimmingProfilesByKey: [String: WhiteDimmingProfile] = [:]
    /// ⌘+Tab uygulama geçiş ekranında Beyaz Kısma'yı duraklatma (göz yormaması için kapalı)
    var pauseWhiteDimmingInAppSwitcher: Bool = false
    /// After Effects ve Premiere Pro aktifken Beyaz Kısma'yı otomatik duraklat (varsayılan açık)
    var pauseWhiteDimmingInCreativeApps: Bool = true
    /// 20-20-20 göz dinlendirme hatırlatıcısı (her 20 dakikada bir ekranda nazik HUD uyarısı)
    var eyeRestReminderEnabled: Bool = false
    /// Kurgu Modu: Orijinal renkleri korumak için beyaz yumuşatma, Night Shift ve mola uyarılarını tek tuşla duraklatır
    var editingModeEnabled: Bool = false
    /// Pil & Sıcaklık Uyarısı (düşük pil ve macOS termal baskı bildirimi)
    var batteryThermalAlertsEnabled: Bool = true
    /// Düşük pil uyarı eşiği (%10–%35)
    var lowBatteryThreshold: Int = 20
    /// Render / Yoğun İşlem göstergesi (gerçek ilerleme varsa %, yoksa dürüst işlem durumu)
    var renderIndicatorEnabled: Bool = true
    /// Uygulama dili (TR / EN)
    var language: AppLanguage = .tr
    /// Renk teması (8 vurgu rengi)
    var accentTheme: AppAccentTheme = .cyan
    /// Görünüm modu (Sistem / Açık / Koyu)
    var appearanceMode: AppAppearanceMode = .system
    /// v3.0 arka plan (Dock gizli + otomatik başlatma) tek seferlik geçiş bayrağı
    var didApplyBackgroundDefaultsV3: Bool = false

    enum CodingKeys: String, CodingKey {
        case autoSwitchEnabled, useDDCForExternal, avoidGammaManipulation,
             disableNightShiftOnConnect, builtInTargetOnDisconnect,
             audioOutputUIDOnDisconnect, menuPrefs, rules,
             whiteDimmingProfilesByKey, pauseWhiteDimmingInAppSwitcher,
             excludeAdobeVideoApps, eyeRestReminderEnabled,
             editingModeEnabled, batteryThermalAlertsEnabled, lowBatteryThreshold, renderIndicatorEnabled,
             language, accentTheme, appearanceMode, didApplyBackgroundDefaultsV3,
             whiteDimmingEnabledByKey, whiteDimmingStrengthByKey
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autoSwitchEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoSwitchEnabled) ?? true
        useDDCForExternal = try c.decodeIfPresent(Bool.self, forKey: .useDDCForExternal) ?? true
        avoidGammaManipulation = try c.decodeIfPresent(Bool.self, forKey: .avoidGammaManipulation) ?? true
        disableNightShiftOnConnect = try c.decodeIfPresent(Bool.self, forKey: .disableNightShiftOnConnect) ?? true
        builtInTargetOnDisconnect = try c.decodeIfPresent(ColorTarget.self, forKey: .builtInTargetOnDisconnect) ?? .none
        audioOutputUIDOnDisconnect = try c.decodeIfPresent(String.self, forKey: .audioOutputUIDOnDisconnect)
        menuPrefs = try c.decodeIfPresent(MenuPreferences.self, forKey: .menuPrefs) ?? MenuPreferences()
        rules = try c.decodeIfPresent([MonitorRule].self, forKey: .rules) ?? []
        pauseWhiteDimmingInAppSwitcher = false
        pauseWhiteDimmingInCreativeApps = try c.decodeIfPresent(Bool.self, forKey: .excludeAdobeVideoApps) ?? true
        eyeRestReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .eyeRestReminderEnabled) ?? false
        editingModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .editingModeEnabled) ?? false
        batteryThermalAlertsEnabled = try c.decodeIfPresent(Bool.self, forKey: .batteryThermalAlertsEnabled) ?? true
        lowBatteryThreshold = max(10, min(35, try c.decodeIfPresent(Int.self, forKey: .lowBatteryThreshold) ?? 20))
        renderIndicatorEnabled = try c.decodeIfPresent(Bool.self, forKey: .renderIndicatorEnabled) ?? true
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .tr
        accentTheme = try c.decodeIfPresent(AppAccentTheme.self, forKey: .accentTheme) ?? .cyan
        appearanceMode = try c.decodeIfPresent(AppAppearanceMode.self, forKey: .appearanceMode) ?? .system
        didApplyBackgroundDefaultsV3 = try c.decodeIfPresent(Bool.self, forKey: .didApplyBackgroundDefaultsV3) ?? false

        if let profiles = try c.decodeIfPresent([String: WhiteDimmingProfile].self, forKey: .whiteDimmingProfilesByKey) {
            whiteDimmingProfilesByKey = profiles
        } else {
            let legacyEnabled = try c.decodeIfPresent([String: Bool].self, forKey: .whiteDimmingEnabledByKey) ?? [:]
            let legacyStrength = try c.decodeIfPresent([String: Double].self, forKey: .whiteDimmingStrengthByKey) ?? [:]
            var migrated: [String: WhiteDimmingProfile] = [:]
            for key in Set(legacyEnabled.keys).union(legacyStrength.keys) {
                migrated[key] = WhiteDimmingProfile(
                    enabled: legacyEnabled[key] ?? false,
                    preset: .sharp,
                    strength: legacyStrength[key] ?? 0.55,
                    threshold: WhiteDimmingPreset.sharp.defaultThreshold,
                    warmth: WhiteDimmingPreset.sharp.defaultWarmth
                )
            }
            whiteDimmingProfilesByKey = migrated
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(autoSwitchEnabled, forKey: .autoSwitchEnabled)
        try c.encode(useDDCForExternal, forKey: .useDDCForExternal)
        try c.encode(avoidGammaManipulation, forKey: .avoidGammaManipulation)
        try c.encode(disableNightShiftOnConnect, forKey: .disableNightShiftOnConnect)
        try c.encode(builtInTargetOnDisconnect, forKey: .builtInTargetOnDisconnect)
        try c.encodeIfPresent(audioOutputUIDOnDisconnect, forKey: .audioOutputUIDOnDisconnect)
        try c.encode(menuPrefs, forKey: .menuPrefs)
        try c.encode(rules, forKey: .rules)
        try c.encode(whiteDimmingProfilesByKey, forKey: .whiteDimmingProfilesByKey)
        try c.encode(pauseWhiteDimmingInAppSwitcher, forKey: .pauseWhiteDimmingInAppSwitcher)
        try c.encode(pauseWhiteDimmingInCreativeApps, forKey: .excludeAdobeVideoApps)
        try c.encode(eyeRestReminderEnabled, forKey: .eyeRestReminderEnabled)
        try c.encode(editingModeEnabled, forKey: .editingModeEnabled)
        try c.encode(batteryThermalAlertsEnabled, forKey: .batteryThermalAlertsEnabled)
        try c.encode(lowBatteryThreshold, forKey: .lowBatteryThreshold)
        try c.encode(renderIndicatorEnabled, forKey: .renderIndicatorEnabled)
        try c.encode(language, forKey: .language)
        try c.encode(accentTheme, forKey: .accentTheme)
        try c.encode(appearanceMode, forKey: .appearanceMode)
        try c.encode(didApplyBackgroundDefaultsV3, forKey: .didApplyBackgroundDefaultsV3)
    }
}

struct ActivityLogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let message: String
}

// MARK: - CoreGraphics C Callback

private let cgDisplayReconfigCallback: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
    guard let userInfo = userInfo else { return }
    if flags.contains(.beginConfigurationFlag) { return }

    let interestingFlags: CGDisplayChangeSummaryFlags = [
        .addFlag, .removeFlag, .enabledFlag, .disabledFlag, .desktopShapeChangedFlag
    ]
    if !flags.intersection(interestingFlags).isEmpty {
        let manager = Unmanaged<DisplayAutomationManager>.fromOpaque(userInfo).takeUnretainedValue()
        DispatchQueue.main.async {
            manager.scheduleReevaluation(reason: "Ekran bağlantısı değişti")
        }
    }
}

// MARK: - Automation & State Manager

final class DisplayAutomationManager: ObservableObject {
    static let shared = DisplayAutomationManager()

    @Published var displays: [DisplayInfo] = []
    @Published var iccProfiles: [ICCProfileInfo] = []
    @Published var selectedColorTargets: [CGDirectDisplayID: ColorTarget] = [:]
    @Published var brightnessValues: [CGDirectDisplayID: Double] = [:]
    @Published var contrastValues: [CGDirectDisplayID: Double] = [:]
    @Published var controlModes: [CGDirectDisplayID: BrightnessControlMode] = [:]
    @Published var brightnessLockedDisplays: Set<CGDirectDisplayID> = []
    @Published var nightShiftDisabledByApp: Bool = false

    @Published var audioDevices: [AudioOutputDevice] = []
    @Published var activeAudioDeviceID: AudioDeviceID = 0
    @Published var masterVolume: Double = 0.5
    @Published var isMuted: Bool = false

    @Published var config: AppConfig = AppConfig()
    @Published var logs: [ActivityLogEntry] = []
    @Published var launchAtLogin: Bool = false
    @Published var isWhiteDimmingTemporarilyPaused: Bool = false
    @Published var pausedAppName: String? = nil
    @Published var whiteDimmingStatuses: [CGDirectDisplayID: WhiteDimmingApplyStatus] = [:]
    @Published var undoableWhiteDimmingKeys: Set<String> = []

    private var debounceWorkItem: DispatchWorkItem?
    private var previousWhiteDimmingByKey: [String: WhiteDimmingProfile] = [:]
    private var lastAppliedExternalKeys: Set<String> = []
    private var isCallbackRegistered = false
    private var isAppSwitcherActive: Bool = false
    private var isCreativeAppActive: Bool = false
    private var eyeRestTimer: Timer?
    private var preMuteVolume: Double = 0.5
    private var isSyncingAudioState: Bool = false
    private var isAudioDeviceListenerRegistered: Bool = false
    private let hardwareQueue = DispatchQueue(label: "com.refswitch.hw.refresh", qos: .userInitiated)

    private var configURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(AppIsolation.configFolderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("config.json")
        if !AppIsolation.isIsolated {
            let legacy = appSupport.appendingPathComponent("RefSwitch/config.json")
            if !FileManager.default.fileExists(atPath: target.path),
               FileManager.default.fileExists(atPath: legacy.path) {
                try? FileManager.default.copyItem(at: legacy, to: target)
            }
        }
        return target
    }

    private var launchAgentURL: URL {
        let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return lib.appendingPathComponent("LaunchAgents/\(AppIsolation.launchAgentLabel).plist")
    }

    private init() {
        loadConfig()
        launchAtLogin = FileManager.default.fileExists(atPath: launchAgentURL.path)
        if !AppIsolation.isIsolated {
            // M1: Uygulama taşındı/güncellendiyse açılış kaydındaki yol yenilenir
            if launchAtLogin,
               let data = try? Data(contentsOf: launchAgentURL),
               let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
               let args = plist["ProgramArguments"] as? [String],
               args.first != Bundle.main.executablePath {
                setLaunchAtLogin(true)
            }
            if !config.didApplyBackgroundDefaultsV3 {
                config.menuPrefs.showDockIcon = false
                config.didApplyBackgroundDefaultsV3 = true
                setLaunchAtLogin(true)
                saveConfig()
            }
        } else {
            config.didApplyBackgroundDefaultsV3 = true
        }
        refreshHardwareState()
        startMonitoring()
    }

    deinit {
        stopMonitoring()
    }

    // MARK: - Persistence

    func loadConfig() {
        guard let data = try? Data(contentsOf: configURL),
              let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return
        }
        config = decoded
    }

    private var saveWorkItem: DispatchWorkItem?
    private let ioQueue = DispatchQueue(label: "com.notchdisplay.config.io", qos: .utility)
    private var isHardwareRefreshInFlight = false

    func saveConfig() {
        saveWorkItem?.cancel()
        let snapshot = config
        let targetURL = configURL
        let item = DispatchWorkItem { [weak self] in
            self?.ioQueue.async {
                guard let data = try? JSONEncoder().encode(snapshot) else { return }
                try? data.write(to: targetURL, options: .atomic)
            }
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    func flushConfigNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        let snapshot = config
        let targetURL = configURL
        ioQueue.sync {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: targetURL, options: .atomic)
        }
    }

    var lang: AppLanguage { config.language }

    func t(_ tr: String, _ en: String) -> String {
        config.language.t(tr, en)
    }

    func applyAppearanceMode() {
        DispatchQueue.main.async {
            NSApp.appearance = self.config.appearanceMode.nsAppearance
        }
    }

    func resetAllSettings() {
        config = AppConfig()
        config.didApplyBackgroundDefaultsV3 = true
        saveConfig()
        syncDockIconVisibility()
        applyAppearanceMode()
        NotchHubController.shared.syncVisibility()
        BrightnessEngine.shared.resetGamma()
        updateEyeRestTimer() // M4: sıfırlamada aktif 20-20-20 zamanlayıcısı da durdurulur
        lastAppliedExternalKeys = [] // M4: başlangıçta takılı monitörler için ayrılma kuralları yeniden değerlendirilir
        refreshHardwareState()
        appendLog(t("Tüm ayarlar varsayılana sıfırlandı.", "All settings were reset to defaults."))
    }

    func syncDockIconVisibility() {
        DispatchQueue.main.async {
            let policy: NSApplication.ActivationPolicy = self.config.menuPrefs.showDockIcon ? .regular : .accessory
            if NSApp.activationPolicy() != policy {
                NSApp.setActivationPolicy(policy)
            }
        }
    }

    // MARK: - Launch at Login

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        let fm = FileManager.default
        let legacyPlist = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
            .appendingPathComponent("LaunchAgents/com.refswitch.app.plist")
        try? fm.removeItem(at: legacyPlist)

        if enabled {
            // M1: DMG, App Translocation veya İndirilenler içinden çalışırken kırık açılış kaydı yazılmaz
            let bundlePath = Bundle.main.bundlePath
            if bundlePath.hasPrefix("/Volumes/") || bundlePath.contains("/AppTranslocation/") || bundlePath.contains("/Downloads/") {
                launchAtLogin = false
                appendLog(t("Otomatik başlatma için önce uygulamayı Uygulamalar klasörüne taşıyın.", "Move the app to Applications before enabling launch at login."))
                return
            }
            let dir = launchAgentURL.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let executablePath = Bundle.main.executablePath ?? "/Applications/NotchDisplay.app/Contents/MacOS/NotchDisplay"
            let plist: [String: Any] = [
                "Label": AppIsolation.launchAgentLabel,
                "ProgramArguments": [executablePath],
                "RunAtLoad": true,
                "KeepAlive": false
            ]
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: launchAgentURL, options: .atomic)
                appendLog(t("Mac açılışında otomatik başlatma açıldı.", "Launch at login enabled."))
            }
        } else {
            try? fm.removeItem(at: launchAgentURL)
            appendLog(t("Mac açılışında otomatik başlatma kapatıldı.", "Launch at login disabled."))
        }
    }

    // MARK: - Hardware Monitoring

    func startMonitoring() {
        guard !isCallbackRegistered else { return }
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        let result = CGDisplayRegisterReconfigurationCallback(cgDisplayReconfigCallback, pointer)
        if result == .success {
            isCallbackRegistered = true
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParamsChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceAppActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        evaluateFrontmostApp(NSWorkspace.shared.frontmostApplication)
        updateEyeRestTimer()
        registerAudioDeviceListeners()
    }

    func stopMonitoring() {
        eyeRestTimer?.invalidate()
        eyeRestTimer = nil
        unregisterAudioDeviceListeners()
        if isCallbackRegistered {
            let pointer = Unmanaged.passUnretained(self).toOpaque()
            CGDisplayRemoveReconfigurationCallback(cgDisplayReconfigCallback, pointer)
            isCallbackRegistered = false
        }
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    /// Madde 15: Varsayılan ses çıkış cihazı değiştiğinde bayat AudioDeviceID kalmasını önler
    private func registerAudioDeviceListeners() {
        guard !isAudioDeviceListenerRegistered else { return }
        var defaultOutAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.refreshAudioState()
            }
        }
        let rc = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultOutAddr,
            DispatchQueue.main,
            block
        )
        if rc == noErr {
            isAudioDeviceListenerRegistered = true
        }
    }

    private func unregisterAudioDeviceListeners() {
        isAudioDeviceListenerRegistered = false
    }

    func updateEyeRestTimer() {
        eyeRestTimer?.invalidate()
        eyeRestTimer = nil
        guard config.eyeRestReminderEnabled && !config.editingModeEnabled else { return }
        eyeRestTimer = Timer.scheduledTimer(withTimeInterval: 20 * 60, repeats: true) { _ in
            OSDHUDController.shared.showEyeRestReminder()
        }
    }

    @objc private func handleScreenParamsChanged() {
        scheduleReevaluation(reason: "Ekran yapılandırması güncellendi")
    }

    @objc private func handleSystemDidWake() {
        // Uyku dönüşünde WindowServer gama tablolarını sıfırlayabildiği için kayıtlı ayarları 0.8 sn sonra geri yükle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self else { return }
            self.applySavedWhiteDimming(for: self.displays)
        }
    }

    @objc private func handleWorkspaceAppActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        evaluateFrontmostApp(app)
    }

    private func evaluateFrontmostApp(_ app: NSRunningApplication?) {
        let bid = (app?.bundleIdentifier ?? "").lowercased()
        let name = (app?.localizedName ?? "").lowercased()
        let exec = (app?.executableURL?.lastPathComponent ?? "").lowercased()

        let detectedName: String?
        if bid.contains("aftereffects") || name.contains("after effects") || exec.contains("after effects") {
            detectedName = "After Effects"
        } else if bid.contains("premierepro") || name.contains("premiere pro") || exec.contains("premiere") {
            detectedName = "Premiere Pro"
        } else if bid.contains("photoshop") || name.contains("photoshop") || exec.contains("photoshop") {
            detectedName = "Photoshop"
        } else if bid.contains("blackmagic-design.davinciresolve") || name.contains("davinci resolve") || exec == "resolve" {
            detectedName = "DaVinci Resolve"
        } else if bid.contains("finalcut") || name.contains("final cut pro") {
            detectedName = "Final Cut Pro"
        } else if bid.contains("com.apple.motionapp") || name == "motion" {
            detectedName = "Motion"
        } else if bid.contains("lightroom") || name.contains("lightroom") {
            detectedName = "Lightroom"
        } else if bid.contains("illustrator") || name.contains("illustrator") {
            detectedName = "Illustrator"
        } else if bid.contains("capcut") || name.contains("capcut") {
            detectedName = "CapCut"
        } else if bid.contains("blender") || name.contains("blender") {
            detectedName = "Blender"
        } else if bid.contains("figma") || name.contains("figma") {
            detectedName = "Figma"
        } else {
            detectedName = nil
        }

        let isCreative = (detectedName != nil)
        pausedAppName = config.editingModeEnabled ? t("Kurgu Modu", "Studio Mode") : detectedName
        if isCreative != isCreativeAppActive {
            isCreativeAppActive = isCreative
            updateWhiteDimmingSuspension()
        }
    }

    func setAppSwitcherActive(_ active: Bool) {
        isAppSwitcherActive = active
    }

    func toggleEditingMode(_ enabled: Bool? = nil) {
        let next = enabled ?? !config.editingModeEnabled
        guard config.editingModeEnabled != next else { return }
        config.editingModeEnabled = next
        if next && NightShiftBridge.shared.isAvailable {
            if NightShiftBridge.shared.setEnabled(false) {
                nightShiftDisabledByApp = true
            }
        }
        saveConfig()
        updateEyeRestTimer()
        evaluateFrontmostApp(NSWorkspace.shared.frontmostApplication)
        updateWhiteDimmingSuspension()
        appendLog(next
            ? t("Kurgu Modu açıldı — orijinal renkler korunuyor, beyaz yumuşatma ve mola bildirimleri duraklatıldı.", "Studio Mode enabled — original colors preserved, white softening and eye-rest alerts paused.")
            : t("Kurgu Modu kapatıldı — kayıtlı ekran konforu ayarları geri yüklendi.", "Studio Mode disabled — saved display comfort settings restored.")
        )
    }

    func updateWhiteDimmingSuspension() {
        let shouldSuspend = config.editingModeEnabled || (config.pauseWhiteDimmingInCreativeApps && isCreativeAppActive)
        if isWhiteDimmingTemporarilyPaused != shouldSuspend {
            isWhiteDimmingTemporarilyPaused = shouldSuspend
        }
        if config.editingModeEnabled {
            pausedAppName = t("Kurgu Modu", "Studio Mode")
        }
        BrightnessEngine.shared.setWhiteDimmingSuspended(shouldSuspend, displayIDs: displays.map { $0.id }, smooth: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            self?.syncWhiteDimmingStatuses()
        }
    }

    func syncWhiteDimmingStatuses() {
        var next: [CGDirectDisplayID: WhiteDimmingApplyStatus] = [:]
        for disp in displays {
            next[disp.id] = BrightnessEngine.shared.whiteDimmingStatus(for: disp.id)
        }
        if whiteDimmingStatuses != next {
            whiteDimmingStatuses = next
        }
    }

    func refreshHardwareState() {
        // Hızlı yerel verileri ana iş parçacığında anında güncelle (sıfır disk/IPC beklemesi)
        refreshAudioState()
        for disp in displays where disp.isBuiltIn {
            if BrightnessEngine.shared.isBrightnessLocked(for: disp) {
                if let sw = BrightnessEngine.shared.softwareBrightness(for: disp.id) {
                    brightnessValues[disp.id] = Double(sw)
                }
            } else if let bVal = BuiltInBrightnessBridge.shared.getBrightness(for: disp.id) {
                brightnessValues[disp.id] = Double(bVal)
            }
        }

        guard !isHardwareRefreshInFlight else { return }
        isHardwareRefreshInFlight = true

        let useDDC = config.useDDCForExternal
        let existingContrast = contrastValues
        let activeAudioID = activeAudioDeviceID
        let activeAudioDevice = audioDevices.first(where: { $0.id == activeAudioID })
        // Madde 17: Yalnızca aktif ses aygıtı gerçekten harici HDMI/DP (sistem sesi desteklemeyen) ise DDC sesi oku;
        // dahili hoparlör/kulaklıkta geçici okuma hatasında DDC'nin 0 değeri masterVolume'u ezmesin.
        let activeAudioNeedsDDC = (activeAudioID != 0)
            && (activeAudioDevice?.supportsSystemVolume == false)
            && (AudioEngine.shared.getSystemVolumeInstant(for: activeAudioID) == nil)

        hardwareQueue.async { [weak self] in
            let currentDisplays = DisplayEngine.shared.connectedDisplays()
            let profiles = ColorSyncBridge.shared.installedICCProfiles()
            BrightnessEngine.shared.refreshDisplays()

            var locked = Set<CGDirectDisplayID>()
            var nextModes: [CGDirectDisplayID: BrightnessControlMode] = [:]
            var nextBrightness: [CGDirectDisplayID: Double] = [:]
            var nextContrast: [CGDirectDisplayID: Double] = [:]

            for disp in currentDisplays {
                if disp.isBuiltIn {
                    nextModes[disp.id] = .appleNative
                    let isLocked = BrightnessEngine.shared.isBrightnessLocked(for: disp)
                    if isLocked {
                        locked.insert(disp.id)
                        if let sw = BrightnessEngine.shared.softwareBrightness(for: disp.id) {
                            nextBrightness[disp.id] = Double(sw)
                        } else if let bVal = BuiltInBrightnessBridge.shared.getBrightness(for: disp.id) {
                            nextBrightness[disp.id] = Double(bVal)
                        }
                    } else {
                        BrightnessEngine.shared.clearSoftwareBrightness(for: disp.id)
                        if let bVal = BuiltInBrightnessBridge.shared.getBrightness(for: disp.id) {
                            nextBrightness[disp.id] = Double(bVal)
                        }
                    }
                } else {
                    let mode = BrightnessEngine.shared.controlMode(
                        for: disp,
                        allDisplays: currentDisplays,
                        useDDC: useDDC
                    )
                    nextModes[disp.id] = mode
                    nextBrightness[disp.id] = Double(
                        BrightnessEngine.shared.getBrightness(
                            for: disp,
                            allDisplays: currentDisplays,
                            useDDC: useDDC
                        )
                    )
                    if mode == .ddcHardware {
                        if let cVal = BrightnessEngine.shared.getContrast(for: disp, allDisplays: currentDisplays) {
                            nextContrast[disp.id] = Double(cVal)
                        } else {
                            nextContrast[disp.id] = existingContrast[disp.id] ?? 0.5
                        }
                    }
                }
            }

            let ddcVol: Double? = activeAudioNeedsDDC
                ? AudioEngine.shared.readDDCVolumeBackground().map { Double($0) }
                : nil

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isHardwareRefreshInFlight = false
                self.displays = currentDisplays
                self.iccProfiles = profiles
                self.brightnessLockedDisplays = locked
                for (id, mode) in nextModes { self.controlModes[id] = mode }
                for (id, b) in nextBrightness { self.brightnessValues[id] = b }
                for (id, c) in nextContrast { self.contrastValues[id] = c }
                if let ddcVol = ddcVol, ddcVol.isFinite, ddcVol >= 0.0, ddcVol <= 1.0,
                   self.audioDevices.first(where: { $0.id == self.activeAudioDeviceID })?.supportsSystemVolume == false {
                    self.isSyncingAudioState = true
                    self.masterVolume = ddcVol
                    self.isSyncingAudioState = false
                }
                self.applySavedWhiteDimming(for: currentDisplays)
            }
        }
    }

    func refreshAudioState() {
        isSyncingAudioState = true
        defer { isSyncingAudioState = false }
        audioDevices = AudioEngine.shared.outputDevices()
        if let activeID = AudioEngine.shared.defaultOutputDeviceID() {
            activeAudioDeviceID = activeID
            if let sysVol = AudioEngine.shared.getSystemVolumeInstant(for: activeID),
               sysVol.isFinite, sysVol >= 0.0, sysVol <= 1.0 {
                let dVol = Double(sysVol)
                if abs(masterVolume - dVol) > 0.001 {
                    masterVolume = dVol
                }
                if dVol > 0.005 {
                    preMuteVolume = dVol
                }
            }
            let mutedNow = AudioEngine.shared.isMuted(for: activeID)
            if isMuted != mutedNow {
                isMuted = mutedNow
            }
        }
    }

    // MARK: - Live Controls

    func isSoftwareGammaBlocked(for display: DisplayInfo) -> Bool {
        guard !display.isBuiltIn else { return false }
        let mode = controlModes[display.id] ?? .softwareGamma
        return mode == .softwareGamma && config.avoidGammaManipulation
    }

    func setBrightness(_ value: Double, for display: DisplayInfo) {
        if isSoftwareGammaBlocked(for: display) { return }
        let snapped = config.menuPrefs.snapSliders ? snapValue(value) : value
        brightnessValues[display.id] = snapped
        BrightnessEngine.shared.setBrightness(
            Float(snapped),
            for: display,
            allDisplays: displays,
            useDDC: config.useDDCForExternal
        )
    }

    func setContrast(_ value: Double, for display: DisplayInfo) {
        let snapped = config.menuPrefs.snapSliders ? snapValue(value) : value
        contrastValues[display.id] = snapped
        BrightnessEngine.shared.setContrast(Float(snapped), for: display, allDisplays: displays)
    }

    func whiteDimmingProfile(for display: DisplayInfo) -> WhiteDimmingProfile {
        config.whiteDimmingProfilesByKey[display.uniqueKey] ?? WhiteDimmingProfile()
    }

    func canUndoWhiteDimming(for display: DisplayInfo) -> Bool {
        undoableWhiteDimmingKeys.contains(display.uniqueKey)
    }

    func updateWhiteDimmingProfile(_ profile: WhiteDimmingProfile, for display: DisplayInfo, recordUndo: Bool = true) {
        // M2: Kaydırıcı hem Binding.set hem onChanged ile aynı değeri iki kez gönderir; ikincisi yok sayılır
        let current = whiteDimmingProfile(for: display)
        if current == profile { return }
        if recordUndo {
            previousWhiteDimmingByKey[display.uniqueKey] = current
            undoableWhiteDimmingKeys.insert(display.uniqueKey)
        }
        config.whiteDimmingProfilesByKey[display.uniqueKey] = profile
        saveConfig()
        let st = BrightnessEngine.shared.setWhiteDimming(profile.resolvedParams(), for: display.id)
        whiteDimmingStatuses[display.id] = st
        updateWhiteDimmingSuspension()
    }

    func undoWhiteDimming(for display: DisplayInfo) {
        guard let prev = previousWhiteDimmingByKey.removeValue(forKey: display.uniqueKey) else { return }
        undoableWhiteDimmingKeys.remove(display.uniqueKey)
        config.whiteDimmingProfilesByKey[display.uniqueKey] = prev
        saveConfig()
        let st = BrightnessEngine.shared.setWhiteDimming(prev.resolvedParams(), for: display.id)
        whiteDimmingStatuses[display.id] = st
        updateWhiteDimmingSuspension()
        appendLog(t("\(display.name): Beyaz yumuşatma önceki ayarına geri alındı.", "\(display.name): White softening reverted to previous setting."))
    }

    func applySavedWhiteDimming(for currentDisplays: [DisplayInfo]) {
        for disp in currentDisplays {
            let profile = whiteDimmingProfile(for: disp)
            let st = BrightnessEngine.shared.setWhiteDimming(profile.resolvedParams(), for: disp.id)
            whiteDimmingStatuses[disp.id] = st
        }
        updateWhiteDimmingSuspension()
    }

    func applyEyeHealthPresetToAll(_ preset: WhiteDimmingPreset, target: String? = nil) {
        let recommended = WhiteDimmingProfile(
            enabled: true,
            preset: preset,
            strength: preset.defaultStrength,
            overallDim: preset.defaultOverallDim,
            clarity: preset.defaultClarity,
            threshold: preset.defaultThreshold,
            warmth: preset.defaultWarmth
        )
        for disp in displays where target == nil || target == disp.uniqueKey {
            config.whiteDimmingProfilesByKey[disp.uniqueKey] = recommended
            BrightnessEngine.shared.setWhiteDimming(recommended.resolvedParams(), for: disp.id)
        }
        saveConfig()
        updateWhiteDimmingSuspension()
        appendLog(t("\(preset.label(lang)) modu uygulandı.", "\(preset.label(lang)) mode applied."))
    }

    func applyEyeHealthRecommendedToAll() {
        applyEyeHealthPresetToAll(.eyeHealth)
    }

    func disableWhiteDimmingAll(target: String? = nil) {
        for disp in displays where target == nil || target == disp.uniqueKey {
            var p = whiteDimmingProfile(for: disp)
            p.enabled = false
            config.whiteDimmingProfilesByKey[disp.uniqueKey] = p
            BrightnessEngine.shared.setWhiteDimming(p.resolvedParams(), for: disp.id)
        }
        saveConfig()
        appendLog(t("Beyaz Kısma kapatıldı.", "White Dimming disabled."))
    }

    func selectAudioDevice(_ device: AudioOutputDevice) {
        if AudioEngine.shared.setDefaultOutputDevice(id: device.id) {
            activeAudioDeviceID = device.id
            if let sysVol = AudioEngine.shared.getSystemVolumeInstant(for: device.id) {
                masterVolume = Double(sysVol)
            }
            isMuted = AudioEngine.shared.isMuted(for: device.id)
            appendLog(t("Ses kanalı → \(device.name)", "Audio output → \(device.name)"))
        }
    }

    /// Madde 17: Slider binding feedback loop'unu ve okuma hatasında yanlışlıkla 0 yazılmasını engeller.
    static func shouldIgnoreVolumeWrite(
        requested: Double,
        current: Double,
        isMuted: Bool,
        isSyncing: Bool,
        userInitiated: Bool
    ) -> Bool {
        guard requested.isFinite else { return true }
        if isSyncing { return true }
        // Sessiz moddayken SwiftUI Slider binding'i 0.0 yansıttığı için kullanıcı dışı/tekrarlı 0 yazımını yoksay
        if isMuted && requested <= 0.0005 { return true }
        if !userInitiated && abs(requested - current) < 0.001 { return true }
        return false
    }

    func setMasterVolume(_ value: Double, userInitiated: Bool = true) {
        let clamped = max(0.0, min(1.0, value))
        if Self.shouldIgnoreVolumeWrite(
            requested: clamped,
            current: masterVolume,
            isMuted: isMuted,
            isSyncing: isSyncingAudioState,
            userInitiated: userInitiated
        ) {
            return
        }
        // Madde 15: Her ses değişiminde güncel varsayılan çıkış cihazını doğrula (bayat ID olmasın)
        if let liveID = AudioEngine.shared.defaultOutputDeviceID(), liveID != activeAudioDeviceID {
            activeAudioDeviceID = liveID
        }
        let snapped = config.menuPrefs.snapSliders ? snapValue(clamped) : clamped
        if abs(masterVolume - snapped) > 0.0005 {
            masterVolume = snapped
        }
        if snapped > 0.005 {
            preMuteVolume = snapped
            if isMuted {
                isMuted = false
                if activeAudioDeviceID != 0 {
                    _ = AudioEngine.shared.setMute(false, for: activeAudioDeviceID)
                }
            }
        }
        guard activeAudioDeviceID != 0 else { return }
        _ = AudioEngine.shared.setVolume(Float(snapped), for: activeAudioDeviceID)
    }

    func toggleMute() {
        guard activeAudioDeviceID != 0 else { return }
        let nextMute = !isMuted
        let hasSystemVolume = AudioEngine.shared.getSystemVolumeInstant(for: activeAudioDeviceID) != nil

        if hasSystemVolume {
            if AudioEngine.shared.setMute(nextMute, for: activeAudioDeviceID) {
                isMuted = nextMute
            }
            return
        }

        // Harici DDC monitörler (örn. MateView): VCP 0x8D donanım kilidine sokabildiği için
        // yalnızca DDC ses seviyesini (VCP 0x62) 0'a indirip açarken önceki seviyeyi geri yükle.
        if nextMute {
            if masterVolume > 0.01 {
                preMuteVolume = masterVolume
            }
            isMuted = true
            _ = AudioEngine.shared.setVolume(0.0, for: activeAudioDeviceID)
        } else {
            let restore = preMuteVolume > 0.01 ? preMuteVolume : 0.4
            isMuted = false
            masterVolume = restore
            _ = AudioEngine.shared.setVolume(Float(restore), for: activeAudioDeviceID)
        }
    }

    func disableNightShiftNow() {
        if NightShiftBridge.shared.setEnabled(false) {
            nightShiftDisabledByApp = true
            appendLog(t("Renk doğruluğu için Night Shift kapatıldı.", "Night Shift disabled for color accuracy."))
        }
    }

    private func snapValue(_ v: Double) -> Double {
        let stops: [Double] = [0.0, 0.25, 0.5, 0.75, 1.0]
        for stop in stops where abs(v - stop) < 0.03 {
            return stop
        }
        return v
    }

    // MARK: - Automatic Rule Evaluation

    func scheduleReevaluation(reason: String, delay: TimeInterval = 1.5) {
        debounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.evaluateAndApply(force: false, reason: reason)
        }
        debounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func evaluateAndApply(force: Bool, reason: String) {
        let currentDisplays = DisplayEngine.shared.connectedDisplays()
        displays = currentDisplays

        let externalDisplays = currentDisplays.filter { !$0.isBuiltIn }
        let builtInDisplay = currentDisplays.first(where: { $0.isBuiltIn })
        let currentExternalKeys = Set(externalDisplays.map { $0.uniqueKey })

        guard config.autoSwitchEnabled || force else {
            lastAppliedExternalKeys = currentExternalKeys
            refreshHardwareState()
            return
        }

        if !force && currentExternalKeys == lastAppliedExternalKeys {
            return
        }

        lastAppliedExternalKeys = currentExternalKeys

        if externalDisplays.isEmpty {
            if let builtIn = builtInDisplay, config.builtInTargetOnDisconnect.type != .none {
                let ok = DisplayEngine.shared.apply(target: config.builtInTargetOnDisconnect, to: builtIn.id)
                if ok { selectedColorTargets[builtIn.id] = config.builtInTargetOnDisconnect }
                appendLog(t("\(reason): Harici monitör çıkarıldı → \(builtIn.name): '\(config.builtInTargetOnDisconnect.displayName)' \(ok ? "uygulandı" : "uygulanamadı").", "\(reason): External display disconnected → \(builtIn.name): '\(config.builtInTargetOnDisconnect.displayName)' \(ok ? "applied" : "failed")."))
            }
            if let fallbackAudioUID = config.audioOutputUIDOnDisconnect, !fallbackAudioUID.isEmpty {
                if AudioEngine.shared.setDefaultOutputDevice(uid: fallbackAudioUID) {
                    appendLog(t("Ses kanalı varsayılana döndürüldü.", "Audio output reverted to default."))
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.refreshHardwareState()
            }
            return
        }

        // Harici monitör bağlandı: Renk doğruluğu için istenirse Night Shift'i kapat
        if config.disableNightShiftOnConnect && NightShiftBridge.shared.isAvailable {
            if NightShiftBridge.shared.setEnabled(false) {
                nightShiftDisabledByApp = true
                appendLog(t("Harici monitör bağlandı → Renk doğruluğu için Night Shift kapatıldı.", "External display connected → Night Shift disabled for color accuracy."))
            }
        }

        var appliedAny = false
        for ext in externalDisplays {
            let matchedRule = config.rules.first(where: { $0.isEnabled && $0.monitorKey == ext.uniqueKey })
                ?? config.rules.first(where: { $0.isEnabled && $0.monitorKey == MonitorRule.anyExternalKey })

            guard let rule = matchedRule else { continue }
            appliedAny = true

            if let builtIn = builtInDisplay, rule.builtInTargetOnConnect.type != .none {
                let ok = DisplayEngine.shared.apply(target: rule.builtInTargetOnConnect, to: builtIn.id)
                if ok { selectedColorTargets[builtIn.id] = rule.builtInTargetOnConnect }
                appendLog(t("\(ext.name) bağlandı → \(builtIn.name): '\(rule.builtInTargetOnConnect.displayName)' \(ok ? "uygulandı" : "uygulanamadı").", "\(ext.name) connected → \(builtIn.name): '\(rule.builtInTargetOnConnect.displayName)' \(ok ? "applied" : "failed")."))
            }

            if rule.externalTargetOnConnect.type != .none {
                let ok = DisplayEngine.shared.apply(target: rule.externalTargetOnConnect, to: ext.id)
                if ok { selectedColorTargets[ext.id] = rule.externalTargetOnConnect }
                appendLog(t("\(ext.name) bağlandı → \(ext.name): '\(rule.externalTargetOnConnect.displayName)' \(ok ? "uygulandı" : "uygulanamadı").", "\(ext.name) connected → \(ext.name): '\(rule.externalTargetOnConnect.displayName)' \(ok ? "applied" : "failed")."))
            }

            if let builtIn = builtInDisplay, let bBright = rule.builtInBrightnessOnConnect {
                setBrightness(bBright, for: builtIn)
            }

            if let eBright = rule.externalBrightnessOnConnect {
                setBrightness(eBright, for: ext)
            }

            if let audioUID = rule.audioOutputUIDOnConnect, !audioUID.isEmpty {
                if AudioEngine.shared.setDefaultOutputDevice(uid: audioUID) {
                    let devName = audioDevices.first(where: { $0.uid == audioUID })?.name ?? t("Ses Aygıtı", "Audio Device")
                    appendLog(t("\(ext.name) bağlandı → Ses kanalı: \(devName)", "\(ext.name) connected → Audio output: \(devName)"))
                }
            }

            if let vol = rule.audioVolumeOnConnect, let activeID = AudioEngine.shared.defaultOutputDeviceID() {
                _ = AudioEngine.shared.setVolume(Float(vol), for: activeID)
            }
        }

        if !appliedAny {
            appendLog(t("\(reason): Bağlı harici monitör için aktif kural bulunamadı.", "\(reason): No active rule found for connected external display."))
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func applyManualTarget(_ target: ColorTarget, to display: DisplayInfo) {
        selectedColorTargets[display.id] = target
        if let idx = displays.firstIndex(where: { $0.id == display.id }) {
            let old = displays[idx]
            let nextRef = (target.type == .referenceMode) ? target.displayName : old.activeReferenceMode
            let nextICC = (target.type == .iccProfile) ? target.displayName : old.activeICCProfileName
            displays[idx] = DisplayInfo(
                id: old.id,
                uniqueKey: old.uniqueKey,
                name: old.name,
                isBuiltIn: old.isBuiltIn,
                isMain: old.isMain,
                isMirrored: old.isMirrored,
                originX: old.originX,
                originY: old.originY,
                logicalWidth: old.logicalWidth,
                logicalHeight: old.logicalHeight,
                pixelWidth: old.pixelWidth,
                pixelHeight: old.pixelHeight,
                refreshRateHz: old.refreshRateHz,
                availableRefreshRates: old.availableRefreshRates,
                rotationDegrees: old.rotationDegrees,
                canRotate: old.canRotate,
                isHiDPI: old.isHiDPI,
                supportsReferenceModes: old.supportsReferenceModes,
                availableReferenceModes: old.availableReferenceModes,
                activeReferenceMode: nextRef,
                activeICCProfileName: nextICC
            )
        }
        let ok = DisplayEngine.shared.apply(target: target, to: display.id)
        appendLog(t("Manuel geçiş → \(display.name): '\(target.displayName)' \(ok ? "uygulandı" : "uygulanamadı").", "Manual switch → \(display.name): '\(target.displayName)' \(ok ? "applied" : "failed")."))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func setRefreshRate(_ hz: Int, for display: DisplayInfo) {
        let ok = DisplayEngine.shared.setRefreshRate(hz, for: display.id)
        if ok, let idx = displays.firstIndex(where: { $0.id == display.id }) {
            let old = displays[idx]
            displays[idx] = DisplayInfo(
                id: old.id,
                uniqueKey: old.uniqueKey,
                name: old.name,
                isBuiltIn: old.isBuiltIn,
                isMain: old.isMain,
                isMirrored: old.isMirrored,
                originX: old.originX,
                originY: old.originY,
                logicalWidth: old.logicalWidth,
                logicalHeight: old.logicalHeight,
                pixelWidth: old.pixelWidth,
                pixelHeight: old.pixelHeight,
                refreshRateHz: hz,
                availableRefreshRates: old.availableRefreshRates,
                rotationDegrees: old.rotationDegrees,
                canRotate: old.canRotate,
                isHiDPI: old.isHiDPI,
                supportsReferenceModes: old.supportsReferenceModes,
                availableReferenceModes: old.availableReferenceModes,
                activeReferenceMode: old.activeReferenceMode,
                activeICCProfileName: old.activeICCProfileName
            )
        }
        appendLog(t("Yenileme hızı → \(display.name): \(hz) Hz \(ok ? "uygulandı" : "uygulanamadı").", "Refresh rate → \(display.name): \(hz) Hz \(ok ? "applied" : "failed")."))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func setRotation(_ degrees: Int, for display: DisplayInfo) {
        let ok = DisplayEngine.shared.setRotation(degrees, for: display.id)
        if ok, let idx = displays.firstIndex(where: { $0.id == display.id }) {
            let old = displays[idx]
            displays[idx] = DisplayInfo(
                id: old.id,
                uniqueKey: old.uniqueKey,
                name: old.name,
                isBuiltIn: old.isBuiltIn,
                isMain: old.isMain,
                isMirrored: old.isMirrored,
                originX: old.originX,
                originY: old.originY,
                logicalWidth: old.logicalWidth,
                logicalHeight: old.logicalHeight,
                pixelWidth: old.pixelWidth,
                pixelHeight: old.pixelHeight,
                refreshRateHz: old.refreshRateHz,
                availableRefreshRates: old.availableRefreshRates,
                rotationDegrees: degrees,
                canRotate: old.canRotate,
                isHiDPI: old.isHiDPI,
                supportsReferenceModes: old.supportsReferenceModes,
                availableReferenceModes: old.availableReferenceModes,
                activeReferenceMode: old.activeReferenceMode,
                activeICCProfileName: old.activeICCProfileName
            )
        }
        appendLog(t("Ekran döndürme → \(display.name): \(degrees)° \(ok ? "uygulandı" : "uygulanamadı").", "Display rotation → \(display.name): \(degrees)° \(ok ? "applied" : "failed")."))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func arrangeDisplay(_ display: DisplayInfo, relativeTo anchor: DisplayInfo, side: DisplayArrangementSide) {
        let ok = DisplayEngine.shared.arrangeDisplay(display.id, relativeTo: anchor.id, side: side)
        appendLog(t(
            "Ekran yerleşimi → \(display.name), \(anchor.name) ekranının \(side.label(lang)) tarafına \(ok ? "taşındı" : "taşınamadı").",
            "Display arrangement → \(display.name) moved to \(side.label(lang)) of \(anchor.name) \(ok ? "successfully" : "failed")."
        ))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func applyDisplayOrigins(_ origins: [CGDirectDisplayID: CGPoint]) {
        let ok = DisplayEngine.shared.setDisplayOrigins(origins)
        appendLog(t(
            "Ekran yerleşimi \(ok ? "güncellendi" : "güncellenemedi").",
            "Display arrangement \(ok ? "updated" : "failed")."
        ))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func setMainDisplay(_ display: DisplayInfo) {
        let ok = DisplayEngine.shared.setMainDisplay(display.id, allDisplays: displays)
        appendLog(t(
            "Ana ekran → \(display.name) \(ok ? "ayarlandı" : "ayarlanamadı").",
            "Main display → \(display.name) \(ok ? "set" : "failed")."
        ))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func toggleMirroring(target: DisplayInfo, source: DisplayInfo) {
        let nextEnabled = !target.isMirrored
        let ok = DisplayEngine.shared.setMirroring(enabled: nextEnabled, targetID: target.id, sourceID: source.id)
        appendLog(t(
            "Ekran yansıtma → \(nextEnabled ? "Açıldı" : "Genişletilmiş moda geçildi") (\(ok ? "tamam" : "başarısız")).",
            "Display mirroring → \(nextEnabled ? "Enabled" : "Switched to extended") (\(ok ? "ok" : "failed"))."
        ))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshHardwareState()
        }
    }

    func upsertRule(_ rule: MonitorRule) {
        if let idx = config.rules.firstIndex(where: { $0.id == rule.id }) {
            config.rules[idx] = rule
        } else {
            config.rules.append(rule)
        }
        saveConfig()
    }

    func deleteRule(id: UUID) {
        config.rules.removeAll { $0.id == id }
        saveConfig()
    }

    func appendLog(_ message: String) {
        let entry = ActivityLogEntry(timestamp: Date(), message: message)
        logs.insert(entry, at: 0)
        if logs.count > 40 {
            logs.removeLast(logs.count - 40)
        }
        CrashFeedbackManager.shared.logEvent(message) // M10: app.log artık gerçekten doluyor
    }
}

enum OERUsageCounter {
    private static let installIdKey = "oer_usage_install_id"
    private static let lastPingKey = "oer_usage_last_ping"
    private static let endpointConfigURL = URL(string: "https://raw.githubusercontent.com/oerium/NotchDisplay/main/docs/usage-endpoint.txt")!
    private static let allowedPrefix = "https://script.google.com/macros/s/"

    static func scheduleIfNeeded() {
        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 15.0) {
            runOncePerDay()
        }
    }

    private static func todayString() -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: Date())
    }

    private static func runOncePerDay() {
        let defaults = UserDefaults.standard
        let today = todayString()
        if defaults.string(forKey: lastPingKey) == today {
            return
        }

        let installId: String
        if let existing = defaults.string(forKey: installIdKey), !existing.isEmpty {
            installId = existing
        } else {
            installId = UUID().uuidString
            defaults.set(installId, forKey: installIdKey)
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 5
        cfg.timeoutIntervalForResource = 10
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: cfg)

        session.dataTask(with: endpointConfigURL) { data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let rawText = String(data: data, encoding: .utf8) else {
                session.invalidateAndCancel()
                return
            }

            let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix(allowedPrefix),
                  let targetURL = URL(string: trimmed) else {
                session.invalidateAndCancel()
                return
            }

            let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
            let payload: [String: String] = [
                "installId": installId,
                "app": "NotchDisplay",
                "os": "macOS",
                "version": version
            ]
            guard let body = try? JSONSerialization.data(withJSONObject: payload, options: []) else {
                session.invalidateAndCancel()
                return
            }

            var req = URLRequest(url: targetURL)
            req.httpMethod = "POST"
            req.timeoutInterval = 8
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = body

            session.dataTask(with: req) { _, postResp, postErr in
                defer { session.finishTasksAndInvalidate() }
                guard postErr == nil,
                      let postHTTP = postResp as? HTTPURLResponse,
                      (200...299).contains(postHTTP.statusCode) else {
                    return
                }
                UserDefaults.standard.set(today, forKey: lastPingKey)
            }.resume()
        }.resume()
    }
}
