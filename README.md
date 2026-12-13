# Monitor Studio (Monitör Stüdyo)

**Dynamic Notch Control Center (Media, Calendar, AirDrop File Shelf, Inline HUD, Pomodoro & Color Eyedropper), Eye-Comfort White Dimming, Hardware DDC/CI Brightness & Contrast Control, and Adobe AE/Premiere Auto-Pause — for macOS and Windows.**

[Türkçe Dokümantasyon (README.tr.md)](README.tr.md)

**Platform:** macOS (Apple Silicon, macOS 13+) & Windows (10 / 11 x64) | **Version:** `3.0.0` | **License:** MIT

<p align="center">
  <img src="docs/kurulum/demo-en.gif" alt="Monitor Studio v3.0 Overview" width="760" />
</p>

## What Is Monitor Studio?

Monitor Studio combines a **Dynamic Notch Hub** for macOS with a **cross-platform Eye-Comfort & Hardware Display Controller** for both macOS and Windows:

- **Dynamic Notch Control Center (macOS)**: Smoothly expands when you hover over the top-center notch (or drag files to the top edge), giving instant access to **Media**, **Calendar**, **File Shelf + AirDrop**, and **Display & Eye Health** without switching windows.
- **Eye-Comfort White Dimming (macOS + Windows)**: Uses a **4-stage monotonic GPU LUT** to soften harsh white pages while keeping dark areas untouched and boosting text clarity via an S-curve — automatically pausing whenever **Adobe After Effects** or **Adobe Premiere Pro** is active.
- **Hardware DDC/CI & Studio Tools**: Native hardware brightness/contrast control for external monitors, 25/5 Pomodoro focus timer, 20-20-20 eye rest reminders, and a 1-click `#HEX` screen color eyedropper.

## Detailed Usage Guide

<p align="center">
  <img src="docs/kurulum/usage-en.gif" alt="How to Use Monitor Studio" width="760" />
</p>

### 1. Media & Playlist Controls (macOS Notch)
- Hover or click the top notch and open the **Media** tab.
- View the active track, artist, and album artwork from **Spotify**, **Apple Music**, or system media players.
- Use **Play / Pause**, **Next**, and **Previous** buttons directly in the notch, or click **Open Music App** to jump straight to your playlists. Even when collapsed, the notch pill shows the currently playing track.

### 2. Calendar Events (macOS Notch)
- Open the **Calendar** tab inside the notch and grant one-time Calendar access.
- View upcoming events for the next 3 days with calendar color markers and start/end times.
- Events with a meeting link display a 1-click **Join** button right inside the notch.

### 3. File Shelf, Drag & Drop & AirDrop (macOS Notch)
- Drag any files from Finder or your Desktop to the top-center notch — the **File Shelf** opens automatically.
- Hold multiple files temporarily, double-click to preview/open, right-click to reveal in Finder, or click **AirDrop** to send them wirelessly.
- Drag files straight out of the notch into **After Effects**, **Premiere Pro**, **Mail**, **Slack**, or **Finder**.

### 4. Moving the Notch & Switching Displays (macOS)
- Click the **Move** icon in the top-right corner of the expanded notch to shift it **Left**, **Center**, or **Right**, or select **Move to Next Display** to place it on your external monitor.
- Click the **Pin** icon to keep the notch open while working; toggle the Notch Hub or Inline Notch HUD anytime under **Settings → Menu**.

### 5. Eye Health Mode & White Dimming (macOS + Windows)
- Open **Eye Health Mode** (in the Notch, Menu Bar, or Windows window) and click **Eye Health** or **Night / Reading** for 1-click comfort.
- Fine-tune all 5 per-monitor controls:
  - **White Dimming (`0–100%`)**: Softens bright whites without washing out dark interfaces.
  - **Overall Brightness Drop (`0` to `-50%`)**: Adds extra dimming on top of hardware brightness.
  - **Clarity (`0` to `+100%`)**: Applies a subtle S-curve to sharpen dark text and edges.
  - **Threshold (`45–90%`)**: Sets the brightness level where white roll-off begins.
  - **White Tint (`Cool / Neutral / Warm`)**: Adjusts bright whites toward a comfortable paper tone.
