import ApplicationServices
import Cocoa
import CoreAudio
import EventKit
import IOKit.ps
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shelf, Calendar & Media Models

struct ShelfFileItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var name: String { url.lastPathComponent }
}

struct CalendarEventItem: Identifiable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let calendarColor: NSColor
    let meetingURL: URL?

    func timeLabel(_ lang: AppLanguage) -> String {
        if isAllDay { return lang.t("Tüm Gün", "All Day") }
        let df = DateFormatter()
        df.locale = Locale(identifier: lang.localeIdentifier)
        df.dateFormat = "HH:mm"
        return "\(df.string(from: startDate)) – \(df.string(from: endDate))"
    }
}

struct NowPlayingInfo: Equatable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var appName: String = ""
    var bundleID: String = ""
    var mediaURL: String = ""
    var isPlaying: Bool = false
    var artwork: NSImage? = nil

    var hasTrack: Bool { !title.isEmpty }

    /// Madde 4: YouTube / YouTube Music / Shorts / Live URL'lerinden 11 karakterlik video ID'sini çıkarır.
    static func extractYouTubeVideoID(from urlString: String) -> String? {
        guard !urlString.isEmpty, let comps = URLComponents(string: urlString) else { return nil }
        let host = (comps.host ?? "").lowercased()
        let path = comps.path
        var candidate: String? = nil

        if host.contains("youtu.be") {
            candidate = path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).components(separatedBy: "/").first
        } else if host.contains("youtube.com") {
            if let v = comps.queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty {
                candidate = v
            } else {
                let segs = path.split(separator: "/").map(String.init)
                if segs.count >= 2 && ["shorts", "live", "embed", "v"].contains(segs[0].lowercased()) {
                    candidate = segs[1]
                }
            }
        }
        guard let id = candidate,
              id.count == 11,
              id.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil else {
            return nil
        }
        return id
    }

    var thumbnailURL: URL? {
        guard !mediaURL.isEmpty else { return nil }
        if let ytID = Self.extractYouTubeVideoID(from: mediaURL) {
            return URL(string: "https://i.ytimg.com/vi/\(ytID)/hqdefault.jpg")
        }
        guard let url = URL(string: mediaURL) else { return nil }
        let lower = mediaURL.lowercased()
        if mediaURL.hasPrefix("https://") &&
            (lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".png") || lower.hasSuffix(".webp") ||
             lower.contains("scdn.co") || lower.contains("ytimg.com") || lower.contains("mzstatic.com")) {
            return url
        }
        return nil
    }

    static func == (lhs: NowPlayingInfo, rhs: NowPlayingInfo) -> Bool {
        lhs.title == rhs.title &&
        lhs.artist == rhs.artist &&
        lhs.album == rhs.album &&
        lhs.appName == rhs.appName &&
        lhs.bundleID == rhs.bundleID &&
        lhs.mediaURL == rhs.mediaURL &&
        lhs.isPlaying == rhs.isPlaying &&
        lhs.artwork === rhs.artwork
    }
}

/// Madde 12, 13, 16: Çentik güvenli alan, bildirim ve görünürlük hesapları (birim test edilebilir saf mantık)
enum NotchGeometry {
    struct HUDMetrics: Equatable {
        let width: CGFloat
        let height: CGFloat
        let topSafeInset: CGFloat
    }

    static func inlineHUDMetrics(
        hasHardwareNotch: Bool,
        hardwareNotchHeight: CGFloat,
        form: NotchShapeForm
    ) -> HUDMetrics {
        let safeTop: CGFloat = hasHardwareNotch ? max(28, min(46, hardwareNotchHeight)) : 0
        let contentH: CGFloat = (form == .compactSlim) ? 44 : 48
        let baseW: CGFloat = (form == .studioBar) ? 380 : 348
        return HUDMetrics(width: baseW, height: safeTop + contentH, topSafeInset: safeTop)
    }

    static func shouldShowNotchSurface(
        mode: NotchDisplayMode,
        isExpanded: Bool,
        isPinned: Bool,
        hudVisible: Bool,
        isPlayingMedia: Bool,
        isRenderActive: Bool,
        isHoveringTrigger: Bool
    ) -> Bool {
        if isExpanded || isPinned || hudVisible { return true }
        switch mode {
        case .alwaysVisible:
            return true
        case .hoverOnly:
            return isHoveringTrigger
        case .autoOnActivity:
            return isPlayingMedia || isRenderActive || isHoveringTrigger
        }
    }
}

enum NotchTab: String, CaseIterable, Identifiable {
    case media = "Medya"
    case calendar = "Takvim"
    case shelf = "Dosya Rafı"
    case screenshots = "Görüntüler"
    case monitor = "Ekran & Göz"

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .media: return lang.t("Medya", "Media")
        case .calendar: return lang.t("Takvim", "Calendar")
        case .shelf: return lang.t("Dosya Rafı", "File Shelf")
        case .screenshots: return lang.t("Görüntüler", "Screenshots")
        case .monitor: return lang.t("Ekran & Göz", "Display & Eye")
        }
    }

    var icon: String {
        switch self {
        case .media: return "music.note"
        case .calendar: return "calendar"
        case .shelf: return "tray.and.arrow.down"
        case .screenshots: return "photo.on.rectangle.angled"
        case .monitor: return "eye"
        }
    }
}

struct RenderActivityStatus: Equatable {
    var isActive: Bool = false
    var appName: String = ""
    var progressPercent: Int? = nil   // Yalnızca pencere başlığında gerçek % okunursa dolar; asla uydurulmaz
    var cpuPercent: Double? = nil
    var elapsedSeconds: Int = 0

    static let idle = RenderActivityStatus()

    var elapsedFormatted: String {
        let m = elapsedSeconds / 60
        let s = elapsedSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    func compactLabel(_ lang: AppLanguage) -> String {
        guard isActive else { return lang.t("Boşta", "Idle") }
        if let pct = progressPercent {
            return "\(appName) \(pct)%"
        }
        return "\(appName) · \(elapsedFormatted)"
    }

    func detailLabel(_ lang: AppLanguage) -> String {
        guard isActive else { return lang.t("Aktif render/dışa aktarım algılanmadı", "No active render/export detected") }
        if let pct = progressPercent {
            return lang.t("\(appName) · İlerleme %\(pct) (\(elapsedFormatted))", "\(appName) · Progress \(pct)% (\(elapsedFormatted))")
        }
        if let cpu = cpuPercent, cpu >= 10 {
            return lang.t("\(appName) · Yoğun işlem (CPU %\(Int(cpu.rounded())), \(elapsedFormatted))", "\(appName) · Active processing (CPU \(Int(cpu.rounded()))%, \(elapsedFormatted))")
        }
        return lang.t("\(appName) · İşlem aktif (\(elapsedFormatted))", "\(appName) · Process active (\(elapsedFormatted))")
    }
}

enum NotchCalendarScope: String, CaseIterable, Identifiable {
    case daily = "Günlük"
    case weekly = "Haftalık"
    case monthly = "Aylık"

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .daily: return lang.t("Günlük", "Day")
        case .weekly: return lang.t("Haftalık", "Week")
        case .monthly: return lang.t("Aylık", "Month")
        }
    }
}

// MARK: - MediaRemote + Apple Music / Spotify Bridge

final class MediaControllerBridge {
    static let shared = MediaControllerBridge()

    // MediaRemote standart komut ID'leri (Madde 11)
    static let kMRTogglePlayPause: UInt32 = 2
    static let kMRNextTrack: UInt32 = 4
    static let kMRPreviousTrack: UInt32 = 5

