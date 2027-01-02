# NotchDisplay

Control volume, brightness and playback from the edges of your Mac trackpad. Adjust brightness and night filters per display on macOS and Windows.

[English](README.md) · [Türkçe](README.tr.md) · [macOS DMG](https://github.com/oerium/NotchDisplay/releases/download/v1.0.0/NotchDisplay-v1.0.0-macOS.dmg) · [Windows Setup](https://github.com/oerium/NotchDisplay/releases/download/v1.0.0/NotchDisplay-Setup-v1.0.0.exe) · [Windows Portable](https://github.com/oerium/NotchDisplay/releases/download/v1.0.0/NotchDisplay-Portable-v1.0.0.exe)

**Platform:** macOS (Apple Silicon & Intel, macOS 14+) & Windows (10 / 11 x64) | **Version:** `1.0.0` | **License:** MIT

![Trackpad edges](docs/kurulum/1.0.0-en.svg)

## macOS · 1.0.0

In **Mac Trackpad Edge Controls**, choose one or two fingers. Start your swipe at an edge. Adjust the width and sensitivity to suit your hand.

- **Left and right** control brightness and volume respectively. Swipe up to raise the level or down to lower it. Volume starts at the current system level.
- **Top and bottom** respond to horizontal swipes. By default the top changes tracks and the bottom toggles playback. Assign either edge to Mission Control, switching desktops or capturing a screen selection.
- **Keyboard controls** adjust brightness and volume in 2.5 percentage point steps. The color picker copies the selected HEX code to your clipboard.

<p align="center">
  <img src="docs/kurulum/demo-en.gif" alt="NotchDisplay Overview" width="760" />
</p>

## What Is NotchDisplay?

NotchDisplay combines a **Dynamic Notch Hub** for macOS with a **cross-platform Eye-Comfort & Hardware Display Controller** for both macOS and Windows:

- **Dynamic Notch Control Center (macOS)**: Smoothly expands when you hover over the top-center notch (or drag files to the top edge), automatically follows your active display on multi-monitor setups, and gives instant access to **Media**, **Calendar**, **File Shelf + AirDrop**, and **Display & Eye Health** without switching windows.
- **Eye-Comfort White Dimming (macOS + Windows)**: Uses a **4-stage monotonic GPU LUT** to soften harsh white pages while keeping dark interfaces untouched and boosting text clarity via an S-curve — automatically pausing whenever **Adobe After Effects** or **Adobe Premiere Pro** is active.
- **Hardware DDC/CI, Monitor Rules & Studio Tools**: Native hardware brightness/contrast control for external monitors, automatic plug/unplug display rules, 25/5 Pomodoro focus timer, 20-20-20 eye rest reminders, 1-click `#HEX` color eyedropper, live **TR / EN** language switching, and **8 Color Themes** with **System / Light / Dark** appearance modes.

## Detailed Usage Guide

<p align="center">
  <img src="docs/kurulum/usage-en.gif" alt="How to Use NotchDisplay" width="760" />
</p>

### 1. Universal Media & Video Artwork Controls (macOS Notch)
- Hover or click the top notch and open the **Media** tab.
- Automatically detects and controls **Spotify**, **Apple Music**, and web media playing in **Chrome, Safari, Arc, Brave, Edge, Vivaldi, and Opera** — including **YouTube, YouTube Music, Facebook, Twitch, Netflix, Instagram, X, Vimeo, SoundCloud, TikTok, and Kick**.
- Displays real video thumbnails and album artwork alongside **Play / Pause**, **Next**, **Previous**, and quick app-open controls. Even when collapsed, the notch pill shows the active title.

### 2. Daily, Weekly & Monthly Calendar (macOS Notch)
- Open the **Calendar** tab inside the notch and grant one-time Calendar access (`EventKit`).
- Switch freely between **Daily**, **Weekly**, and **Monthly** views with period navigation (`<` / `>`), a **Today** shortcut, and event dot markers.
- Events with a meeting link display a 1-click **Join** button right inside the notch.

### 3. File Shelf, Drag & Drop & AirDrop (macOS Notch)
- Drag any files from Finder or your Desktop to the top-center notch — the **File Shelf** opens automatically.
- Hold multiple files temporarily, double-click to open, right-click to reveal in Finder, or click **AirDrop** to share them wirelessly.
- Drag files straight out of the notch into **After Effects**, **Premiere Pro**, **Mail**, **Slack**, or **Finder**.

### 4. Multi-Display Tracking, Positioning & Hover Sensitivity (macOS)
- Click the **Move (`✥`)** icon in the top-right corner of the expanded notch to choose **Follow Active Display (Auto)** (the notch automatically follows your cursor to a 2nd monitor), **External Preferred**, **Built-in Only**, or **Manual** screen placement, as well as **Left / Center / Right** alignment.
- Fine-tune **Hover Sensitivity** in **Settings → Menu & Notch** (or via quick presets in the notch menu): adjust open delay (`0–600 ms`), close delay (`150–1500 ms`), or switch to **Click Only** mode.
- Click the **Pin** icon to keep the notch open while working.

### 5. Automatic vs. Manual Monitor Rules (`Auto` / `Manual` Toggle, macOS)
- The **`● Auto` / `Manual`** button at the top-right of the Menu Bar popover controls the **external monitor automation engine** configured under **Settings → Rules**.
- **When `Auto` is active**: plugging in or unplugging an external monitor automatically applies your matching rule (MacBook & external Reference Mode or safe RGB ICC profile, brightness levels, audio output device & volume, and optional Night Shift toggle).
- **When `Manual` is active**: plug/unplug events do not trigger automatic changes; settings are applied only when you click **Apply** (`⌘R`) or adjust sliders manually.
- *Note: If you haven't created any rules under **Settings → Rules** yet, switching between Auto and Manual has no visible effect until a rule is added and a monitor is connected or disconnected.*

### 6. Eye Health Mode & White Dimming (macOS + Windows)
- Open **Eye Health Mode** (in the Notch, Menu Bar, or Windows window) and pick **Eye Health** or **Night / Reading** for 1-click comfort.
- Fine-tune all 5 per-monitor controls:
  - **White Dimming (`0–100%`)**: Softens bright whites without washing out dark interfaces.
  - **Overall Brightness Drop (`0` to `-50%`)**: Adds extra dimming on top of hardware brightness.
  - **Clarity (`0` to `+100%`)**: Applies a subtle S-curve to sharpen dark text and edges.
  - **Threshold (`45–90%`)**: Sets the brightness level where white roll-off begins.
  - **White Tint (`Cool / Neutral / Warm`)**: Adjusts bright whites toward a comfortable paper tone.
- **Creative-App Auto-Pause**: Enabled by default for **Adobe After Effects** and **Adobe Premiere Pro** so color grading stays 100% accurate.

### 7. Personalization & Studio Tools
- **Languages & Themes (macOS)**: Switch live between **Turkish (TR)** and **English (EN)** from the Notch, Menu Bar, or Settings; pick from **8 accent color themes** and **System / Light / Dark** appearance modes under **Settings → General**.
- **Pomodoro Timer (25 / 5 min)**: Start, pause, or reset focus sessions in the **Display & Eye** notch tab (macOS) or **Studio** tab (Windows).
- **Screen Color Eyedropper (macOS)**: Click **HEX** to sample any pixel on screen and copy its `#HEX` code straight to your clipboard.
- **20-20-20 Eye Rest Reminder**: Enable in Settings to get a gentle reminder every 20 minutes to look away for 20 seconds.

## Feature Matrix

| Feature | macOS (Native Swift/SwiftUI) | Windows (Electron + Win32 Native) |
| :--- | :---: | :---: |
| **Dynamic Notch Hub** (Hover Sensitivity, 2nd-Display Auto-Follow, Move & Pin) | Yes | Yes (5 tabs) |
| **Universal Media & Video Artwork** (Spotify, Apple Music, YouTube, Facebook, Twitch, Netflix & Browsers) | Yes | Yes (SMTC) |
| **Calendar Integration** (Daily / Weekly / Monthly Views + 1-Click Meeting Join) | Yes (`EventKit`) | — |
| **Drag & Drop File Shelf + AirDrop** | Yes | Yes (no AirDrop) |
| **Inline Notch HUD** (Brightness, Volume, Mute, Eye Rest) | Yes | — |
| **Eye Health Mode** (4-stage GPU LUT + 6 Presets + 5 Sliders) | Yes | Yes |
| **Hardware DDC/CI Brightness & Contrast** | Yes (`IOAVService`) | Yes (`dxva2.dll`) |
| **Monitor Plug/Unplug Automation Rules (`Auto` / `Manual`)** | Yes | — |
| **After Effects & Premiere Pro Auto-Pause** | Yes | Yes |
| **25/5 Pomodoro Timer & 20-20-20 Eye Rest** | Yes | Yes |
| **1-Click `#HEX` Screen Color Eyedropper** | Yes (`NSColorSampler`) | Yes (`EyeDropper`) |
| **Live TR / EN Switch, 8 Color Themes & System/Light/Dark Mode** | Yes | Yes |
| **Auto Reference Mode & Safe RGB ColorSync ICC Guard** | Yes | — |
| **Local-First & Zero Telemetry** | Yes | Yes |
| **Silent Background Auto-Update** (SHA-256 required, rollback-safe, installs when idle or on quit) | Yes | Yes |

## Download & Installation (Where Are the `.dmg` & `.exe` Files?)

Prebuilt installers (`.dmg` and `.exe`) are not inside the source code file list — download them from **[Releases](https://github.com/oerium/NotchDisplay/releases/latest)** on the right sidebar under **Assets**:

<p align="center">
  <a href="https://github.com/oerium/NotchDisplay/releases/latest">
    <img src="docs/kurulum/download-where-en.svg" alt="Where to download NotchDisplay .dmg and .exe files" width="780" />
  </a>
</p>

- **Direct Download Page:** [github.com/oerium/NotchDisplay/releases/latest](https://github.com/oerium/NotchDisplay/releases/latest)
- **macOS (Apple Silicon & Intel, macOS 14+):** `NotchDisplay-v1.0.0-macOS.dmg` *(recommended)* or `NotchDisplay-v1.0.0-macOS.zip`
- **Windows (10 / 11 x64):** `NotchDisplay-Setup-v1.0.0.exe` *(installer, recommended)* or `NotchDisplay-Portable-v1.0.0.exe` *(portable)*

> **Upgrading from Legacy `v3.x`:** Version numbering was reset to `v1.0.0` for the unified release. Existing `v3.x` installations will **not** auto-update to `v1.0.0` and require a one-time manual install from [Releases](https://github.com/oerium/NotchDisplay/releases/latest). Once `v1.0.0` is installed, future `v1.0.1+` updates auto-update normally.

### macOS (Apple Silicon & Intel / macOS 14+)

<p align="center">
  <img src="docs/kurulum/macos-install.svg" alt="macOS Installation" width="760" />
</p>

1. Download **`NotchDisplay-v1.0.0-macOS.dmg`** (or **`NotchDisplay-v1.0.0-macOS.zip`**) from **[Releases](https://github.com/oerium/NotchDisplay/releases/latest) → Assets**.
2. Drag **`NotchDisplay.app`** into `/Applications`.
3. On first launch, if macOS asks for confirmation, open **System Settings → Privacy & Security** and click **Open Anyway**.
4. *(Optional, for F1/F2 & F10–F12 media keys)* Open **System Settings → Privacy & Security → Accessibility** and add `/Applications/NotchDisplay.app`.

### Windows (Windows 10 / 11 x64)

<p align="center">
  <img src="docs/kurulum/windows-install.svg" alt="Windows Installation" width="760" />
</p>

1. Download **`NotchDisplay-Setup-v1.0.0.exe`** (installer) or **`NotchDisplay-Portable-v1.0.0.exe`** (portable, no installation) from **[Releases](https://github.com/oerium/NotchDisplay/releases/latest) → Assets**.
2. If Windows SmartScreen prompts on first run, click **More info → Run anyway**.
3. NotchDisplay runs quietly in your System Tray and restores linear gamma automatically on exit.

## Build from Source

### macOS
```bash
./kur.sh
```

### Windows
```powershell
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize+ /target:exe /out:windows\native\NotchDisplayHelper.exe windows\native\NotchDisplayHelper.cs
cd windows
npm install
npm run build:win
```

## Privacy & Security

- **Local-First & Zero Telemetry**: Zero analytics, zero tracking, zero accounts. All settings, monitor rules, and preferences stay strictly on your device. (When displaying thumbnails for active web videos or songs in the macOS Notch Media tab, NotchDisplay fetches public cover artwork metadata directly from oEmbed/iTunes/OpenGraph endpoints.)
- **Strict Sandboxing**: Windows Electron runs with `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, zero local HTTP ports, and argument-array native execution (`execFile`).
- **Color Accuracy Protection**: macOS validates ICC headers (ISO 15076-1) to allow only 3-channel RGB display profiles.

## License

MIT License — see [LICENSE](LICENSE).