- **Creative-App Auto-Pause**: Enabled by default for **Adobe After Effects** and **Adobe Premiere Pro** so color grading stays 100% accurate.

### 6. Studio Tools (Pomodoro, Eyedropper & 20-20-20)
- **Pomodoro Timer (25 / 5 min)**: Start, pause, or reset focus sessions in the **Display & Eye** notch tab (macOS) or **Studio** tab (Windows).
- **Screen Color Eyedropper (macOS)**: Click **HEX** to sample any pixel on screen and copy its `#HEX` code straight to your clipboard.
- **20-20-20 Eye Rest Reminder**: Enable in Settings to get a gentle reminder every 20 minutes to look away for 20 seconds.

## Feature Matrix

| Feature | macOS (Native Swift/SwiftUI) | Windows (Electron + Win32 Native) |
| :--- | :---: | :---: |
| **Dynamic Notch Hub** (Hover/Drag Expand, Move Left/Right/Display, Pin) | Yes | — |
| **Media & Playlist Controls** (Now Playing, Artwork, Play/Pause/Skip) | Yes | — |
| **Calendar Integration** (Upcoming 3-Day Events + 1-Click Meeting Join) | Yes (`EventKit`) | — |
| **Drag & Drop File Shelf + AirDrop** | Yes | — |
| **Inline Notch HUD** (Brightness, Volume, Mute, Eye Rest) | Yes | — |
| **Eye Health Mode** (4-stage GPU LUT + 6 Presets + 5 Sliders) | Yes | Yes |
| **Hardware DDC/CI Brightness & Contrast** | Yes (`IOAVService`) | Yes (`dxva2.dll`) |
| **Auto-Pause in Adobe After Effects & Premiere Pro** | Yes | Yes |
| **25/5 Pomodoro Timer & 20-20-20 Eye Rest** | Yes | Yes |
| **1-Click `#HEX` Screen Color Eyedropper** | Yes (`NSColorSampler`) | — |
| **Auto Reference Mode & Safe RGB ColorSync ICC Guard** | Yes | — |
| **100% Local & Offline (Zero Telemetry)** | Yes | Yes |

## Installation

### macOS (Apple Silicon / macOS 13+)

<p align="center">
  <img src="docs/kurulum/macos-install.svg" alt="macOS Installation" width="760" />
</p>

1. Download **`MonitorStudyo-v3.0.0-macOS.dmg`** (or `.zip`) from the **Releases** section of this repository.
2. Drag **`Monitör Stüdyo.app`** into `/Applications`.
3. On first launch, if macOS asks for confirmation, open **System Settings → Privacy & Security** and click **Open Anyway**.
4. *(Optional, for F1/F2 & F10–F12 media keys)* Open **System Settings → Privacy & Security → Accessibility** and add `/Applications/Monitör Stüdyo.app`.

### Windows (Windows 10 / 11 x64)

<p align="center">
  <img src="docs/kurulum/windows-install.svg" alt="Windows Installation" width="760" />
</p>

1. Download **`MonitorStudyo-Setup-v3.0.0.exe`** (installer) or **`MonitorStudyo-Portable-v3.0.0.exe`** (portable, no installation) from the **Releases** section.
2. If Windows SmartScreen prompts on first run, click **More info → Run anyway**.
3. Monitor Studio runs quietly in your System Tray and restores linear gamma automatically on exit.

## Build from Source

### macOS
```bash
./kur.sh
```

### Windows
```powershell
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize+ /target:exe /out:windows\native\MonitorStudyoHelper.exe windows\native\MonitorStudyoHelper.cs
cd windows
npm install
npm run build:win
```

## Privacy & Security

- **100% Local**: Zero analytics, zero telemetry, zero cloud accounts.
- **Strict Sandboxing**: Windows Electron runs with `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, zero local HTTP ports, and argument-array native execution (`execFile`).
- **Color Accuracy Protection**: macOS validates ICC headers (ISO 15076-1) to allow only 3-channel RGB display profiles.

## License

MIT License — see [LICENSE](LICENSE).