    // C1: MRMediaRemoteGetNowPlayingInfo bir Objective-C bloğu bekler; Swift closure değil (ABI uyumu, EXC_BAD_ACCESS yok)
    private typealias NowPlayingBlock = @convention(block) (CFDictionary?) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, NowPlayingBlock) -> Void
    private typealias SendCmdFn = @convention(c) (UInt32, AnyObject?) -> Bool

    private var getInfoFn: GetInfoFn?
    private var sendCmdFn: SendCmdFn?
    private let mediaQueue = DispatchQueue(label: "com.notchdisplay.media", qos: .utility)
    private let commandLock = NSLock()
    private var lastMediaCommandAt: Date = .distantPast

    private init() {
        if let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY) {
            if let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
                getInfoFn = unsafeBitCast(sym, to: GetInfoFn.self)
            }
            if let sym = dlsym(handle, "MRMediaRemoteSendCommand") {
                sendCmdFn = unsafeBitCast(sym, to: SendCmdFn.self)
            }
        }
    }

    private struct BrowserSpec {
        let bundleID: String
        let appName: String
        let isSafari: Bool
    }

    private let supportedBrowsers: [BrowserSpec] = [
        BrowserSpec(bundleID: "com.google.Chrome", appName: "Google Chrome", isSafari: false),
        BrowserSpec(bundleID: "com.apple.Safari", appName: "Safari", isSafari: true),
        BrowserSpec(bundleID: "company.thebrowser.Browser", appName: "Arc", isSafari: false),
        BrowserSpec(bundleID: "com.brave.Browser", appName: "Brave Browser", isSafari: false),
        BrowserSpec(bundleID: "com.microsoft.edgemac", appName: "Microsoft Edge", isSafari: false),
        BrowserSpec(bundleID: "com.vivaldi.Vivaldi", appName: "Vivaldi", isSafari: false),
        BrowserSpec(bundleID: "com.operasoftware.Opera", appName: "Opera", isSafari: false),
        BrowserSpec(bundleID: "com.google.Chrome.canary", appName: "Google Chrome Canary", isSafari: false)
    ]

    func fetchNowPlaying(completion: @escaping (NowPlayingInfo) -> Void) {
        if let getInfo = getInfoFn {
            // Callback gelmezse (macOS 15.4+ kısıtı) 1,5 sn sonra yedek akış devreye girer; tek sefer çalışır
            let lock = NSLock()
            var done = false
            let claim: () -> Bool = {
                lock.lock(); defer { lock.unlock() }
                if done { return false }
                done = true
                return true
            }
            mediaQueue.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard claim() else { return }
                self?.fetchUniversalFallback(completion: completion)
            }
            let block: NowPlayingBlock = { cfDict in
                guard claim() else { return }
                let dict = (cfDict as NSDictionary?) as? [String: Any] ?? [:]
                let title = (dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? ""
                let artist = (dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
                let album = (dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? ""
                let rate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double) ?? 0.0
                var img: NSImage? = nil
                if let artData = dict["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data {
                    img = NSImage(data: artData)
                }
                if !title.isEmpty {
                    let inferredBundleID = self.inferActiveMediaBundleID()
                    let inferredApp = self.appNameForBundleID(inferredBundleID)
                        ?? DisplayAutomationManager.shared.lang.t("Medya", "Media")
                    let info = NowPlayingInfo(
                        title: title,
                        artist: artist,
                        album: album,
                        appName: inferredApp,
                        bundleID: inferredBundleID,
                        mediaURL: "",
                        isPlaying: rate > 0.01,
                        artwork: img
                    )
                    DispatchQueue.main.async { completion(info) }
                    return
                }
                self.fetchUniversalFallback(completion: completion)
            }
            getInfo(mediaQueue, block)
        } else {
            mediaQueue.async {
                self.fetchUniversalFallback(completion: completion)
            }
        }
    }

    private func fetchUniversalFallback(completion: @escaping (NowPlayingInfo) -> Void) {
        let runningApps = NSWorkspace.shared.runningApplications
        let runningIDs = Set(runningApps.compactMap { $0.bundleIdentifier })
        let audioActive = isSystemAudioRunning()

        // 1) Aktif çalan Spotify veya Apple Music öncelikli
        var pausedNative: NowPlayingInfo? = nil
        if runningIDs.contains("com.spotify.client"), let sp = querySpotify() {
            if sp.isPlaying {
                DispatchQueue.main.async { completion(sp) }
                return
            }
            pausedNative = sp
        }
        if runningIDs.contains("com.apple.Music"), let am = queryAppleMusic() {
            if am.isPlaying {
                DispatchQueue.main.async { completion(am) }
                return
            }
            if pausedNative == nil { pausedNative = am }
        }

        // 2) Tarayıcılarda YouTube, Facebook, Twitch, Netflix, Instagram, X, Vimeo, SoundCloud vb.
        if let browserMedia = queryRunningBrowsers(runningIDs: runningIDs, audioActive: audioActive) {
            DispatchQueue.main.async { completion(browserMedia) }
            return
        }

        // 3) Duraklatılmış Spotify/Apple Music varsa onu göster
        if let paused = pausedNative {
            DispatchQueue.main.async { completion(paused) }
            return
        }

        DispatchQueue.main.async { completion(NowPlayingInfo()) }
    }

    private func querySpotify() -> NowPlayingInfo? {
        let script = """
        tell application "Spotify"
            if player state is playing or player state is paused then
                return (player state as string) & "|||" & (name of current track) & "|||" & (artist of current track) & "|||" & (album of current track) & "|||" & (artwork url of current track)
            end if
        end tell
        """
        guard let str = runAppleScript(script) else { return nil }
        let parts = str.components(separatedBy: "|||")
        guard parts.count >= 3, !parts[1].isEmpty else { return nil }
        return NowPlayingInfo(
            title: parts[1],
            artist: parts[2],
            album: parts.count > 3 ? parts[3] : "",
            appName: "Spotify",
            bundleID: "com.spotify.client",
            mediaURL: parts.count > 4 ? parts[4] : "",
            isPlaying: parts[0].lowercased().contains("playing"),
            artwork: nil
        )
    }

    private func queryAppleMusic() -> NowPlayingInfo? {
        let script = """
        tell application "Music"
            if player state is playing or player state is paused then
                return (player state as string) & "|||" & (name of current track) & "|||" & (artist of current track) & "|||" & (album of current track)
            end if
        end tell
        """
        guard let str = runAppleScript(script) else { return nil }
        let parts = str.components(separatedBy: "|||")
        guard parts.count >= 3, !parts[1].isEmpty else { return nil }
        return NowPlayingInfo(
            title: parts[1],
            artist: parts[2],
            album: parts.count > 3 ? parts[3] : "",
            appName: "Apple Music",
            bundleID: "com.apple.Music",
            mediaURL: "",
            isPlaying: parts[0].lowercased().contains("playing"),
            artwork: nil
        )
    }

    private func queryRunningBrowsers(runningIDs: Set<String>, audioActive: Bool) -> NowPlayingInfo? {
        let frontBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let ordered = supportedBrowsers
            .filter { runningIDs.contains($0.bundleID) }
            .sorted { ($0.bundleID == frontBundleID ? 0 : 1) < ($1.bundleID == frontBundleID ? 0 : 1) }

        for browser in ordered {
            let script: String
            if browser.isSafari {
                script = """
                tell application "Safari"
                    if (count of windows) is 0 then return ""
                    set output to ""
                    try
                        set curTab to current tab of front window
                        set output to (name of curTab) & "|||" & (URL of curTab)
                    end try
                    set wLimit to count of windows
                    if wLimit > 3 then set wLimit to 3
                    repeat with wi from 1 to wLimit
                        try
                            set tList to tabs of window wi
                            repeat with t in tList
                                set u to URL of t
                                set n to name of t
                                if u is not missing value then
                                    set output to output & "\n" & n & "|||" & u
                                end if
                            end repeat
                        end try
                    end repeat
                    return output
                end tell
                """
            } else {
                script = """
                tell application "\(browser.appName)"
                    if (count of windows) is 0 then return ""
                    set output to ""
                    try
                        set curTab to active tab of front window
                        set output to (title of curTab) & "|||" & (URL of curTab)
                    end try
                    set wLimit to count of windows
                    if wLimit > 3 then set wLimit to 3
                    repeat with wi from 1 to wLimit
                        try
                            set tList to tabs of window wi
                            repeat with t in tList
                                set u to URL of t
                                set n to title of t
                                if u is not missing value then
                                    set output to output & "\n" & n & "|||" & u
                                end if
                            end repeat
                        end try
                    end repeat
                    return output
                end tell
                """
            }

            guard let raw = runAppleScript(script), !raw.isEmpty else { continue }
            let lines = raw.components(separatedBy: .newlines).filter { !$0.isEmpty }
            for line in lines {
                let parts = line.components(separatedBy: "|||")
                guard parts.count >= 2 else { continue }
                let rawTitle = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let urlStr = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if let info = buildBrowserMediaInfo(
                    rawTitle: rawTitle,
                    urlStr: urlStr,
                    browserName: browser.appName,
                    bundleID: browser.bundleID,
                    audioActive: audioActive
                ) {
                    return info
                }
            }
        }
        return nil
    }

    private func buildBrowserMediaInfo(
        rawTitle: String,
        urlStr: String,
        browserName: String,
        bundleID: String,
        audioActive: Bool
    ) -> NowPlayingInfo? {
        let lowerURL = urlStr.lowercased()
        guard let platform = detectMediaPlatform(urlLower: lowerURL, title: rawTitle) else {
            return nil
        }

        let cleanedTitle = cleanMediaTitle(rawTitle)
        guard !cleanedTitle.isEmpty else { return nil }

        return NowPlayingInfo(
            title: cleanedTitle,
            artist: "\(platform) · \(browserName)",
            album: platform,
            appName: browserName,
            bundleID: bundleID,
            mediaURL: urlStr,
            isPlaying: audioActive,
            artwork: nil
        )
    }

    private func detectMediaPlatform(urlLower: String, title: String) -> String? {
        if urlLower.contains("music.youtube.com") { return "YouTube Music" }
        if urlLower.contains("youtube.com/watch") || urlLower.contains("youtube.com/shorts") ||
           urlLower.contains("youtube.com/live") || urlLower.contains("youtu.be/") {
            return "YouTube"
        }
        if urlLower.contains("facebook.com/watch") || urlLower.contains("facebook.com/reel") ||
           urlLower.contains("facebook.com/share/v") || urlLower.contains("facebook.com/share/r") ||
           urlLower.contains("fb.watch") || (urlLower.contains("facebook.com") && urlLower.contains("videos")) {
            return "Facebook"
        }
        if urlLower.contains("instagram.com/reel") || urlLower.contains("instagram.com/p/") { return "Instagram" }
        if urlLower.contains("twitch.tv/") && !urlLower.hasSuffix("twitch.tv/") { return "Twitch" }
        if urlLower.contains("kick.com/") && !urlLower.hasSuffix("kick.com/") { return "Kick" }
        if urlLower.contains("netflix.com/watch") { return "Netflix" }
        if urlLower.contains("vimeo.com/") { return "Vimeo" }
        if urlLower.contains("soundcloud.com/") { return "SoundCloud" }
        if urlLower.contains("open.spotify.com/") { return "Spotify Web" }
        if urlLower.contains("music.apple.com/") { return "Apple Music Web" }
        if urlLower.contains("tiktok.com/") && urlLower.contains("video") { return "TikTok" }
        if urlLower.contains("dailymotion.com/video") { return "Dailymotion" }
        if urlLower.contains("primevideo.com/detail") || urlLower.contains("disneyplus.com/video") ||
           urlLower.contains("blutv.com") || urlLower.contains("exxen.com") || urlLower.contains("gain.tv") {
            return "Video"
        }
        if (urlLower.contains("x.com/") || urlLower.contains("twitter.com/")) && urlLower.contains("status") {
            return "X"
        }
        if urlLower.contains("facebook.com") && title.lowercased().contains("watch") {
            return "Facebook"
        }
        return nil
    }

    private func cleanMediaTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let regex = try? NSRegularExpression(pattern: "^\\(\\d+\\+?\\)\\s*", options: []) {
            let range = NSRange(s.startIndex..<s.endIndex, in: s)
            s = regex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: "")
        }
        let suffixes = [
            " - YouTube Music", " - YouTube", " | Facebook", " - Facebook",
            " - Twitch", " | Netflix", " - Netflix", " on Vimeo", " - Vimeo",
            " | SoundCloud", " - SoundCloud", " - Google Chrome", " — Mozilla Firefox"
        ]
        for suf in suffixes {
            if s.hasSuffix(suf) {
                s = String(s.dropLast(suf.count))
            }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isSystemAudioRunning() -> Bool {
        var deviceID = AudioDeviceID(0)
        var propSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &propSize,
            &deviceID
        )
        guard status == noErr, deviceID != 0 else { return false }

        var isRunning: UInt32 = 0
        var runSize = UInt32(MemoryLayout<UInt32>.size)
        var runAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let runStatus = AudioObjectGetPropertyData(deviceID, &runAddr, 0, nil, &runSize, &isRunning)
        return runStatus == noErr && isRunning != 0
    }

    /// Madde 14: AppleScript sorgularını ana iş parçacığını (main thread) ASLA kilitlemeden arka planda osascript ile yürütür.
    private func runOsascript(_ source: String, timeout: TimeInterval = 2.0) -> (ok: Bool, output: String?) {
        let guardedSrc = "with timeout of 2 seconds\n\(source)\nend timeout"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", guardedSrc]
        let outPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = FileHandle.nullDevice

        let sema = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in sema.signal() }
        do {
            try task.run()
        } catch {
            return (false, nil)
        }
        if sema.wait(timeout: .now() + timeout) == .timedOut {
            if task.isRunning { task.terminate() }
            return (false, nil)
        }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        guard task.terminationStatus == 0 else { return (false, nil) }
        let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (true, str)
    }

    private func runAppleScript(_ source: String) -> String? {
        let res = runOsascript(source)
        return res.ok ? res.output : nil
    }

    private func executeAppleScript(_ source: String) -> Bool {
        return runOsascript(source).ok
    }

    /// Madde 4: Apple Music'ten aktif parçanın gömülü kapak görselini geçici dosyaya aktarıp NSImage olarak okur (arka planda).
    func fetchAppleMusicArtwork() -> NSImage? {
        let tmpPath = NSTemporaryDirectory() + "nd_am_art_\(ProcessInfo.processInfo.processIdentifier).dat"
        let script = """
        tell application "Music"
            if player state is playing or player state is paused then
                if (count of artworks of current track) > 0 then
                    set artData to raw data of artwork 1 of current track
                    set fRef to open for access POSIX file "\(tmpPath)" with write permission
                    set eof fRef to 0
                    write artData to fRef
                    close access fRef
                    return "OK"
                end if
            end if
        end tell
        """
        defer { try? FileManager.default.removeItem(atPath: tmpPath) }
        guard runAppleScript(script) == "OK",
              let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
              let img = NSImage(data: data),
              img.size.width > 16 else {
            return nil
        }
        return img
    }

    private func inferActiveMediaBundleID() -> String {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        if runningIDs.contains("com.spotify.client") {
            if let st = runAppleScript("tell application \"Spotify\" to return player state as string"),
               st.lowercased().contains("playing") {
                return "com.spotify.client"
            }
        }
        if runningIDs.contains("com.apple.Music") {
            if let st = runAppleScript("tell application \"Music\" to return player state as string"),
               st.lowercased().contains("playing") {
                return "com.apple.Music"
            }
        }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        if supportedBrowsers.contains(where: { $0.bundleID == front }) {
            return front
        }
        return ""
    }

    private func appNameForBundleID(_ bundleID: String) -> String? {
        if bundleID == "com.spotify.client" { return "Spotify" }
        if bundleID == "com.apple.Music" { return "Apple Music" }
        return supportedBrowsers.first(where: { $0.bundleID == bundleID })?.appName
    }

    private func canSendMediaCommand() -> Bool {
        commandLock.lock()
        defer { commandLock.unlock() }
        let now = Date()
        guard now.timeIntervalSince(lastMediaCommandAt) >= 0.15 else { return false }
        lastMediaCommandAt = now
        return true
    }

    /// Madde 11: Multi-fallback karar sırasını test edilebilir saf fonksiyon olarak tanımlar.
    enum MediaDispatchStep: Equatable {
        case appleScript(app: String, command: String)
        case mediaRemote(commandID: UInt32)
        case hidMediaKey(keyCode: Int32)
    }

    static func buildCommandFallbackChain(
        bundleID: String,
        spotifyCmd: String,
        musicCmd: String,
        mediaRemoteCmd: UInt32,
        hidKeyCode: Int32
    ) -> [MediaDispatchStep] {
        var steps: [MediaDispatchStep] = []
        if bundleID == "com.spotify.client" {
            steps.append(.appleScript(app: "Spotify", command: spotifyCmd))
        } else if bundleID == "com.apple.Music" {
            steps.append(.appleScript(app: "Music", command: musicCmd))
        }
        // MediaRemote (kMRNextTrack=4, kMRPreviousTrack=5, kMRTogglePlayPause=2) arka plandaki
        // Chromium/Safari MediaSession ve native oynatıcılara izin gerekmeden doğrudan ulaşır.
        steps.append(.mediaRemote(commandID: mediaRemoteCmd))
        // Son çare: sistem HID medya tuşu (çift tetikleme olmaması için yalnızca öncekiler başarısızsa çalışır)
        steps.append(.hidMediaKey(keyCode: hidKeyCode))
        return steps
    }

    private func postSystemMediaKey(_ keyCode: Int32) {
        // NX_KEYTYPE_PLAY = 16, NX_KEYTYPE_NEXT = 17, NX_KEYTYPE_PREVIOUS = 18
        let keyDownData1 = Int((keyCode << 16) | (0x0A << 8))
        let keyUpData1 = Int((keyCode << 16) | (0x0B << 8))

        DispatchQueue.main.async {
            if let down = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: 0xA00),
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: keyDownData1,
                data2: -1
            )?.cgEvent {
                down.post(tap: .cgSessionEventTap)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
                if let up = NSEvent.otherEvent(
                    with: .systemDefined,
                    location: .zero,
                    modifierFlags: NSEvent.ModifierFlags(rawValue: 0xB00),
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: 0,
                    context: nil,
                    subtype: 8,
                    data1: keyUpData1,
                    data2: -1
                )?.cgEvent {
                    up.post(tap: .cgSessionEventTap)
                }
            }
        }
    }

    private func sendMediaCommand(
        bundleID: String,
        spotifyCmd: String,
        musicCmd: String,
        mediaRemoteCmd: UInt32,
        hidKeyCode: Int32
    ) {
        guard canSendMediaCommand() else { return }
        mediaQueue.async {
            let effectiveBundle = bundleID.isEmpty ? self.inferActiveMediaBundleID() : bundleID
            let chain = Self.buildCommandFallbackChain(
                bundleID: effectiveBundle,
                spotifyCmd: spotifyCmd,
                musicCmd: musicCmd,
                mediaRemoteCmd: mediaRemoteCmd,
                hidKeyCode: hidKeyCode
            )
            for step in chain {
                switch step {
                case .appleScript(let app, let cmd):
                    if self.executeAppleScript("tell application \"\(app)\" to \(cmd)") {
                        return
                    }
                case .mediaRemote(let cmdID):
                    if let sendCmd = self.sendCmdFn, sendCmd(cmdID, nil) {
                        return
                    }
                case .hidMediaKey(let code):
                    self.postSystemMediaKey(code)
                    return
                }
            }
        }
    }

    func togglePlayPause(currentBundleID: String = "") {
        sendMediaCommand(
            bundleID: currentBundleID,
            spotifyCmd: "playpause",
            musicCmd: "playpause",
            mediaRemoteCmd: Self.kMRTogglePlayPause,
            hidKeyCode: 16     // NX_KEYTYPE_PLAY
        )
    }

    func nextTrack(currentBundleID: String = "") {
        sendMediaCommand(
            bundleID: currentBundleID,
            spotifyCmd: "next track",
            musicCmd: "next track",
            mediaRemoteCmd: Self.kMRNextTrack,
            hidKeyCode: 17     // NX_KEYTYPE_NEXT
        )
    }

    func previousTrack(currentBundleID: String = "") {
        sendMediaCommand(
            bundleID: currentBundleID,
            spotifyCmd: "previous track",
            musicCmd: "previous track",
            mediaRemoteCmd: Self.kMRPreviousTrack,
            hidKeyCode: 18     // NX_KEYTYPE_PREVIOUS
        )
    }

    func openSourceOrMusicApp(bundleID: String = "") {
        if !bundleID.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if let spotify = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
            NSWorkspace.shared.openApplication(at: spotify, configuration: NSWorkspace.OpenConfiguration())
        } else if let music = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            NSWorkspace.shared.openApplication(at: music, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

// MARK: - Universal Media Artwork & Video Thumbnail Resolver

final class MediaArtworkResolver {
    static let shared = MediaArtworkResolver()

    private var cache: [String: NSImage] = [:]
    private var inFlight: Set<String> = []
    private var failedAt: [String: Date] = [:]
    private let lock = NSLock()
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 4.0
        cfg.timeoutIntervalForResource = 6.0
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        ]
        return URLSession(configuration: cfg)
    }()

    func cacheKey(for info: NowPlayingInfo) -> String {
        if !info.mediaURL.isEmpty { return info.mediaURL }
        return "\(info.bundleID)|\(info.artist)|\(info.title)"
    }

    func cachedImage(for info: NowPlayingInfo) -> NSImage? {
        let key = cacheKey(for: info)
        lock.lock()
        defer { lock.unlock() }
        return cache[key]
    }

    func resolveArtwork(for info: NowPlayingInfo, completion: @escaping (String, NSImage) -> Void) {
        guard info.hasTrack else { return }
        let key = cacheKey(for: info)

        lock.lock()
        if let existing = cache[key] {
            lock.unlock()
            DispatchQueue.main.async { completion(key, existing) }
            return
        }
        if inFlight.contains(key) {
            lock.unlock()
            return
        }
        if let lastFail = failedAt[key], Date().timeIntervalSince(lastFail) < 45 {
            lock.unlock()
            return
        }
        inFlight.insert(key)
        lock.unlock()

        let finish: (NSImage?) -> Void = { [weak self] img in
            guard let self = self else { return }
            self.lock.lock()
            self.inFlight.remove(key)
            if let img = img {
                if self.cache.count > 40 { self.cache.removeAll() }
                self.cache[key] = img
                self.failedAt.removeValue(forKey: key)
            } else {
                self.failedAt[key] = Date()
            }
            self.lock.unlock()
            if let img = img {
                DispatchQueue.main.async { completion(key, img) }
            }
        }

        // 1) Doğrudan resim URL'si veya YouTube video ID -> i.ytimg.com/vi/<id>/hqdefault.jpg (Madde 4)
        if let ytID = NowPlayingInfo.extractYouTubeVideoID(from: info.mediaURL),
           let hqURL = URL(string: "https://i.ytimg.com/vi/\(ytID)/hqdefault.jpg") {
            downloadImage(from: hqURL) { [weak self] img in
                if let img = img {
                    finish(img)
                } else if let mqURL = URL(string: "https://i.ytimg.com/vi/\(ytID)/mqdefault.jpg") {
                    self?.downloadImage(from: mqURL, completion: finish)
                } else {
                    finish(nil)
                }
            }
            return
        }

        if let directURL = info.thumbnailURL {
            downloadImage(from: directURL, completion: finish)
            return
        }

        // 2) Apple Music gömülü kapak görseli (AppleScript raw data) -> yoksa iTunes Search fallback
        if info.bundleID == "com.apple.Music" {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                if let amImg = MediaControllerBridge.shared.fetchAppleMusicArtwork() {
                    finish(amImg)
                    return
                }
                let query = [info.artist, info.title].filter { !$0.isEmpty }.joined(separator: " ")
                if !query.isEmpty {
                    self?.resolveViaITunes(query: query, completion: finish)
                } else {
                    finish(nil)
                }
            }
            return
        }

        // 3) Tarayıcı medyası (Vimeo, SoundCloud, TikTok, Twitch, Facebook vb.)
        if !info.mediaURL.isEmpty, info.mediaURL.hasPrefix("http") {
            resolveViaNoEmbed(pageURL: info.mediaURL) { [weak self] img in
                if let img = img {
                    finish(img)
                } else {
                    self?.resolveViaOpenGraph(pageURL: info.mediaURL, completion: finish)
                }
            }
            return
        }

        // 4) Diğer yerel müzik uygulamaları: iTunes Search kapak görseli
        let query = [info.artist, info.title].filter { !$0.isEmpty }.joined(separator: " ")
        guard !query.isEmpty else { finish(nil); return }
        resolveViaITunes(query: query, completion: finish)
    }

    private func resolveViaNoEmbed(pageURL: String, completion: @escaping (NSImage?) -> Void) {
        var comps = URLComponents(string: "https://noembed.com/embed")
        comps?.queryItems = [URLQueryItem(name: "url", value: pageURL)]
        guard let url = comps?.url else { completion(nil); return }
        session.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let thumbStr = json["thumbnail_url"] as? String,
                  let thumbURL = URL(string: thumbStr) else {
                completion(nil)
                return
            }
            self?.downloadImage(from: thumbURL, completion: completion)
        }.resume()
    }

    private func resolveViaOpenGraph(pageURL: String, completion: @escaping (NSImage?) -> Void) {
        guard let url = URL(string: pageURL) else { completion(nil); return }
        var req = URLRequest(url: url)
        req.setValue("bytes=0-49152", forHTTPHeaderField: "Range")
        session.dataTask(with: req) { [weak self] data, _, _ in
            guard let data = data, let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                completion(nil)
                return
            }
            let patterns = [
                "property=[\"']og:image[\"'][^>]*content=[\"']([^\"']+)[\"']",
                "content=[\"']([^\"']+)[\"'][^>]*property=[\"']og:image[\"']",
                "name=[\"']twitter:image[\"'][^>]*content=[\"']([^\"']+)[\"']"
            ]
            for pat in patterns {
                if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
                   let match = regex.firstMatch(in: html, options: [], range: NSRange(html.startIndex..<html.endIndex, in: html)),
                   match.numberOfRanges > 1,
                   let range = Range(match.range(at: 1), in: html) {
                    let raw = String(html[range]).replacingOccurrences(of: "&amp;", with: "&")
                    if let imgURL = URL(string: raw), raw.hasPrefix("http") {
                        self?.downloadImage(from: imgURL, completion: completion)
                        return
                    }
                }
            }
            completion(nil)
        }.resume()
    }

    private func resolveViaITunes(query: String, completion: @escaping (NSImage?) -> Void) {
        var comps = URLComponents(string: "https://itunes.apple.com/search")
        comps?.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1")
        ]
        guard let url = comps?.url else { completion(nil); return }
        session.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let first = results.first,
                  let artStr = (first["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "300x300bb"),
                  let artURL = URL(string: artStr) else {
                completion(nil)
                return
            }
            self?.downloadImage(from: artURL, completion: completion)
        }.resume()
    }

    private func downloadImage(from url: URL, completion: @escaping (NSImage?) -> Void) {
        session.dataTask(with: url) { data, _, _ in
            guard let data = data, let img = NSImage(data: data), img.size.width > 16 else {
                completion(nil)
                return
            }
            completion(img)
        }.resume()
    }
}

