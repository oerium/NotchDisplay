# Monitor Studio (Monitör Stüdyo)

**Dynamic Notch Hub (Shelf + Inline HUD + Pomodoro + Color Eyedropper), eye-comfort white dimming, hardware DDC/CI brightness & contrast control, and Adobe AE/Premiere auto-pause for macOS and Windows.**

[Türkçe Dokümantasyon (README.tr.md)](README.tr.md)

**Platform:** macOS (Apple Silicon, macOS 13+) & Windows (10 / 11 x64) | **Version:** `3.0.0` | **License:** MIT

<p align="center">
  <img src="docs/kurulum/demo-en.gif" alt="Monitor Studio v3.0 Overview" width="760" />
</p>

## What's New in v3.0 — Dynamic Notch Hub + Studio Suite

- **Dynamic Notch Hub (macOS)**: Hover over the top-center MacBook notch (or top-center pill on external displays) to smoothly expand an interactive control center inspired by open-source Dynamic Island workflows — with 3 live tabs (**Monitor & Eye**, **File Shelf**, **Studio Tools**) and pin support.
- **Drag & Drop File Shelf**: Drag files to the top notch to hold them temporarily, then drag them straight into After Effects, Premiere Pro, Mail, or Finder.
- **Inline Notch HUD**: Brightness (`F1/F2`), Volume (`F10–F12`), Mute, and 20-20-20 Eye Rest alerts animate cleanly inside the top-center notch pill.
- **Studio Tools (macOS + Windows)**: Built-in **25/5 Pomodoro Focus Timer**, live Clock & Battery glance, and 1-click **Screen Color Eyedropper** (macOS `NSColorSampler` → instant `#HEX` copy).

## How to Use

<p align="center">
  <img src="docs/kurulum/usage-en.gif" alt="How to Use Monitor Studio" width="760" />
</p>

1. **Hover the Top Notch (macOS) or Open Menu Bar / Dock / Windows Tray**: Access monitors, Eye Health presets, File Shelf, and Studio Tools in one gesture.
2. **Activate Eye Health Mode**: Choose **Eye Health** or **Night / Reading** in one click, or fine-tune all 5 per-monitor sliders (**White Dimming**, **Overall Brightness Drop**, **Clarity S-Curve**, **Threshold**, **White Tint**).
3. **Drag Files onto the Notch Shelf**: Drop any files onto the top notch while editing and drag them back out into Premiere Pro, After Effects, or Finder anytime.
4. **Automatic Creative-App Protection**: **After Effects** and **Premiere Pro** automatically pause white dimming for 100% accurate color grading, then resume seamlessly in every other app.

## Key Features

| Feature | macOS (Native Swift/SwiftUI) | Windows (Electron + Win32 Native) |
| :--- | :---: | :---: |
| **Dynamic Notch Hub** (Hover/Drag Expand + Inline HUD + Pin) | Yes | — |
| **Drag & Drop File Shelf** (Temporary File Holding Area) | Yes | — |
| **Studio Tools** (25/5 Pomodoro Focus Timer + 1-Click `#HEX` Eyedropper) | Yes | Pomodoro |
| **Eye Health Mode** (4-stage GPU LUT: White Dimming, Clarity, Overall Dim, Threshold, Tint) | Yes | Yes |
| **Hardware DDC/CI Brightness & Contrast** for external monitors | Yes (`IOAVService`) | Yes (`dxva2.dll`) |
| **Auto-Pause in Adobe After Effects & Premiere Pro** | Yes | Yes |
| **20-20-20 Eye Rest Reminder** | Yes (Notch HUD) | Yes (System Notification) |
| **Auto Reference Mode & Safe RGB ColorSync ICC Guard** | Yes | — |
| **CoreAudio + DDC Volume Control & Media Keys (F1/F2, F10–F12)** | Yes | — |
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

1. Download either **`MonitorStudyo-Setup-v3.0.0.exe`** (installer) or **`MonitorStudyo-Portable-v3.0.0.exe`** (no installation required) from the **Releases** section of this repository.
2. If Windows SmartScreen prompts on first run, click **More info → Run anyway**.
3. Monitor Studio runs quietly in your System Tray and restores linear gamma automatically when you quit.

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
- **Strict Sandboxing**: Windows Electron shell runs with `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, zero local HTTP servers, and invokes the native Win32 helper strictly via argument arrays (`execFile`).
- **Color Accuracy Protection**: macOS filters out non-RGB ICC profiles (`GRAY`, `CMYK`, `Lab`, `XYZ`, `prtr`) using ISO 15076-1 header validation.

## License

MIT License — see [LICENSE](LICENSE).