// MARK: - Notch Hub State

final class NotchHubState: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isPinned: Bool = false
    @Published var isHoveringTrigger: Bool = false
    @Published var selectedTab: NotchTab = .media
    @Published var shelfItems: [ShelfFileItem] = []
    @Published var isDropTargeted: Bool = false
    @Published var customXOffset: CGFloat = 0
    @Published var activeScreenHasHardwareNotch: Bool = false
    @Published var hardwareNotchWidth: CGFloat = 186
    @Published var hardwareNotchHeight: CGFloat = 32

    // Inline Notch HUD state
    @Published var hudVisible: Bool = false
    @Published var hudKind: OSDKind = .volume
    @Published var hudTitle: String = ""
    @Published var hudSubtitle: String = ""
    @Published var hudValue: Double = 0.5
    @Published var hudMuted: Bool = false

    // Media / Playlist state
    @Published var nowPlaying: NowPlayingInfo = NowPlayingInfo()

    // Calendar state
    @Published var calendarAuthorized: Bool = false
    @Published var calendarEvents: [CalendarEventItem] = []
    @Published var calendarStatusMessage: String = ""
    @Published var calendarScope: NotchCalendarScope = .weekly
    @Published var selectedCalendarDate: Date = Date()

    // Studio Tools
    @Published var pomodoroRunning: Bool = false
    @Published var pomodoroIsBreak: Bool = false
    @Published var pomodoroSecondsLeft: Int = 25 * 60
    @Published var lastPickedHex: String? = nil
    @Published var copiedHexFeedback: Bool = false
    private var copiedHexWorkItem: DispatchWorkItem?
    @Published var batteryPercent: Int? = nil
    @Published var isCharging: Bool = false
    @Published var clockText: String = ""
    @Published var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @Published var lowBatteryWarningActive: Bool = false
    @Published var renderStatus: RenderActivityStatus = .idle

    private let eventStore = EKEventStore()
    private var timer: Timer?
    private var tickCount: Int = 0
    private var didAlertLowBattery: Bool = false
    private var lastAlertedThermal: ProcessInfo.ThermalState = .nominal
    private var renderQueue = DispatchQueue(label: "com.notchdisplay.render.monitor", qos: .utility)
    private var batteryQueue = DispatchQueue(label: "com.notchdisplay.battery.monitor", qos: .utility)
    private var calendarQueue = DispatchQueue(label: "com.notchdisplay.calendar.fetch", qos: .utility)
    private var isRenderCheckInFlight: Bool = false
    private var isBatteryCheckInFlight: Bool = false
    private var activeRenderStart: Date? = nil
    private var activeRenderApp: String = ""
    private var renderIdleStreak: Int = 0

    init() {
        refreshClockOnly()
        refreshBatteryAsync()
        refreshThermalState(notify: false)
        checkCalendarAuthAndFetch()
        refreshMedia()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleThermalStateDidChange),
            name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil
        )
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    private func tick() {
        tickCount += 1
        refreshClockOnly()
        // Madde 14: IOKit pil okuması her saniye main thread yerine 10 sn'de bir arka plan kuyruğunda yapılır
        if tickCount % 10 == 0 {
            refreshBatteryAsync()
        }
        // H4: Çentik kapalıyken medya taraması (AppleScript / tarayıcı sekmeleri) hiç yapılmaz
        if tickCount % 3 == 0 && DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled {
            refreshMedia()
        }
        if tickCount % 5 == 0 {
            refreshThermalState(notify: true)
            refreshRenderStatus()
        }
        if tickCount % 60 == 0 && calendarAuthorized {
            fetchUpcomingEvents()
        }
        if pomodoroRunning {
            if pomodoroSecondsLeft > 0 {
                pomodoroSecondsLeft -= 1
            } else {
                pomodoroRunning = false
                pomodoroIsBreak.toggle()
                pomodoroSecondsLeft = pomodoroIsBreak ? 5 * 60 : 25 * 60
                let lang = DisplayAutomationManager.shared.lang
                NotchHubController.shared.showInlineHUD(
                    kind: .eyeRest,
                    title: pomodoroIsBreak ? lang.t("Mola Zamanı (5 dk)", "Break Time (5 min)") : lang.t("Odak Başlıyor (25 dk)", "Focus Starting (25 min)"),
                    subtitle: lang.t("Gözlerini 20 saniye uzağa odakla", "Focus your eyes far away for 20 sec"),
                    value: 1.0,
                    isMuted: false,
                    duration: 4.5
                )
            }
        }
    }

    private var optimisticPlayingLockUntil: Date = .distantPast
    private var optimisticPlayingValue: Bool = false

    func performPlayPause() {
        let nextState = !nowPlaying.isPlaying
        nowPlaying.isPlaying = nextState
        optimisticPlayingValue = nextState
        optimisticPlayingLockUntil = Date().addingTimeInterval(2.4)
        MediaControllerBridge.shared.togglePlayPause(currentBundleID: nowPlaying.bundleID)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.refreshMedia()
        }
    }

    func refreshMedia() {
        MediaControllerBridge.shared.fetchNowPlaying { [weak self] rawInfo in
            guard let self = self else { return }
            var info = rawInfo
            if Date() < self.optimisticPlayingLockUntil && info.title == self.nowPlaying.title && info.mediaURL == self.nowPlaying.mediaURL {
                info.isPlaying = self.optimisticPlayingValue
            }
            if info.hasTrack && info.artwork == nil {
                if let cached = MediaArtworkResolver.shared.cachedImage(for: info) {
                    info.artwork = cached
                } else if info.title == self.nowPlaying.title && info.mediaURL == self.nowPlaying.mediaURL {
                    info.artwork = self.nowPlaying.artwork
                }
            }
            if self.nowPlaying != info {
                self.nowPlaying = info
            }
            if info.hasTrack && info.artwork == nil {
                MediaArtworkResolver.shared.resolveArtwork(for: info) { [weak self] resolvedKey, image in
                    guard let self = self, self.nowPlaying.hasTrack else { return }
                    if MediaArtworkResolver.shared.cacheKey(for: self.nowPlaying) == resolvedKey {
                        var updated = self.nowPlaying
                        updated.artwork = image
                        self.nowPlaying = updated
                    }
                }
            }
        }
    }

    func applyArtwork(_ image: NSImage, forURL urlString: String) {
        guard nowPlaying.hasTrack else { return }
        if nowPlaying.mediaURL == urlString || nowPlaying.mediaURL.contains("youtu") {
            var updated = nowPlaying
            updated.artwork = image
            nowPlaying = updated
        }
    }

    func checkCalendarAuthAndFetch() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(macOS 14.0, *) {
            calendarAuthorized = (status == .fullAccess)
        } else {
            calendarAuthorized = (status == .authorized)
        }
        if calendarAuthorized {
            calendarStatusMessage = ""
            eventStore.reset()
            fetchUpcomingEvents()
        } else if status == .denied || status == .restricted {
            calendarStatusMessage = DisplayAutomationManager.shared.lang.t(
                "İzin kapalı: Sistem Ayarları → Gizlilik ve Güvenlik → Takvimler'den açıp Yenile'ye bas.",
                "Permission off: Enable in System Settings → Privacy & Security → Calendars, then click Refresh."
            )
        }
    }

    func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func requestCalendarAccess() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .denied || status == .restricted {
            calendarStatusMessage = DisplayAutomationManager.shared.lang.t(
                "İzin daha önce reddedilmiş. Açılan Sistem Ayarları'ndan NotchDisplay'e Tam Erişim ver.",
                "Permission was previously denied. Grant Full Access to NotchDisplay in System Settings."
            )
            openCalendarPrivacySettings()
            return
        }

        // Menü çubuğu uygulaması (nonactivatingPanel) izin penceresini öne getirebilsin
        NSApp.activate(ignoringOtherApps: true)

        if #available(macOS 14.0, *) {
            eventStore.requestFullAccessToEvents { [weak self] granted, err in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.calendarAuthorized = granted
                    if granted {
                        self.calendarStatusMessage = ""
                        self.eventStore.reset()
                        self.fetchUpcomingEvents()
                    } else {
                        self.calendarStatusMessage = err?.localizedDescription ?? DisplayAutomationManager.shared.lang.t(
                            "İzin penceresi onaylanmadı. 'Ayarları Aç' ile Takvimler iznini aktif et.",
                            "Permission was not granted. Use 'Open Settings' to enable Calendars access."
                        )
                    }
                }
            }
        } else {
            eventStore.requestAccess(to: .event) { [weak self] granted, err in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.calendarAuthorized = granted
                    if granted {
                        self.calendarStatusMessage = ""
                        self.eventStore.reset()
                        self.fetchUpcomingEvents()
                    } else {
                        self.calendarStatusMessage = err?.localizedDescription ?? DisplayAutomationManager.shared.lang.t(
                            "İzin onaylanmadı. 'Ayarları Aç' ile Takvimler iznini aktif et.",
                            "Permission was not granted. Use 'Open Settings' to enable Calendars access."
                        )
                    }
                }
            }
        }
    }

    private var mondayCalendar: Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal
    }

    func fetchUpcomingEvents() {
        let anchor = selectedCalendarDate
        let lang = DisplayAutomationManager.shared.lang
        calendarQueue.async { [weak self] in
            guard let self = self else { return }
            let cal = self.mondayCalendar
            guard let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: anchor)),
                  let nextMonthStart = cal.date(byAdding: .month, value: 1, to: monthStart),
                  let rangeStart = cal.date(byAdding: .day, value: -7, to: monthStart),
                  let rangeEnd = cal.date(byAdding: .day, value: 7, to: nextMonthStart) else { return }

            let predicate = self.eventStore.predicateForEvents(withStart: rangeStart, end: rangeEnd, calendars: nil)
            let rawEvents = self.eventStore.events(matching: predicate)
                .sorted { $0.startDate < $1.startDate }

            let mapped = rawEvents.map { ev in
                CalendarEventItem(
                    id: (ev.eventIdentifier ?? UUID().uuidString) + "_\(Int(ev.startDate.timeIntervalSince1970))",
                    title: ev.title ?? lang.t("Etkinlik", "Event"),
                    startDate: ev.startDate,
                    endDate: ev.endDate,
                    isAllDay: ev.isAllDay,
                    calendarColor: ev.calendar?.color ?? .systemCyan,
                    meetingURL: ev.url
                )
            }
            DispatchQueue.main.async {
                self.calendarEvents = mapped
            }
        }
    }

    func events(on date: Date) -> [CalendarEventItem] {
        let cal = mondayCalendar
        let dayStart = cal.startOfDay(for: date)
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        return calendarEvents.filter { ev in
            ev.startDate < dayEnd && ev.endDate > dayStart
        }
    }

    func hasEvents(on date: Date) -> Bool {
        !events(on: date).isEmpty
    }

    func shiftCalendarPeriod(by delta: Int) {
        let cal = mondayCalendar
        let nextDate: Date?
        switch calendarScope {
        case .daily:
            nextDate = cal.date(byAdding: .day, value: delta, to: selectedCalendarDate)
        case .weekly:
            nextDate = cal.date(byAdding: .day, value: delta * 7, to: selectedCalendarDate)
        case .monthly:
            nextDate = cal.date(byAdding: .month, value: delta, to: selectedCalendarDate)
        }
        if let d = nextDate {
            selectedCalendarDate = d
            if calendarAuthorized { fetchUpcomingEvents() }
        }
    }

    func resetCalendarToToday() {
        selectedCalendarDate = Date()
        if calendarAuthorized { fetchUpcomingEvents() }
    }

    func weekDates() -> [Date] {
        let cal = mondayCalendar
        let startOfDay = cal.startOfDay(for: selectedCalendarDate)
        let weekday = cal.component(.weekday, from: startOfDay)
        let daysFromMonday = (weekday - 2 + 7) % 7
        guard let monday = cal.date(byAdding: .day, value: -daysFromMonday, to: startOfDay) else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    func monthGridDates() -> [Date?] {
        let cal = mondayCalendar
        let comps = cal.dateComponents([.year, .month], from: selectedCalendarDate)
        guard let firstOfMonth = cal.date(from: comps),
              let range = cal.range(of: .day, in: .month, for: firstOfMonth) else { return [] }
        let firstWeekday = cal.component(.weekday, from: firstOfMonth)
        let leadingBlanks = (firstWeekday - 2 + 7) % 7
        var result: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            if let d = cal.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                result.append(d)
            }
        }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    func calendarPeriodTitle(lang: AppLanguage) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: lang.localeIdentifier)
        switch calendarScope {
        case .daily:
            df.dateFormat = "d MMM EEE"
            return df.string(from: selectedCalendarDate)
        case .weekly:
            let days = weekDates()
            guard let first = days.first, let last = days.last else { return "" }
            let d1 = DateFormatter()
            d1.locale = Locale(identifier: lang.localeIdentifier)
            d1.dateFormat = "d MMM"
            return "\(d1.string(from: first)) – \(d1.string(from: last))"
        case .monthly:
            df.dateFormat = "MMMM yyyy"
            return df.string(from: selectedCalendarDate).capitalized(with: df.locale)
        }
    }

    func togglePomodoro() { pomodoroRunning.toggle() }

    func resetPomodoro() {
        pomodoroRunning = false
        pomodoroIsBreak = false
        pomodoroSecondsLeft = 25 * 60
    }

    var pomodoroFormatted: String {
        String(format: "%02d:%02d", pomodoroSecondsLeft / 60, pomodoroSecondsLeft % 60)
    }

    func addShelfURLs(_ urls: [URL]) {
        for url in urls where !shelfItems.contains(where: { $0.url == url }) {
            shelfItems.append(ShelfFileItem(url: url))
        }
    }

    func addShelfFilesViaPicker() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            addShelfURLs(panel.urls)
        }
    }

    func sendAllViaAirDrop() {
        let urls = shelfItems.map { $0.url }
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        if service.canPerform(withItems: urls) {
            service.perform(withItems: urls)
        }
    }

    func removeShelfItem(_ item: ShelfFileItem) {
        shelfItems.removeAll { $0.id == item.id }
    }

    func copyPickedHexToClipboard(_ hex: String) {
        DispatchQueue.main.async { [weak self] in
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.declareTypes([.string], owner: nil)
            pb.setString(hex, forType: .string)
            self?.lastPickedHex = hex
            self?.copiedHexFeedback = true
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
            self?.copiedHexWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.copiedHexFeedback = false
            }
            self?.copiedHexWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
        }
    }

    func pickColorFromScreen() {
        NSColorSampler().show { [weak self] selectedColor in
            guard let color = selectedColor?.usingColorSpace(.sRGB) else { return }
            let hex = String(
                format: "#%02X%02X%02X",
                max(0, min(255, Int(round(color.redComponent * 255)))),
                max(0, min(255, Int(round(color.greenComponent * 255)))),
                max(0, min(255, Int(round(color.blueComponent * 255))))
            )
            self?.copyPickedHexToClipboard(hex)
        }
    }

    // L2: Saat biçimleyici her saniye yeniden oluşturulmaz
    private static let clockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "tr_TR")
        df.dateFormat = "HH:mm"
        return df
    }()

    private func refreshClockOnly() {
        let nextClock = Self.clockFormatter.string(from: Date())
        if nextClock != clockText { clockText = nextClock }
    }

    private func refreshBatteryAsync() {
        guard !isBatteryCheckInFlight else { return }
        isBatteryCheckInFlight = true
        batteryQueue.async { [weak self] in
            var nextPct: Int? = nil
            var nextCharging = false
            if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
               let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
               let first = list.first,
               let desc = IOPSGetPowerSourceDescription(blob, first)?.takeUnretainedValue() as? [String: Any] {
                if let cap = desc[kIOPSCurrentCapacityKey as String] as? Int,
                   let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int, maxCap > 0 {
                    nextPct = Int(round(Double(cap) / Double(maxCap) * 100.0))
                }
                if let state = desc[kIOPSPowerSourceStateKey as String] as? String {
                    nextCharging = (state == kIOPSACPowerValue as String)
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isBatteryCheckInFlight = false
                if self.batteryPercent != nextPct { self.batteryPercent = nextPct }
                if self.isCharging != nextCharging { self.isCharging = nextCharging }
                self.evaluateBatteryAlert()
            }
        }
    }

    var batterySymbolName: String {
        if isCharging { return "battery.100.bolt" }
        guard let pct = batteryPercent else { return "powerplug.fill" }
        if pct >= 80 { return "battery.100" }
        if pct >= 55 { return "battery.75" }
        if pct >= 30 { return "battery.50" }
        if pct >= 15 { return "battery.25" }
        return "battery.0"
    }

    @objc private func handleThermalStateDidChange() {
        DispatchQueue.main.async { [weak self] in
            self?.refreshThermalState(notify: true)
        }
    }

    func thermalStatusText(_ lang: AppLanguage) -> String {
        switch thermalState {
        case .nominal: return lang.t("Normal", "Nominal")
        case .fair: return lang.t("Ilık", "Fair")
        case .serious: return lang.t("Yüksek Sıcaklık", "High Thermal")
        case .critical: return lang.t("Kritik Isınma", "Critical Thermal")
        @unknown default: return lang.t("Normal", "Nominal")
        }
    }

    var isThermalWarningActive: Bool {
        thermalState == .serious || thermalState == .critical
    }

    private func refreshThermalState(notify: Bool) {
        let next = ProcessInfo.processInfo.thermalState
        if next != thermalState {
            thermalState = next
        }
        let cfg = DisplayAutomationManager.shared.config
        guard cfg.batteryThermalAlertsEnabled else {
            lastAlertedThermal = .nominal
            return
        }
        if next == .nominal || next == .fair {
            lastAlertedThermal = .nominal
            return
        }
        if notify && next != lastAlertedThermal {
            lastAlertedThermal = next
            let lang = DisplayAutomationManager.shared.lang
            let isCrit = (next == .critical)
            NotchHubController.shared.showInlineHUD(
                kind: .eyeRest,
                title: isCrit ? lang.t("Kritik Isınma Uyarısı", "Critical Thermal Warning") : lang.t("Yüksek Sıcaklık Uyarısı", "High Temperature Warning"),
                subtitle: isCrit ? lang.t("Sistem performans kısıtlıyor — soğutmayı kontrol et", "System is throttling — check cooling") : lang.t("Yoğun yük altında sıcaklık yükseldi", "Temperature elevated under load"),
                value: isCrit ? 1.0 : 0.78,
                isMuted: false,
                duration: 4.5
            )
            DisplayAutomationManager.shared.appendLog(
                isCrit ? lang.t("Termal uyarı: Kritik ısınma algılandı.", "Thermal alert: Critical thermal state detected.")
                       : lang.t("Termal uyarı: Yüksek sıcaklık algılandı.", "Thermal alert: Serious thermal state detected.")
            )
        }
    }

    private func evaluateBatteryAlert() {
        let cfg = DisplayAutomationManager.shared.config
        guard cfg.batteryThermalAlertsEnabled, let pct = batteryPercent else {
            if lowBatteryWarningActive { lowBatteryWarningActive = false }
            return
        }
        let threshold = max(10, min(35, cfg.lowBatteryThreshold))
        let isLow = !isCharging && pct <= threshold
        if lowBatteryWarningActive != isLow {
            lowBatteryWarningActive = isLow
        }
        if isCharging || pct >= threshold + 5 {
            didAlertLowBattery = false
            return
        }
        if isLow && !didAlertLowBattery {
            didAlertLowBattery = true
            let lang = DisplayAutomationManager.shared.lang
            NotchHubController.shared.showInlineHUD(
                kind: .eyeRest,
                title: lang.t("Düşük Pil: %\(pct)", "Low Battery: \(pct)%"),
                subtitle: lang.t("Kurgu veya render öncesi güç adaptörünü bağlayın", "Connect power before editing or rendering"),
                value: Double(pct) / 100.0,
                isMuted: false,
                duration: 4.5
            )
            DisplayAutomationManager.shared.appendLog(lang.t("Pil uyarısı: Pil %\(pct) seviyesine düştü.", "Battery alert: Battery dropped to \(pct)%."))
        }
    }

    private func refreshRenderStatus() {
        let cfg = DisplayAutomationManager.shared.config
        guard cfg.renderIndicatorEnabled else {
            if renderStatus.isActive { renderStatus = .idle }
            activeRenderStart = nil
            activeRenderApp = ""
            renderIdleStreak = 0
            return
        }
        guard !isRenderCheckInFlight else { return }
        isRenderCheckInFlight = true

        renderQueue.async { [weak self] in
            guard let self = self else { return }
            let detected = self.probeActiveRenderProcess()
            DispatchQueue.main.async {
                self.isRenderCheckInFlight = false
                if let hit = detected {
                    self.renderIdleStreak = 0
                    if self.activeRenderStart == nil || self.activeRenderApp != hit.appName {
                        self.activeRenderStart = Date()
                        self.activeRenderApp = hit.appName
                    }
                    let elapsed = max(0, Int(Date().timeIntervalSince(self.activeRenderStart ?? Date())))
                    self.renderStatus = RenderActivityStatus(
                        isActive: true,
                        appName: hit.appName,
                        progressPercent: hit.progressPercent,
                        cpuPercent: hit.cpuPercent,
                        elapsedSeconds: elapsed
                    )
                } else if self.activeRenderStart != nil {
                    self.renderIdleStreak += 1
                    if self.renderIdleStreak >= 2 {
                        let dur = Int(Date().timeIntervalSince(self.activeRenderStart ?? Date()))
                        let finishedApp = self.activeRenderApp
                        self.activeRenderStart = nil
                        self.activeRenderApp = ""
                        self.renderIdleStreak = 0
                        self.renderStatus = .idle
                        if dur >= 20 {
                            let lang = DisplayAutomationManager.shared.lang
                            NotchHubController.shared.showInlineHUD(
                                kind: .eyeRest,
                                title: lang.t("İşlem Tamamlandı", "Process Finished"),
                                subtitle: lang.t("\(finishedApp) yoğun işlemi tamamlandı", "\(finishedApp) heavy task finished"),
                                value: 1.0,
                                isMuted: false,
                                duration: 4.0
                            )
                            DisplayAutomationManager.shared.appendLog(lang.t("Render göstergesi: \(finishedApp) işlemi tamamlandı.", "Render indicator: \(finishedApp) task completed."))
                        }
                    }
                } else if self.renderStatus.isActive {
                    self.renderStatus = .idle
                }
            }
        }
    }

    private func probeActiveRenderProcess() -> (appName: String, cpuPercent: Double, progressPercent: Int?)? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-axo", "pid=,pcpu=,comm="]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard let output = String(data: data, encoding: .utf8), !output.isEmpty else { return nil }

        struct MatchRule {
            let needle: String
            let label: String
            let minCPU: Double
        }
        let rules: [MatchRule] = [
            MatchRule(needle: "aerender", label: "After Effects Render", minCPU: 8.0),
            MatchRule(needle: "adobe media encoder", label: "Media Encoder", minCPU: 20.0),
            MatchRule(needle: "ffmpeg", label: "FFmpeg", minCPU: 8.0),
            MatchRule(needle: "handbrakecli", label: "HandBrake", minCPU: 8.0),
            MatchRule(needle: "compressor", label: "Compressor", minCPU: 15.0),
            MatchRule(needle: "after effects", label: "After Effects", minCPU: 65.0),
            MatchRule(needle: "premiere pro", label: "Premiere Pro", minCPU: 65.0),
            MatchRule(needle: "davinci resolve", label: "DaVinci Resolve", minCPU: 65.0),
            MatchRule(needle: "/resolve", label: "DaVinci Resolve", minCPU: 65.0),
            MatchRule(needle: "final cut pro", label: "Final Cut Pro", minCPU: 65.0),
            MatchRule(needle: "blender", label: "Blender", minCPU: 65.0)
        ]

        var best: (pid: Int32, label: String, cpu: Double)? = nil
        for rawLine in output.split(separator: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 3,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else { continue }
            let commLower = String(parts[2]).lowercased()
            for rule in rules {
                if commLower.contains(rule.needle) && cpu >= rule.minCPU {
                    if best == nil || cpu > best!.cpu {
                        best = (pid, rule.label, cpu)
                    }
                    break
                }
            }
        }
        guard let winner = best else { return nil }
        let realPct = extractWindowProgressPercent(forPID: winner.pid)
        return (winner.label, winner.cpu, realPct)
    }

    /// Yalnızca ilgili uygulamanın gerçek pencere başlığında açık bir yüzde ("42%") varsa okur; yoksa nil döner.
    private func extractWindowProgressPercent(forPID pid: Int32) -> Int? {
        guard let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        guard let regex = try? NSRegularExpression(pattern: "\\b(100|[1-9]?[0-9])\\s*%", options: []) else {
            return nil
        }
        for info in infoList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? Int32, ownerPID == pid,
                  let title = info[kCGWindowName as String] as? String, !title.isEmpty else { continue }
            let range = NSRange(title.startIndex..<title.endIndex, in: title)
            if let match = regex.firstMatch(in: title, options: [], range: range),
               let numRange = Range(match.range(at: 1), in: title),
               let val = Int(title[numRange]), (0...100).contains(val) {
                return val
            }
        }
        return nil
    }
}

// MARK: - Animated Equalizer & Edge-Fade Marquee Components

struct NotchEqualizerBars: View {
    let isPlaying: Bool
    let primary: Color
    let secondary: Color
    var barCount: Int = 4
    var multicolor: Bool = false
    var maxHeight: CGFloat = 13

    private let spectrumColors: [Color] = [.cyan, .blue, .purple, .pink, .orange]

    var body: some View {
        if isPlaying {
            TimelineView(.periodic(from: .now, by: 0.16)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                HStack(spacing: 2) {
                    ForEach(0..<barCount, id: \.self) { idx in
                        let phase = t * (4.4 + Double(idx) * 1.15) + Double(idx) * 1.3
                        let norm = 0.28 + 0.72 * abs(sin(phase))
                        let h = max(3, maxHeight * CGFloat(norm))
                        Capsule()
                            .fill(
                                multicolor
                                    ? AnyShapeStyle(spectrumColors[idx % spectrumColors.count])
                                    : AnyShapeStyle(LinearGradient(colors: [primary, secondary], startPoint: .top, endPoint: .bottom))
                            )
                            .frame(width: 2.3, height: h)
                    }
                }
                .frame(height: maxHeight, alignment: .center)
                .animation(.easeInOut(duration: 0.15), value: Int(t * 6))
            }
        } else {
            HStack(spacing: 2) {
                ForEach(0..<barCount, id: \.self) { idx in
                    Capsule()
                        .fill(Color.white.opacity(0.32))
                        .frame(width: 2.3, height: idx % 2 == 0 ? 4.5 : 6.5)
                }
            }
            .frame(height: maxHeight, alignment: .center)
        }
    }
}

struct NotchMarqueeText: View {
    let text: String
    let isPlaying: Bool
    let fontSize: CGFloat
    @State private var offset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let approxWidth = CGFloat(text.count) * (fontSize * 0.56)
            let needsScroll = isPlaying && approxWidth > geo.size.width + 6
            ZStack(alignment: .leading) {
                if needsScroll {
                    HStack(spacing: 28) {
                        Text(text)
                            .font(.system(size: fontSize, weight: .medium))
                            .foregroundColor(.white.opacity(0.92))
                            .fixedSize(horizontal: true, vertical: false)
                        Text(text)
                            .font(.system(size: fontSize, weight: .medium))
                            .foregroundColor(.white.opacity(0.92))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .offset(x: offset)
                    .onAppear { startScroll(distance: approxWidth + 28) }
                    .onChange(of: text) { _, _ in
                        offset = 0
                        startScroll(distance: approxWidth + 28)
                    }
                } else {
                    Text(text)
                        .font(.system(size: fontSize, weight: .medium))
                        .foregroundColor(.white.opacity(0.90))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: needsScroll ? 0.06 : 0.0),
                        .init(color: .black, location: 0.92),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        .frame(height: 16)
    }

    private func startScroll(distance: CGFloat) {
        offset = 0
        let duration = max(5.0, Double(distance) / 28.0)
        withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
            offset = -distance
        }
    }
}

struct SpinningVinylArtwork: View {
    let image: NSImage?
    let isPlaying: Bool
    let accent: Color
    let fallbackSymbol: String
    var size: CGFloat = 18
    @State private var angle: Double = 0

    var body: some View {
        let holeSize = max(4, size * 0.23)
        ZStack {
            if let art = image {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(LinearGradient(colors: [accent.opacity(0.85), Color.purple.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: fallbackSymbol)
                            .font(.system(size: max(8, size * 0.42), weight: .semibold))
                            .foregroundColor(.white)
                    )
            }
            Circle()
                .fill(Color.black)
                .frame(width: holeSize, height: holeSize)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6))
        }
        .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7))
        .rotationEffect(.degrees(angle))
        .onAppear { updateSpin() }
        .onChange(of: isPlaying) { _, _ in updateSpin() }
    }

    private func updateSpin() {
        if isPlaying {
            withAnimation(.linear(duration: 7.5).repeatForever(autoreverses: false)) {
                angle += 360
            }
        } else {
            withAnimation(.easeOut(duration: 0.35)) {
                angle = angle.truncatingRemainder(dividingBy: 360)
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

    private var lang: AppLanguage { manager.lang }
    private var visualStyle: NotchVisualStyle { manager.config.menuPrefs.notchVisualStyle }
    private var shapeForm: NotchShapeForm { manager.config.menuPrefs.notchShapeForm }
    private var displayMode: NotchDisplayMode { manager.config.menuPrefs.notchDisplayMode }

    private var shouldShowSurface: Bool {
        NotchGeometry.shouldShowNotchSurface(
            mode: displayMode,
            isExpanded: state.isExpanded,
            isPinned: state.isPinned,
            hudVisible: state.hudVisible,
            isPlayingMedia: state.nowPlaying.isPlaying,
            isRenderActive: state.renderStatus.isActive,
            isHoveringTrigger: state.isHoveringTrigger
        )
    }

    private var hudMetrics: NotchGeometry.HUDMetrics {
        NotchGeometry.inlineHUDMetrics(
            hasHardwareNotch: state.activeScreenHasHardwareNotch,
            hardwareNotchHeight: state.hardwareNotchHeight,
            form: shapeForm
        )
    }

    private var themeAccent: Color {
        let c = manager.config.accentTheme.rgb
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    private var themeSecondary: Color {
        let c = manager.config.accentTheme.secondaryRGB
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    private var macBookLayout: MacBookNotchLayout { manager.config.menuPrefs.macBookNotchLayout }

    private var collapsedHeight: CGFloat {
        let base = CGFloat(max(22, min(52, manager.config.menuPrefs.notchCollapsedHeight)))
        return max(20, min(56, base + shapeForm.heightDelta))
    }

    private var collapsedWidth: CGFloat {
        let base = CGFloat(max(220, min(460, manager.config.menuPrefs.notchCollapsedWidth)))
        return max(200, min(520, base + shapeForm.widthDelta))
    }

    private var collapsedThumbSize: CGFloat {
        max(15, min(24, collapsedHeight - 7))
    }

    private var collapsedEQHeight: CGFloat {
        max(9, min(16, collapsedHeight - 13))
    }

    private var collapsedTitleFontSize: CGFloat {
        collapsedHeight <= 26 ? 10.0 : 10.5
    }

    private var pillWidth: CGFloat {
        if state.isExpanded { return shapeForm == .studioBar ? 604 : 580 }
        if state.hudVisible { return hudMetrics.width }
        if !shouldShowSurface { return 180 }
        if state.activeScreenHasHardwareNotch {
            let hwW = state.hardwareNotchWidth
            switch macBookLayout {
            case .notchEars:
                return max(hwW + 48, collapsedWidth)
            case .leftWing:
                let rightW: CGFloat = state.nowPlaying.hasTrack ? 42 : 28
                let leftW: CGFloat = max(84, collapsedWidth - hwW - rightW)
                return leftW + hwW + rightW
            case .underChin:
                return max(hwW + 16, collapsedWidth)
            }
        }
        return collapsedWidth
    }

    private var pillHeight: CGFloat {
        if state.isExpanded {
            if state.selectedTab == .calendar && state.calendarScope == .monthly && state.calendarAuthorized {
                return 252
            }
            if state.selectedTab == .monitor {
                return 250
            }
            return 200
        }
        if state.hudVisible { return hudMetrics.height }
        if !shouldShowSurface { return 6 }
        if state.activeScreenHasHardwareNotch {
            let hwH = state.hardwareNotchHeight
            switch macBookLayout {
            case .notchEars, .leftWing:
                return collapsedHeight
            case .underChin:
                return hwH + max(16, collapsedHeight - 6)
            }
        }
        return collapsedHeight
    }

    private var primaryDisplay: DisplayInfo? {
        manager.displays.first(where: { !$0.isBuiltIn }) ?? manager.displays.first
    }

    private var pillShape: UnevenRoundedRectangle {
        let collapsedRadius: CGFloat = state.activeScreenHasHardwareNotch
            ? (macBookLayout == .underChin ? 14 : 11)
            : min(14, collapsedHeight * 0.44)
        switch shapeForm {
        case .floatingIsland:
            let r: CGFloat = state.isExpanded ? 24 : (state.hudVisible ? 20 : collapsedHeight * 0.5)
            return UnevenRoundedRectangle(
                topLeadingRadius: r,
                bottomLeadingRadius: r,
                bottomTrailingRadius: r,
                topTrailingRadius: r,
                style: .continuous
            )
        case .compactSlim:
            let r: CGFloat = state.isExpanded ? 16 : 9
            return UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: r,
                bottomTrailingRadius: r,
                topTrailingRadius: 0,
                style: .continuous
            )
        case .studioBar:
            let r: CGFloat = state.isExpanded ? 20 : 12
            return UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: r,
                bottomTrailingRadius: r,
                topTrailingRadius: 0,
                style: .continuous
            )
        case .classic:
            return UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: state.isExpanded ? 22 : collapsedRadius,
                bottomTrailingRadius: state.isExpanded ? 22 : collapsedRadius,
                topTrailingRadius: 0,
                style: .continuous
            )
        }
    }

    var body: some View {
        let isPrismCollapsed = !state.isExpanded && !state.hudVisible && state.nowPlaying.hasTrack && visualStyle == .prismVinyl
        let isAmbientCollapsed = !state.isExpanded && !state.hudVisible && state.nowPlaying.hasTrack && visualStyle == .ambientGlow
        let isSplitCollapsed = !state.isExpanded && !state.hudVisible && state.nowPlaying.hasTrack && visualStyle == .cinematicSplit

        ZStack(alignment: .top) {
            if shouldShowSurface {
                pillShape
                    .fill(shapeForm == .studioBar ? Color(red: 0.05, green: 0.06, blue: 0.08) : Color.black)
                    .overlay {
                        if isAmbientCollapsed {
                            // Konsept A: Mini kapaktan yayılan ambiyans parıltısı + alt ince parlayan çizgi
                            ZStack(alignment: .bottom) {
                                LinearGradient(
                                    colors: [
                                        themeAccent.opacity(state.nowPlaying.isPlaying ? 0.24 : 0.10),
                                        themeSecondary.opacity(state.nowPlaying.isPlaying ? 0.10 : 0.03),
                                        Color.clear
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.clear, themeAccent.opacity(0.85), themeSecondary.opacity(0.75), Color.clear],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(height: 1.5)
                                    .padding(.horizontal, 26)
                                    .padding(.bottom, 1)
                            }
                            .clipShape(pillShape)
                        } else if isSplitCollapsed {
                            // Konsept C: Üstten alta ince cam parlaklığı
                            LinearGradient(
                                colors: [Color.white.opacity(0.11), Color.clear, themeAccent.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .clipShape(pillShape)
                        } else if shapeForm == .studioBar && !state.isExpanded {
                            VStack {
                                Spacer()
                                Rectangle()
                                    .fill(LinearGradient(colors: [Color.clear, themeAccent.opacity(0.55), Color.clear], startPoint: .leading, endPoint: .trailing))
                                    .frame(height: 1.2)
                            }
                            .clipShape(pillShape)
                        }
                    }
                    .overlay(
                        pillShape
                            .strokeBorder(
                                LinearGradient(
                                    colors: state.isDropTargeted
                                        ? [themeAccent.opacity(0.95), themeSecondary.opacity(0.8)]
                                        : (isPrismCollapsed
                                            ? [themeAccent.opacity(0.85), themeSecondary.opacity(0.75), themeAccent.opacity(0.55)]
                                            : (shapeForm == .floatingIsland || isSplitCollapsed
                                                ? [Color.white.opacity(0.26), themeAccent.opacity(0.32)]
                                                : [Color.white.opacity(state.isExpanded ? 0.22 : 0.12), Color.white.opacity(0.06)])),
                                    startPoint: isPrismCollapsed ? .leading : .top,
                                    endPoint: isPrismCollapsed ? .trailing : .bottom
                                ),
                                lineWidth: state.isDropTargeted ? 1.5 : (isPrismCollapsed || shapeForm == .floatingIsland ? 1.15 : 0.85)
                            )
                    )
                    .shadow(
                        color: isPrismCollapsed ? themeAccent.opacity(0.22) : .black.opacity(state.isExpanded || state.hudVisible ? 0.45 : 0.22),
                        radius: isPrismCollapsed ? 10 : 14,
                        x: 0,
                        y: 5
                    )

                if state.isExpanded {
                    expandedContent
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                } else if state.hudVisible {
                    inlineHUDContent
                        .transition(.opacity)
                } else {
                    collapsedContent
                }
            } else {
                // Madde 16: Hover Only / Auto modunda pasifken üst kenarda görünmez ince hover tetikleyici şerit
                Color.clear
                    .contentShape(Rectangle())
            }
        }
        .frame(width: pillWidth, height: pillHeight, alignment: .top)
        .preferredColorScheme(.dark)
        .tint(themeAccent)
        .animation(.spring(response: 0.23, dampingFraction: 0.86), value: state.isExpanded)
        .animation(.spring(response: 0.22, dampingFraction: 0.86), value: state.hudVisible)
        .animation(.spring(response: 0.22, dampingFraction: 0.86), value: state.calendarScope)
        .animation(.spring(response: 0.23, dampingFraction: 0.86), value: visualStyle)
        .animation(.spring(response: 0.23, dampingFraction: 0.86), value: shapeForm)
        .animation(.spring(response: 0.22, dampingFraction: 0.88), value: shouldShowSurface)
        .onHover { hovering in
            onHoverChanged(hovering)
        }
        .onTapGesture {
            if !state.isExpanded {
                NotchHubController.shared.expand()
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $state.isDropTargeted) { providers in
            handleDrop(providers: providers)
            return true
        }
        .onChange(of: state.isDropTargeted) { _, targeted in
            if targeted {
                state.selectedTab = .shelf
                NotchHubController.shared.expand()
            }
        }
        .onChange(of: state.nowPlaying.hasTrack) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: manager.config.menuPrefs.notchVisualStyle) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: manager.config.menuPrefs.notchShapeForm) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: manager.config.menuPrefs.notchDisplayMode) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: state.nowPlaying.isPlaying) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: state.renderStatus.isActive) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: manager.config.menuPrefs.macBookNotchLayout) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: manager.config.menuPrefs.notchCollapsedHeight) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: manager.config.menuPrefs.notchCollapsedWidth) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: state.selectedTab) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: state.calendarScope) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
        .onChange(of: state.calendarAuthorized) { _, _ in
            NotchHubController.shared.repositionCurrentPanel()
        }
    }

    // MARK: - Collapsed Pill (A / B / C / Klasik)

    @ViewBuilder
    private var collapsedMiniThumbnail: some View {
        let s = collapsedThumbSize
        let cr = max(4, s * 0.26)
        ZStack {
            RoundedRectangle(cornerRadius: cr, style: .continuous)
                .fill(LinearGradient(colors: mediaPlatformGradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: s, height: s)
            if let art = state.nowPlaying.artwork {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: s, height: s)
                    .clipShape(RoundedRectangle(cornerRadius: cr, style: .continuous))
            } else {
                Image(systemName: mediaPlatformSymbol)
                    .font(.system(size: max(8.5, s * 0.46), weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: cr, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6))
        .shadow(color: themeAccent.opacity(state.nowPlaying.isPlaying ? 0.55 : 0.15), radius: 4, x: 0, y: 0)
    }

    @ViewBuilder
    private func adaptiveMediaBadge(size: CGFloat) -> some View {
        if visualStyle == .prismVinyl {
            SpinningVinylArtwork(
                image: state.nowPlaying.artwork,
                isPlaying: state.nowPlaying.isPlaying,
                accent: themeAccent,
                fallbackSymbol: mediaPlatformSymbol,
                size: size
            )
        } else {
            let cr = max(4, size * 0.26)
            ZStack {
                RoundedRectangle(cornerRadius: cr, style: .continuous)
                    .fill(LinearGradient(colors: mediaPlatformGradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: size, height: size)
                if let art = state.nowPlaying.artwork {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: cr, style: .continuous))
                } else {
                    Image(systemName: mediaPlatformSymbol)
                        .font(.system(size: max(8, size * 0.45), weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: cr, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6))
            .shadow(color: themeAccent.opacity(state.nowPlaying.isPlaying ? 0.55 : 0.15), radius: 4, x: 0, y: 0)
        }
    }

    @ViewBuilder
    private var macBookCollapsedContent: some View {
        let hwW = state.hardwareNotchWidth
        let hwH = state.hardwareNotchHeight
        let isMultiEQ = (visualStyle == .cinematicSplit)

        let targetH = collapsedHeight
        switch macBookLayout {
        case .notchEars:
            // 1. Çift Kanat / Kulakçık: Sol kulakçık mini kapak/vinil, orta fiziksel çentik boş, sağ kulakçık ekolayzer
            let earW: CGFloat = max(24, (pillWidth - hwW) / 2.0)
            HStack(spacing: 0) {
                Group {
                    if state.nowPlaying.hasTrack {
                        adaptiveMediaBadge(size: min(22, max(15, targetH - 9)))
                    } else {
                        Circle()
                            .fill(manager.isWhiteDimmingTemporarilyPaused ? Color.orange : themeAccent.opacity(0.9))
                            .frame(width: 6, height: 6)
                    }
                }
                .frame(width: earW, height: targetH)

                Spacer(minLength: hwW).frame(width: hwW)

                Group {
                    if state.nowPlaying.hasTrack {
                        NotchEqualizerBars(
                            isPlaying: state.nowPlaying.isPlaying,
                            primary: themeAccent,
                            secondary: themeSecondary,
                            barCount: 4,
                            multicolor: isMultiEQ,
                            maxHeight: collapsedEQHeight
                        )
                    } else if !state.shelfItems.isEmpty {
                        Text("\(state.shelfItems.count)")
                            .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            .foregroundColor(themeAccent)
                    } else if state.pomodoroRunning {
                        Image(systemName: "timer")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.green)
                    } else {
                        PrismEmblemView(size: 10)
                    }
                }
                .frame(width: earW, height: targetH)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .leftWing:
            // 2. Geniş Sol Kanat (Kapak + Kayan Başlık) + Orta Fiziksel Çentik + Sağ Kompakt Ekolayzer
            let rightW: CGFloat = state.nowPlaying.hasTrack ? 42 : 28
            let leftW: CGFloat = max(84, collapsedWidth - hwW - rightW)
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    if state.nowPlaying.hasTrack {
                        adaptiveMediaBadge(size: min(22, max(15, targetH - 10)))
                        NotchMarqueeText(
                            text: state.nowPlaying.title,
                            isPlaying: state.nowPlaying.isPlaying,
                            fontSize: collapsedTitleFontSize
                        )
                    } else {
                        Circle()
                            .fill(manager.isWhiteDimmingTemporarilyPaused ? Color.orange : themeAccent.opacity(0.9))
                            .frame(width: 5.5, height: 5.5)
                        Text("NotchDisplay")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 8)
                .frame(width: leftW, height: targetH, alignment: .leading)

                Spacer(minLength: hwW).frame(width: hwW)

                Group {
                    if state.nowPlaying.hasTrack {
                        NotchEqualizerBars(
                            isPlaying: state.nowPlaying.isPlaying,
                            primary: themeAccent,
                            secondary: themeSecondary,
                            barCount: 4,
                            multicolor: isMultiEQ,
                            maxHeight: collapsedEQHeight
                        )
                    } else if !state.shelfItems.isEmpty {
                        Text("\(state.shelfItems.count)")
                            .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            .foregroundColor(themeAccent)
                    } else {
                        PrismEmblemView(size: 10)
                    }
                }
                .frame(width: rightW, height: targetH)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .underChin:
            // 3. Çentik Altı İnce Şerit: Üst kısım fiziksel çentik yüksekliğinde boş, altında ayarlanabilir bilgi şeridi
            let chinH: CGFloat = max(16, targetH - 6)
            VStack(spacing: 0) {
                Color.clear.frame(height: hwH)
                HStack(spacing: 7) {
                    if state.nowPlaying.hasTrack {
                        adaptiveMediaBadge(size: min(20, max(13, chinH - 5)))
                        NotchMarqueeText(
                            text: state.nowPlaying.title,
                            isPlaying: state.nowPlaying.isPlaying,
                            fontSize: collapsedTitleFontSize
                        )
                        NotchEqualizerBars(
                            isPlaying: state.nowPlaying.isPlaying,
                            primary: themeAccent,
                            secondary: themeSecondary,
                            barCount: 4,
                            multicolor: isMultiEQ,
                            maxHeight: min(14, max(8, chinH - 8))
                        )
                    } else {
                        Circle()
                            .fill(manager.isWhiteDimmingTemporarilyPaused ? Color.orange : themeAccent.opacity(0.9))
                            .frame(width: 5, height: 5)
                        Text("NotchDisplay")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.72))
                        Spacer()
                        if !state.shelfItems.isEmpty {
                            Label("\(state.shelfItems.count)", systemImage: "tray.fill")
                                .font(.system(size: 9, weight: .bold).monospacedDigit())
                                .foregroundColor(themeAccent)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: chinH)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var collapsedContent: some View {
        Group {
            if state.activeScreenHasHardwareNotch {
                macBookCollapsedContent
            } else if state.nowPlaying.hasTrack {
                switch visualStyle {
                case .ambientGlow:
                    // Konsept A: Mini Kapak + Ortam Parıltısı + Kayan Başlık + 4 Barlı Ekolayzer
                    HStack(spacing: 8) {
                        collapsedMiniThumbnail
                        NotchMarqueeText(
                            text: state.nowPlaying.title,
                            isPlaying: state.nowPlaying.isPlaying,
                            fontSize: collapsedTitleFontSize
                        )
                        if !state.shelfItems.isEmpty {
                            Label("\(state.shelfItems.count)", systemImage: "tray.fill")
                                .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                                .foregroundColor(themeAccent)
                        }
                        if state.pomodoroRunning {
                            Text(state.pomodoroFormatted)
                                .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(.green)
                        }
                        NotchEqualizerBars(
                            isPlaying: state.nowPlaying.isPlaying,
                            primary: themeAccent,
                            secondary: themeSecondary,
                            barCount: 4,
                            maxHeight: collapsedEQHeight
                        )
                    }
                    .padding(.horizontal, 10)

                case .prismVinyl:
                    // Konsept B: Prizma Çerçeve + Dönen Vinil + Kayan Başlık + Canlı Nokta & Dalga
                    HStack(spacing: 8) {
                        SpinningVinylArtwork(
                            image: state.nowPlaying.artwork,
                            isPlaying: state.nowPlaying.isPlaying,
                            accent: themeAccent,
                            fallbackSymbol: mediaPlatformSymbol,
                            size: collapsedThumbSize
                        )
                        NotchMarqueeText(
                            text: state.nowPlaying.title,
                            isPlaying: state.nowPlaying.isPlaying,
                            fontSize: collapsedTitleFontSize
                        )
                        Circle()
                            .fill(state.nowPlaying.isPlaying ? themeAccent : Color.white.opacity(0.3))
                            .frame(width: 4.5, height: 4.5)
                            .shadow(color: state.nowPlaying.isPlaying ? themeAccent : .clear, radius: 4)
                        NotchEqualizerBars(
                            isPlaying: state.nowPlaying.isPlaying,
                            primary: themeAccent,
                            secondary: themeSecondary,
                            barCount: 4,
                            maxHeight: max(9, collapsedEQHeight - 1)
                        )
                    }
                    .padding(.horizontal, 10)

                case .cinematicSplit:
                    // Konsept C: Sinematik Split — Sol Geniş Mini Önizleme + Sağ Spektrum & Başlık
                    let thumbH = collapsedThumbSize
                    let thumbW = round(thumbH * 1.48)
                    let thumbCR = max(4, thumbH * 0.25)
                    HStack(spacing: 8) {
                        ZStack(alignment: .bottomTrailing) {
                            RoundedRectangle(cornerRadius: thumbCR, style: .continuous)
                                .fill(LinearGradient(colors: mediaPlatformGradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: thumbW, height: thumbH)
                            if let art = state.nowPlaying.artwork {
                                Image(nsImage: art)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: thumbW, height: thumbH)
                                    .clipShape(RoundedRectangle(cornerRadius: thumbCR, style: .continuous))
                            } else {
                                Image(systemName: mediaPlatformSymbol)
                                    .font(.system(size: max(8.5, thumbH * 0.45), weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: thumbCR, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7))
                        .shadow(color: themeAccent.opacity(0.35), radius: 4)

                        NotchEqualizerBars(
                            isPlaying: state.nowPlaying.isPlaying,
                            primary: themeAccent,
                            secondary: themeSecondary,
                            barCount: 5,
                            multicolor: true,
                            maxHeight: collapsedEQHeight
                        )

                        NotchMarqueeText(
                            text: state.nowPlaying.title,
                            isPlaying: state.nowPlaying.isPlaying,
                            fontSize: collapsedTitleFontSize
                        )

                        if state.pomodoroRunning {
                            Text(state.pomodoroFormatted)
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.horizontal, 13)

                case .minimal:
                    HStack(spacing: 8) {
                        Image(systemName: state.nowPlaying.isPlaying ? "waveform" : "music.note")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(state.nowPlaying.isPlaying ? themeAccent : .white.opacity(0.6))
                        Text(state.nowPlaying.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.88))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                        if !state.shelfItems.isEmpty {
                            Label("\(state.shelfItems.count)", systemImage: "tray.fill")
                                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                                .foregroundColor(themeAccent)
                        }
                        if state.pomodoroRunning {
                            Text(state.pomodoroFormatted)
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            } else {
                HStack(spacing: 8) {
                    Circle()
                        .fill(manager.isWhiteDimmingTemporarilyPaused ? Color.orange : themeAccent.opacity(0.88))
                        .frame(width: 5.5, height: 5.5)
                    Text("NotchDisplay")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.68))
                    Spacer()
                    if !state.shelfItems.isEmpty {
                        Label("\(state.shelfItems.count)", systemImage: "tray.fill")
                            .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            .foregroundColor(themeAccent)
                    }
                    if state.pomodoroRunning {
                        Text(state.pomodoroFormatted)
                            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(.green)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Inline Notch HUD (Madde 12: Fiziksel çentik güvenli alanının altında, yüksek kontrastlı)

    private var inlineHUDContent: some View {
        VStack(spacing: 0) {
            if hudMetrics.topSafeInset > 0 {
                Color.clear.frame(height: hudMetrics.topSafeInset)
            }
            HStack(spacing: 12) {
                Image(systemName: hudIconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(state.hudKind == .eyeRest ? .green : (state.hudMuted ? .red : .white))
                    .frame(width: 22)

                if state.hudKind == .eyeRest {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.hudTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(state.hudSubtitle)
                            .font(.system(size: 10.5))
                            .foregroundColor(.white.opacity(0.82))
                            .lineLimit(1)
                    }
                    Spacer()
                } else {
                    Text(state.hudTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                        .frame(maxWidth: 102, alignment: .leading)

                    GeometryReader { geo in
                        let clamped = state.hudMuted && state.hudKind != .brightness ? 0.0 : max(0, min(1, state.hudValue))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.20)).frame(height: 5)
                            Capsule()
                                .fill(Color.white)
                                .frame(width: max(clamped > 0.01 ? 5 : 0, geo.size.width * CGFloat(clamped)), height: 5)
                                .animation(.interpolatingSpring(stiffness: 340, damping: 28), value: clamped)
                        }
                        .frame(maxHeight: .infinity)
                    }
                    .frame(height: 16)

                    Text(state.hudMuted && state.hudKind != .brightness ? lang.t("Sessiz", "Muted") : "\(Int((state.hudValue * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.95))
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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

    // MARK: - Expanded Notch Content

    private var expandedContent: some View {
        VStack(spacing: 6) {
            // Satır 1: Fiziksel çentik / menü çubuğu seviyesi (orta kısım fiziksel çentiğe ayrılır)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    PrismEmblemView(size: 13)
                    Text(state.clockText)
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.9))
                }

                Spacer(minLength: 186)

                HStack(spacing: 6) {
                    // Madde 16: Doğrudan erişilebilir Çentik Görünüm/Davranış Modu Ayar Tuşu
                    Menu {
                        Section(lang.t("Çentik Davranış Modu", "Notch Behavior Mode")) {
                            ForEach(NotchDisplayMode.allCases) { mode in
                                Button {
                                    manager.config.menuPrefs.notchDisplayMode = mode
                                    manager.saveConfig()
                                    NotchHubController.shared.repositionCurrentPanel()
                                } label: {
                                    if manager.config.menuPrefs.notchDisplayMode == mode {
                                        Label(mode.label(lang), systemImage: "checkmark")
                                    } else {
                                        Label(mode.label(lang), systemImage: mode.icon)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: displayMode.icon)
                                .font(.system(size: 10, weight: .semibold))
                            Text(displayMode.shortLabel(lang))
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(displayMode == .alwaysVisible ? .white.opacity(0.88) : themeAccent)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(lang.t("Çentik görünüm modu (Sabit / Hover / Oynatma Olunca)", "Notch visibility mode (Fixed / Hover / Auto on Activity)"))

                    Menu {
                        Section(lang.t("Ekran Takibi", "Display Target")) {
                            ForEach(NotchScreenMode.allCases) { mode in
                                Button {
                                    manager.config.menuPrefs.notchScreenMode = mode
                                    manager.saveConfig()
                                    NotchHubController.shared.repositionCurrentPanel()
                                } label: {
                                    if manager.config.menuPrefs.notchScreenMode == mode {
                                        Label(mode.label(lang), systemImage: "checkmark")
                                    } else {
                                        Text(mode.label(lang))
                                    }
                                }
                            }
                        }
                        Divider()
                        Button(lang.t("Ortaya Sabitle", "Center Notch")) {
                            state.customXOffset = 0
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                        Button(lang.t("Sola Kaydır", "Shift Left")) {
                            state.customXOffset -= 140
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                        Button(lang.t("Sağa Kaydır", "Shift Right")) {
                            state.customXOffset += 140
                            NotchHubController.shared.repositionCurrentPanel()
                        }
                        Divider()
                        Menu(lang.t("Çentik Formu", "Notch Form")) {
                            ForEach(NotchShapeForm.allCases) { form in
                                Button {
                                    manager.config.menuPrefs.notchShapeForm = form
                                    manager.saveConfig()
                                    NotchHubController.shared.repositionCurrentPanel()
                                } label: {
                                    if manager.config.menuPrefs.notchShapeForm == form {
                                        Label(form.label(lang), systemImage: "checkmark")
                                    } else {
                                        Text(form.label(lang))
                                    }
                                }
                            }
                        }
                        Menu(lang.t("Çentik Görünümü", "Notch Style")) {
                            ForEach(NotchVisualStyle.allCases) { style in
                                Button {
                                    manager.config.menuPrefs.notchVisualStyle = style
                                    manager.saveConfig()
                                    NotchHubController.shared.repositionCurrentPanel()
                                } label: {
                                    if manager.config.menuPrefs.notchVisualStyle == style {
                                        Label(style.label(lang), systemImage: "checkmark")
                                    } else {
                                        Text(style.label(lang))
                                    }
                                }
                            }
                        }
                        Menu(lang.t("MacBook Çentik Düzeni", "MacBook Notch Layout")) {
                            ForEach(MacBookNotchLayout.allCases) { layout in
                                Button {
                                    manager.config.menuPrefs.macBookNotchLayout = layout
                                    manager.saveConfig()
                                    NotchHubController.shared.repositionCurrentPanel()
                                } label: {
                                    if manager.config.menuPrefs.macBookNotchLayout == layout {
                                        Label(layout.label(lang), systemImage: "checkmark")
                                    } else {
                                        Text(layout.label(lang))
                                    }
                                }
                            }
                        }
                        Menu(lang.t("Çentik Boyutu", "Notch Size")) {
                            Button(lang.t("Menü Hizalı / Kompakt (25 × 276)", "Menu-Flush / Compact (25 × 276)")) {
                                manager.config.menuPrefs.notchCollapsedHeight = 25
                                manager.config.menuPrefs.notchCollapsedWidth = 276
                                manager.saveConfig()
                                NotchHubController.shared.repositionCurrentPanel()
                            }
                            Button(lang.t("Orta (30 × 305)", "Medium (30 × 305)")) {
                                manager.config.menuPrefs.notchCollapsedHeight = 30
                                manager.config.menuPrefs.notchCollapsedWidth = 305
                                manager.saveConfig()
                                NotchHubController.shared.repositionCurrentPanel()
                            }
                            Button(lang.t("Büyük (35 × 335)", "Large (35 × 335)")) {
                                manager.config.menuPrefs.notchCollapsedHeight = 35
                                manager.config.menuPrefs.notchCollapsedWidth = 335
                                manager.saveConfig()
                                NotchHubController.shared.repositionCurrentPanel()
                            }
                        }
                        Menu(lang.t("Çentik Hassasiyeti", "Notch Sensitivity")) {
                            Button(lang.t("Anında Aç (0 ms)", "Instant (0 ms)")) {
                                manager.config.menuPrefs.notchOpenOnHover = true
                                manager.config.menuPrefs.notchOpenDelay = 0.0
                                manager.config.menuPrefs.notchCloseDelay = 0.35
                                manager.saveConfig()
                            }
                            Button(lang.t("Dengeli (180 ms)", "Balanced (180 ms)")) {
                                manager.config.menuPrefs.notchOpenOnHover = true
                                manager.config.menuPrefs.notchOpenDelay = 0.18
                                manager.config.menuPrefs.notchCloseDelay = 0.45
                                manager.saveConfig()
                            }
                            Button(lang.t("Yavaş / Kazara Açılmayı Önle (400 ms)", "Deliberate / Prevent Accidental (400 ms)")) {
                                manager.config.menuPrefs.notchOpenOnHover = true
                                manager.config.menuPrefs.notchOpenDelay = 0.40
                                manager.config.menuPrefs.notchCloseDelay = 0.65
                                manager.saveConfig()
                            }
                            Divider()
                            Button(lang.t("Sadece Tıklayınca Aç", "Click Only (Disable Hover)")) {
                                manager.config.menuPrefs.notchOpenOnHover = false
                                manager.saveConfig()
                            }
                        }
                        Divider()
                        Button(lang.t("Sonraki Ekrana Taşı", "Move to Next Display")) {
                            manager.config.menuPrefs.notchScreenMode = .manual
                            manager.saveConfig()
                            NotchHubController.shared.cycleScreen()
                        }
                    } label: {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .tint(.white)
                    .fixedSize()
                    .help(lang.t("Çentiği taşı veya ikinci ekrana geçir", "Move notch or switch display"))

                    Button {
                        state.isPinned.toggle()
                    } label: {
                        Image(systemName: state.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(state.isPinned ? themeAccent : .white.opacity(0.75))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(state.isPinned ? lang.t("Sabitlemeyi kaldır", "Unpin notch") : lang.t("Çentiği açık sabitle", "Pin notch open"))

                    Button {
                        NotchHubController.shared.collapse(force: true)
                        onOpenSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.82))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(lang.t("Ayarları aç", "Open Settings"))
                }
            }
            .frame(height: 30)
            .padding(.top, 4)
            .padding(.horizontal, 16)

            // Satır 2: Fiziksel çentiğin hemen altında ortalanmış sekme çubuğu
            HStack(spacing: 4) {
                ForEach(NotchTab.allCases) { tab in
                    Button {
                        state.selectedTab = tab
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 10.5, weight: .medium))
                            Text(tab.title(lang))
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(state.selectedTab == tab ? .white : .white.opacity(0.62))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(state.selectedTab == tab ? themeAccent.opacity(0.28) : Color.clear)
                        )
                        .overlay(
                            Capsule().strokeBorder(state.selectedTab == tab ? themeAccent.opacity(0.55) : Color.clear, lineWidth: 0.7)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            Divider().background(Color.white.opacity(0.12)).padding(.horizontal, 16)

            Group {
                switch state.selectedTab {
                case .media:
                    mediaTabContent
                case .calendar:
                    calendarTabContent
                case .shelf:
                    shelfTabContent
                case .screenshots:
                    NotchScreenshotsTabView()
                case .monitor:
                    monitorTabContent
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Tab 1: Medya & Playlist Oynatma

    private var mediaPlatformGradient: [Color] {
        let p = state.nowPlaying.album.lowercased()
        if p.contains("youtube") { return [Color.red.opacity(0.75), Color.orange.opacity(0.45)] }
        if p.contains("facebook") { return [Color.blue.opacity(0.75), Color.cyan.opacity(0.45)] }
        if p.contains("twitch") { return [Color.purple.opacity(0.80), Color.indigo.opacity(0.50)] }
        if p.contains("netflix") { return [Color.red.opacity(0.85), Color.black.opacity(0.80)] }
        if p.contains("spotify") || state.nowPlaying.appName == "Spotify" {
            return [Color.green.opacity(0.70), Color.teal.opacity(0.45)]
        }
        return [Color.purple.opacity(0.45), Color.cyan.opacity(0.35)]
    }

    private var mediaPlatformSymbol: String {
        let p = state.nowPlaying.album.lowercased()
        if p.contains("youtube") || p.contains("facebook") || p.contains("netflix") ||
           p.contains("twitch") || p.contains("vimeo") || p.contains("video") {
            return state.nowPlaying.isPlaying ? "play.rectangle.fill" : "play.tv"
        }
        return state.nowPlaying.isPlaying ? "waveform" : "music.note.list"
    }

    private var mediaTabContent: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: mediaPlatformGradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 82, height: 82)
                if let art = state.nowPlaying.artwork {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 82, height: 82)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else if let thumbURL = state.nowPlaying.thumbnailURL {
                    AsyncImage(url: thumbURL) { phase in
                        if case .success(let img) = phase {
                            img.resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 82, height: 82)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        } else {
                            Image(systemName: mediaPlatformSymbol)
                                .font(.system(size: 28, weight: .light))
                                .foregroundColor(.white.opacity(0.92))
                        }
                    }
                    .frame(width: 82, height: 82)
                } else {
                    Image(systemName: mediaPlatformSymbol)
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(.white.opacity(0.92))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                if state.nowPlaying.hasTrack {
                    Text(state.nowPlaying.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(state.nowPlaying.artist.isEmpty ? state.nowPlaying.appName : state.nowPlaying.artist)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.68))
                        .lineLimit(1)
                } else {
                    Text(lang.t("Şu an oynatılan medya yok", "Nothing playing right now"))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    Text(lang.t("YouTube, Facebook, Spotify veya Apple Music'te bir video/parça başlat.", "Start a video or track in YouTube, Facebook, Spotify, or Apple Music."))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.58))
                        .lineLimit(2)
                }

                HStack(spacing: 12) {
                    Button {
                        MediaControllerBridge.shared.previousTrack(currentBundleID: state.nowPlaying.bundleID)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { state.refreshMedia() }
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.performPlayPause()
                    } label: {
                        Image(systemName: state.nowPlaying.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        MediaControllerBridge.shared.nextTrack(currentBundleID: state.nowPlaying.bundleID)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { state.refreshMedia() }
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 8)

                    let openTitle: String = {
                        let app = state.nowPlaying.appName
                        if state.nowPlaying.hasTrack && !app.isEmpty {
                            let shortApp = app.replacingOccurrences(of: "Google ", with: "").replacingOccurrences(of: " Browser", with: "")
                            return lang.t("\(shortApp) Aç", "Open \(shortApp)")
                        }
                        return lang.t("Müzik Aç", "Open Music")
                    }()
                    Button(openTitle) {
                        MediaControllerBridge.shared.openSourceOrMusicApp(bundleID: state.nowPlaying.bundleID)
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(themeAccent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(themeAccent.opacity(0.16)))
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Tab 2: Takvim (Günlük / Haftalık / Aylık — EventKit)

    private var calendarTabContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !state.calendarAuthorized {
                VStack(spacing: 7) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(themeAccent)
                    Text(lang.t("Takvim Etkinliklerini Çentikte Gör", "View Calendar Events in Notch"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                    if !state.calendarStatusMessage.isEmpty {
                        Text(state.calendarStatusMessage)
                            .font(.system(size: 10))
                            .foregroundColor(.orange.opacity(0.92))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    HStack(spacing: 8) {
                        Button(lang.t("Takvim İzni Ver", "Allow Calendar")) {
                            state.requestCalendarAccess()
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(themeAccent))
                        .buttonStyle(.plain)

                        Button(lang.t("Ayarları Aç", "Open Settings")) {
                            state.openCalendarPrivacySettings()
                        }
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                        .buttonStyle(.plain)

                        Button(lang.t("Yenile", "Refresh")) {
                            state.checkCalendarAuthAndFetch()
                        }
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Üst Takvim Araç Çubuğu: Günlük | Haftalık | Aylık + Gezinme + Bugün
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        ForEach(NotchCalendarScope.allCases) { scope in
                            Button {
                                state.calendarScope = scope
                            } label: {
                                Text(scope.title(lang))
                                    .font(.system(size: 10, weight: state.calendarScope == scope ? .semibold : .medium))
                                    .foregroundColor(state.calendarScope == scope ? .black : .white.opacity(0.75))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(state.calendarScope == scope ? themeAccent : Color.clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.white.opacity(0.10)))

                    Spacer()

                    HStack(spacing: 5) {
                        Button {
                            state.shiftCalendarPeriod(by: -1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)

                        Text(state.calendarPeriodTitle(lang: lang))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                            .frame(minWidth: 96)

                        Button {
                            state.shiftCalendarPeriod(by: 1)
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    }

                    Button(lang.t("Bugün", "Today")) {
                        state.resetCalendarToToday()
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(themeAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(themeAccent.opacity(0.16)))
                    .buttonStyle(.plain)

                    Button {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                        }
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .help(lang.t("Takvim Uygulamasını Aç", "Open Calendar App"))
                }

                // Seçili görünüme göre içerik
                switch state.calendarScope {
                case .daily:
                    calendarDayEventsList(for: state.selectedCalendarDate)
                case .weekly:
                    VStack(spacing: 6) {
                        calendarWeekStrip
                        calendarDayEventsList(for: state.selectedCalendarDate)
                    }
                case .monthly:
                    HStack(alignment: .top, spacing: 10) {
                        calendarMonthGrid
                            .frame(width: 216)
                        Divider().background(Color.white.opacity(0.12))
                        calendarDayEventsList(for: state.selectedCalendarDate)
                    }
                }
            }
        }
    }

    private var calendarWeekStrip: some View {
        let days = state.weekDates()
        let cal = Calendar.current
        let dayFormatter: DateFormatter = {
            let df = DateFormatter()
            df.locale = Locale(identifier: lang.localeIdentifier)
            df.dateFormat = "EEE"
            return df
        }()
        return HStack(spacing: 5) {
            ForEach(days, id: \.self) { day in
                let isSelected = cal.isDate(day, inSameDayAs: state.selectedCalendarDate)
                let isToday = cal.isDateInToday(day)
                let hasEv = state.hasEvents(on: day)
                Button {
                    state.selectedCalendarDate = day
                } label: {
                    VStack(spacing: 2) {
                        Text(dayFormatter.string(from: day).prefix(3))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(isSelected ? .black.opacity(0.8) : .white.opacity(0.6))
                        Text("\(cal.component(.day, from: day))")
                            .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                            .foregroundColor(isSelected ? .black : (isToday ? themeAccent : .white))
                        Circle()
                            .fill(hasEv ? (isSelected ? Color.black : themeAccent) : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? themeAccent : (isToday ? Color.white.opacity(0.10) : Color.white.opacity(0.04)))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var calendarMonthGrid: some View {
        let headers = lang == .tr ? ["Pt", "Sa", "Ça", "Pe", "Cu", "Ct", "Pz"] : ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        let dates = state.monthGridDates()
        let cal = Calendar.current
        let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        return VStack(spacing: 3) {
            LazyVGrid(columns: cols, spacing: 2) {
                ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                    Text(h)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            LazyVGrid(columns: cols, spacing: 2) {
                ForEach(Array(dates.enumerated()), id: \.offset) { _, dateOpt in
                    if let day = dateOpt {
                        let isSelected = cal.isDate(day, inSameDayAs: state.selectedCalendarDate)
                        let isToday = cal.isDateInToday(day)
                        let hasEv = state.hasEvents(on: day)
                        Button {
                            state.selectedCalendarDate = day
                        } label: {
                            VStack(spacing: 1) {
                                Text("\(cal.component(.day, from: day))")
                                    .font(.system(size: 10, weight: isSelected || isToday ? .bold : .medium).monospacedDigit())
                                    .foregroundColor(isSelected ? .black : (isToday ? themeAccent : .white.opacity(0.88)))
                                Circle()
                                    .fill(hasEv ? (isSelected ? Color.black : themeAccent) : Color.clear)
                                    .frame(width: 3, height: 3)
                            }
                            .frame(maxWidth: .infinity, minHeight: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(isSelected ? themeAccent : (isToday ? themeAccent.opacity(0.18) : Color.clear))
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 20)
                    }
                }
            }
        }
    }

    private func calendarDayEventsList(for date: Date) -> some View {
        let dayEvents = state.events(on: date)
        return Group {
            if dayEvents.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "calendar.badge.checkmark")
                        .font(.system(size: 16, weight: .light))
                        .foregroundColor(themeAccent.opacity(0.85))
                    Text(lang.t("Bu gün için etkinlik yok.", "No events for this day."))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.62))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(dayEvents) { ev in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color(nsColor: ev.calendarColor))
                                    .frame(width: 3.5, height: 26)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ev.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(ev.timeLabel(lang))
                                        .font(.system(size: 10).monospacedDigit())
                                        .foregroundColor(.white.opacity(0.62))
                                }

                                Spacer()

                                if let url = ev.meetingURL {
                                    Button(lang.t("Katıl", "Join")) {
                                        NSWorkspace.shared.open(url)
                                    }
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(themeAccent))
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.07)))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Dosya Rafı & AirDrop (Taşıma)

    private var shelfTabContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    state.addShelfFilesViaPicker()
                } label: {
                    Label(lang.t("Dosya Ekle", "Add Files"), systemImage: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)

                if !state.shelfItems.isEmpty {
                    Button {
                        state.sendAllViaAirDrop()
                    } label: {
                        Label("AirDrop", systemImage: "airplayaudio")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.cyan))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button(lang.t("Temizle", "Clear")) {
                        state.shelfItems.removeAll()
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.red.opacity(0.88))
                    .buttonStyle(.plain)
                } else {
                    Spacer()
                }
            }

            if state.shelfItems.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 20, weight: .light))
                        .foregroundColor(state.isDropTargeted ? .cyan : .white.opacity(0.55))
                    Text(lang.t("Dosyaları buraya sürükle — istediğin uygulamaya taşı", "Drag files here — move them to any app"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundColor(state.isDropTargeted ? .cyan : .white.opacity(0.20))
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(state.shelfItems) { item in
                            VStack(spacing: 4) {
                                ZStack(alignment: .topTrailing) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 38, height: 38)
                                        .padding(.top, 4)

                                    Button {
                                        state.removeShelfItem(item)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundColor(.white.opacity(0.75))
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
                            .padding(7)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                            .onTapGesture(count: 2) {
                                NSWorkspace.shared.open(item.url)
                            }
                            .onDrag {
                                NSItemProvider(object: item.url as NSURL)
                            }
                            .contextMenu {
                                Button(lang.t("Aç", "Open")) { NSWorkspace.shared.open(item.url) }
                                Button(lang.t("Finder'da Göster", "Reveal in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                                Divider()
                                Button(lang.t("Raftan Kaldır", "Remove from Shelf")) { state.removeShelfItem(item) }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: Ekran, Göz Sağlığı, Pomodoro & Renk Seçici

    @State private var filterTarget: String?
    private var filterDisplay: DisplayInfo? {
        manager.displays.first { $0.uniqueKey == filterTarget }
    }
    private var filterPicker: some View {
        HStack {
            Menu {
                Button(lang.t("Tüm ekranlar", "All displays")) { filterTarget = nil }
                ForEach(manager.displays, id: \.id) { display in
                    Button(display.name) { filterTarget = display.uniqueKey }
                }
            } label: {
                Label(filterDisplay?.name ?? (filterTarget == nil ? lang.t("Tüm ekranlar", "All displays") : lang.t("Ekran bağlı değil", "Disconnected")), systemImage: "display")
            }.fixedSize()
            Spacer()
            if manager.isWhiteDimmingTemporarilyPaused {
                Text(lang.t("Filtre duraklatıldı · ", "Filter paused · ") + (manager.pausedAppName ?? lang.t("Renk koruması", "Color protection"))).foregroundColor(.orange)
            } else if let display = filterDisplay ?? primaryDisplay {
                let profile = manager.whiteDimmingProfile(for: display)
                Text(display.name + " · " + (profile.enabled ? profile.preset.label(lang) : lang.t("Kapalı", "Off")))
            }
        }.font(.system(size: 11)).lineLimit(1)
    }

    private var monitorTabContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            filterPicker
            HStack(spacing: 7) {
                Button {
                    manager.applyEyeHealthPresetToAll(.eyeHealth, target: filterTarget)
                } label: {
                    Label(lang.t("Göz Sağlığı", "Eye Health"), systemImage: "eye.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.green.opacity(0.32)))
                }
                .buttonStyle(.plain)

                Button {
                    manager.applyEyeHealthPresetToAll(.nightReading, target: filterTarget)
                } label: {
                    Label(lang.t("Gece", "Night"), systemImage: "moon.stars.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.indigo.opacity(0.32)))
                }
                .buttonStyle(.plain)

                Button {
                    manager.toggleEditingMode()
                } label: {
                    Label(
                        lang.t("Kurgu", "Studio"),
                        systemImage: manager.config.editingModeEnabled ? "film.fill" : "film"
                    )
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(manager.config.editingModeEnabled ? .black : .white.opacity(0.92))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(manager.config.editingModeEnabled ? Color.orange : Color.orange.opacity(0.24)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("Kurgu Modu", "Studio Mode"))
                .accessibilityHint(lang.t("Orijinal renkleri korumak için beyaz yumuşatmayı ve mola uyarılarını duraklatır", "Pauses white softening and eye-rest alerts to preserve original colors"))

                Button {
                    manager.disableWhiteDimmingAll(target: filterTarget)
                } label: {
                    Text(lang.t("Kapat", "Off"))
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("Beyaz yumuşatmayı kapat", "Disable white softening"))

                Spacer()

                Button {
                    state.togglePomodoro()
                } label: {
                    Label(state.pomodoroFormatted, systemImage: state.pomodoroRunning ? "pause.fill" : "timer")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(state.pomodoroRunning ? .green : .white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    Button {
                        state.pickColorFromScreen()
                    } label: {
                        Label(
                            state.copiedHexFeedback ? lang.t("Kopyalandı", "Copied") : (state.lastPickedHex ?? "HEX"),
                            systemImage: state.copiedHexFeedback ? "checkmark" : "eyedropper"
                        )
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(state.copiedHexFeedback ? .green : .cyan)
                    }
                    .buttonStyle(.plain)
                    .help(lang.t("Ekrandan renk al (otomatik panoya kopyalanır)", "Pick color from screen (auto-copied to clipboard)"))

                    if let hex = state.lastPickedHex {
                        Button {
                            state.copyPickedHexToClipboard(hex)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(.cyan.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .help(lang.t("Renk kodunu tekrar kopyala (\(hex))", "Copy color code again (\(hex))"))
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill((state.copiedHexFeedback ? Color.green : Color.cyan).opacity(0.16)))
            }

            if let disp = filterDisplay ?? primaryDisplay {
                HStack(spacing: 10) {
                    Image(systemName: "sun.max")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.78))
                        .frame(width: 18)
                    Text(lang.localizeSystemName(disp.name))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)
                        .frame(width: 120, alignment: .leading)
                    Slider(
                        value: Binding(
                            get: { manager.brightnessValues[disp.id] ?? 0.75 },
                            set: { manager.setBrightness($0, for: disp) }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(.cyan)
                    // M3: Gama koruması aktifken kaydırıcı etkin görünüp geri atmaz; kilitli gösterilir
                    .disabled(manager.isSoftwareGammaBlocked(for: disp))
                    .opacity(manager.isSoftwareGammaBlocked(for: disp) ? 0.45 : 1.0)
                    .help(manager.isSoftwareGammaBlocked(for: disp) ? lang.t("Gama koruması aktif: parlaklık bu ekranda kilitli", "Gamma protection is on: brightness is locked on this display") : "")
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

                Text(lang.t("Ses Seviyesi", "Volume"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 120, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { manager.isMuted ? 0.0 : manager.masterVolume },
                        set: { newVal in
                            if manager.isMuted && newVal <= 0.0005 { return }
                            manager.setMasterVolume(newVal, userInitiated: true)
                        }
                    ),
                    in: 0.0...1.0
                )
                .tint(.purple)

                Text(manager.isMuted ? lang.t("Sessiz", "Muted") : "\(Int((manager.masterVolume * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 34, alignment: .trailing)
            }

            // Madde 1: Canlı Pil / Sıcaklık / Render durumu Ekran & Göz sekmesinde sürekli görünür
            HStack(spacing: 6) {
                let batColor: Color = state.lowBatteryWarningActive ? .red : (state.isCharging ? .green : .white.opacity(0.85))
                let batLabel: String = {
                    if let pct = state.batteryPercent {
                        return lang.t("Pil %\(pct)", "Bat \(pct)%")
                    }
                    return lang.t("AC Güç", "AC Power")
                }()
                Label(batLabel, systemImage: state.batterySymbolName)
                    .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(batColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(state.lowBatteryWarningActive ? Color.red.opacity(0.20) : Color.white.opacity(0.09)))
                    .lineLimit(1)

                let thermalColor: Color = {
                    switch state.thermalState {
                    case .nominal: return .green.opacity(0.92)
                    case .fair: return .yellow.opacity(0.92)
                    case .serious: return .orange
                    case .critical: return .red
                    @unknown default: return .white.opacity(0.82)
                    }
                }()
                let thermalIcon = state.isThermalWarningActive ? "thermometer.high" : "thermometer.medium"
                Label(lang.t("Sıcaklık: \(state.thermalStatusText(lang))", "Thermal: \(state.thermalStatusText(lang))"), systemImage: thermalIcon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(thermalColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(state.isThermalWarningActive ? thermalColor.opacity(0.20) : Color.white.opacity(0.09)))
                    .lineLimit(1)

                let renderText = state.renderStatus.isActive
                    ? state.renderStatus.compactLabel(lang)
                    : lang.t("Render: Boşta", "Render: Idle")
                Label(renderText, systemImage: state.renderStatus.isActive ? "cpu.fill" : "cpu")
                    .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(state.renderStatus.isActive ? .cyan : .white.opacity(0.72))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(state.renderStatus.isActive ? Color.cyan.opacity(0.18) : Color.white.opacity(0.08)))
                    .lineLimit(1)

                if manager.config.editingModeEnabled {
                    Label(lang.t("Kurgu", "Studio"), systemImage: "film.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.orange.opacity(0.18)))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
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
    private var hoverOpenWorkItem: DispatchWorkItem?
    private var hoverCollapseWorkItem: DispatchWorkItem?
    private var hudHideWorkItem: DispatchWorkItem?
    private var dragMonitor: Any?
    private var activeScreenTimer: Timer?
    private var lastTrackedScreenID: CGDirectDisplayID = 0
    private var screenIndex: Int = 0
    private var onOpenSettings: (() -> Void)?

    private func updateScreenNotchMetrics(for screen: NSScreen) {
        var hasNotch = false
        var notchW: CGFloat = 186
        var notchH: CGFloat = 32

        if #available(macOS 12.0, *) {
            let topInset = screen.safeAreaInsets.top
            if topInset > 0 {
                hasNotch = true
                notchH = max(28, min(44, topInset))
                if let leftArea = screen.auxiliaryTopLeftArea, let rightArea = screen.auxiliaryTopRightArea {
                    let gap = rightArea.minX - leftArea.maxX
                    if gap > 80 && gap < 340 {
                        notchW = gap
                    }
                }
            }
        }

        if state.activeScreenHasHardwareNotch != hasNotch {
            state.activeScreenHasHardwareNotch = hasNotch
        }
        if abs(state.hardwareNotchWidth - notchW) > 0.5 {
            state.hardwareNotchWidth = notchW
        }
        if abs(state.hardwareNotchHeight - notchH) > 0.5 {
            state.hardwareNotchHeight = notchH
        }
    }

    private func currentPanelSize() -> NSSize {
        let prefs = DisplayAutomationManager.shared.config.menuPrefs
        let form = prefs.notchShapeForm
        if state.isExpanded {
            let w: CGFloat = (form == .studioBar) ? 604 : 580
            let h: CGFloat
            if state.selectedTab == .calendar && state.calendarScope == .monthly && state.calendarAuthorized {
                h = 252
            } else if state.selectedTab == .monitor {
                h = 250
            } else {
                h = 200
            }
            return NSSize(width: w, height: h)
        }
        if state.hudVisible {
            let m = NotchGeometry.inlineHUDMetrics(
                hasHardwareNotch: state.activeScreenHasHardwareNotch,
                hardwareNotchHeight: state.hardwareNotchHeight,
                form: form
            )
            return NSSize(width: m.width, height: m.height)
        }
        let showSurface = NotchGeometry.shouldShowNotchSurface(
            mode: prefs.notchDisplayMode,
            isExpanded: state.isExpanded,
            isPinned: state.isPinned,
            hudVisible: state.hudVisible,
            isPlayingMedia: state.nowPlaying.isPlaying,
            isRenderActive: state.renderStatus.isActive,
            isHoveringTrigger: state.isHoveringTrigger
        )
        if !showSurface {
            return NSSize(width: 180, height: 6)
        }
        let w = max(200, min(520, CGFloat(max(220, min(460, prefs.notchCollapsedWidth))) + form.widthDelta))
        let h = max(20, min(56, CGFloat(max(22, min(52, prefs.notchCollapsedHeight))) + form.heightDelta))
        if state.activeScreenHasHardwareNotch {
            let hwW = state.hardwareNotchWidth
            let hwH = state.hardwareNotchHeight
            switch prefs.macBookNotchLayout {
            case .notchEars:
                return NSSize(width: max(hwW + 48, w), height: h)
            case .leftWing:
                let rightW: CGFloat = state.nowPlaying.hasTrack ? 42 : 28
                let leftW: CGFloat = max(84, w - hwW - rightW)
                return NSSize(width: leftW + hwW + rightW, height: h)
            case .underChin:
                return NSSize(width: max(hwW + 16, w), height: hwH + max(16, h - 6))
            }
        }
        return NSSize(width: w, height: h)
    }

    private init() {}

    func configure(onOpenSettings: @escaping () -> Void) {
        self.onOpenSettings = onOpenSettings
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.repositionCurrentPanel()
        }
        syncVisibility()
    }

    func syncVisibility() {
        DispatchQueue.main.async {
            if DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled {
                self.showPanel()
                self.startDragMonitor()
                self.startActiveScreenWatcher()
            } else {
                self.stopDragMonitor()
                self.stopActiveScreenWatcher()
                self.panel?.orderOut(nil)
            }
        }
    }

    func expand() {
        DispatchQueue.main.async {
            self.hoverCollapseWorkItem?.cancel()
            guard DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled else { return }
            if !self.state.isExpanded {
                DisplayAutomationManager.shared.refreshHardwareState()
                self.state.refreshMedia()
                if self.state.calendarAuthorized { self.state.fetchUpcomingEvents() }
                self.state.isExpanded = true
            }
            self.showPanel()
        }
    }

    func collapse(force: Bool = false) {
        DispatchQueue.main.async {
            self.hoverCollapseWorkItem?.cancel()
            if self.state.isPinned && !force { return }
            self.state.isExpanded = false
            self.repositionCurrentPanel()
        }
    }

    func cycleScreen() {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        screenIndex = (screenIndex + 1) % screens.count
        state.customXOffset = 0
        repositionCurrentPanel()
    }

    func repositionCurrentPanel() {
        guard let p = panel else { return }
        repositionPanel(p)
    }

    func showInlineHUD(kind: OSDKind, title: String, subtitle: String = "", value: Double, isMuted: Bool, duration: TimeInterval = 1.45) {
        DispatchQueue.main.async {
            guard DisplayAutomationManager.shared.config.menuPrefs.notchHubEnabled else { return }
            self.hudHideWorkItem?.cancel()

            self.state.hudKind = kind
            self.state.hudTitle = title
            self.state.hudSubtitle = subtitle
            self.state.hudValue = max(0.0, min(1.0, value))
            self.state.hudMuted = isMuted
            self.state.hudVisible = true
            self.showPanel()

            let item = DispatchWorkItem { [weak self] in
                self?.state.hudVisible = false
                self?.repositionCurrentPanel()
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

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private func startActiveScreenWatcher() {
        guard activeScreenTimer == nil else { return }
        activeScreenTimer = Timer.scheduledTimer(withTimeInterval: 0.40, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let mode = DisplayAutomationManager.shared.config.menuPrefs.notchScreenMode
            guard mode == .followActive, !self.state.isExpanded, NSScreen.screens.count > 1 else { return }
            let loc = NSEvent.mouseLocation
            if let hovered = NSScreen.screens.first(where: { NSMouseInRect(loc, $0.frame, false) }) {
                let sid = self.displayID(for: hovered)
                if sid != 0 && sid != self.lastTrackedScreenID {
                    self.lastTrackedScreenID = sid
                    self.repositionCurrentPanel()
                }
            }
        }
    }

    private func stopActiveScreenWatcher() {
        activeScreenTimer?.invalidate()
        activeScreenTimer = nil
    }

    private func currentTargetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }
        let mode = DisplayAutomationManager.shared.config.menuPrefs.notchScreenMode

        switch mode {
        case .followActive:
            let loc = NSEvent.mouseLocation
            if let hovered = screens.first(where: { NSMouseInRect(loc, $0.frame, false) }) {
                lastTrackedScreenID = displayID(for: hovered)
                return hovered
            }
            if lastTrackedScreenID != 0, let matched = screens.first(where: { displayID(for: $0) == lastTrackedScreenID }) {
                return matched
            }
            return screens.first(where: { CGDisplayIsBuiltin(displayID(for: $0)) == 0 }) ?? NSScreen.main ?? screens.first

        case .externalPreferred:
            if let ext = screens.first(where: { CGDisplayIsBuiltin(displayID(for: $0)) == 0 }) {
                return ext
            }
            return screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main ?? screens.first

        case .builtInOnly:
            if let builtIn = screens.first(where: { CGDisplayIsBuiltin(displayID(for: $0)) != 0 }) {
                return builtIn
            }
            return screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main ?? screens.first

        case .manual:
            if screens.indices.contains(screenIndex) {
                return screens[screenIndex]
            }
            return screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main ?? screens.first
        }
    }

    private func repositionPanel(_ panel: NSPanel) {
        guard let screen = currentTargetScreen() else { return }
        updateScreenNotchMetrics(for: screen)
        let frame = screen.frame
        let size = currentPanelSize()
        let prefs = DisplayAutomationManager.shared.config.menuPrefs

        // Madde 12: Aktif HUD veya açık çentik en üstte (.popUpMenu); pasif şerit sistem bildirimlerini gölgelemez (.statusBar)
        let desiredLevel: NSWindow.Level = (state.isExpanded || state.hudVisible) ? .popUpMenu : .statusBar
        if panel.level != desiredLevel {
            panel.level = desiredLevel
        }

        let rawX: CGFloat
        if !state.isExpanded && !state.hudVisible && state.activeScreenHasHardwareNotch && prefs.macBookNotchLayout == .leftWing {
            // Asimetrik sol kanat: fiziksel kamera çentiği orta boşluğa milimetrik hizalanır
            let w = max(200, min(520, CGFloat(max(220, min(460, prefs.notchCollapsedWidth))) + prefs.notchShapeForm.widthDelta))
            let rightW: CGFloat = state.nowPlaying.hasTrack ? 42 : 28
            let leftW: CGFloat = max(84, w - state.hardwareNotchWidth - rightW)
            let notchLeftX = frame.midX - state.hardwareNotchWidth / 2
            rawX = notchLeftX - leftW + state.customXOffset
        } else {
            rawX = frame.midX - size.width / 2 + state.customXOffset
        }
        let clampedX = max(frame.minX, min(frame.maxX - size.width, rawX))
        let topMargin: CGFloat = (size.height <= 8) ? 0 : prefs.notchShapeForm.topMargin
        let y = frame.maxY - size.height - topMargin
        let targetRect = NSRect(x: clampedX, y: y, width: size.width, height: size.height)
        // Madde 14: Gereksiz aynı-çerçeve yeniden çizimlerini atla
        let cur = panel.frame
        if abs(cur.origin.x - targetRect.origin.x) > 0.5 ||
           abs(cur.origin.y - targetRect.origin.y) > 0.5 ||
           abs(cur.size.width - targetRect.size.width) > 0.5 ||
           abs(cur.size.height - targetRect.size.height) > 0.5 {
            panel.setFrame(targetRect, display: true)
            panel.contentView?.frame = NSRect(origin: .zero, size: size)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel { return existing }

        let size = currentPanelSize()
        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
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
        hosting.frame = NSRect(origin: .zero, size: size)
        p.contentView = hosting
        panel = p
        return p
    }

    private func handleHover(_ hovering: Bool) {
        let prefs = DisplayAutomationManager.shared.config.menuPrefs
        hoverOpenWorkItem?.cancel()
        hoverCollapseWorkItem?.cancel()

        if state.isHoveringTrigger != hovering {
            state.isHoveringTrigger = hovering
            if prefs.notchDisplayMode != .alwaysVisible && !state.isExpanded {
                repositionCurrentPanel()
            }
        }

        if hovering {
            guard prefs.notchOpenOnHover else { return }
            if state.isExpanded { return }
            let delay = max(0.0, min(0.8, prefs.notchOpenDelay))
            if delay <= 0.01 {
                expand()
            } else {
                let openItem = DispatchWorkItem { [weak self] in
                    self?.expand()
                }
                hoverOpenWorkItem = openItem
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: openItem)
            }
        } else {
            guard state.isExpanded else { return }
            let closeDelay = max(0.12, min(2.0, prefs.notchCloseDelay))
            let item = DispatchWorkItem { [weak self] in
                self?.collapse(force: false)
            }
            hoverCollapseWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + closeDelay, execute: item)
        }
    }

    private var dragPasteboardBaseline: Int = NSPasteboard(name: .drag).changeCount

    private func startDragMonitor() {
        guard dragMonitor == nil else { return }
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged]) { [weak self] event in
            guard let self = self else { return }
            if event.type == .leftMouseDown {
                self.dragPasteboardBaseline = NSPasteboard(name: .drag).changeCount
                return
            }
            guard let screen = self.currentTargetScreen() else { return }
            // M5: Yalnızca gerçekten DOSYA sürükleniyorsa raf açılır (pencere başlığı sürüklemek açmaz)
            let pb = NSPasteboard(name: .drag)
            guard pb.changeCount != self.dragPasteboardBaseline,
                  pb.types?.contains(.fileURL) == true else { return }
            let loc = NSEvent.mouseLocation
            let nearTop = loc.y >= screen.frame.maxY - 28
            let nearCenter = abs(loc.x - (screen.frame.midX + self.state.customXOffset)) <= 200
            if nearTop && nearCenter && !self.state.isExpanded {
                DispatchQueue.main.async {
                    self.state.selectedTab = .shelf
                    self.expand()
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
