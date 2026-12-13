# Monitor Studio (Monitör Stüdyo)

**Eye-comfort white dimming, hardware DDC/CI brightness & contrast control, and smart creative-app color protection for macOS and Windows.**

[Türkçe Dokümantasyon (README.tr.md)](README.tr.md)

**Platform:** macOS (Apple Silicon, macOS 13+) & Windows (10 / 11 x64) | **Version:** `2.1.0` | **License:** MIT

<p align="center">
  <img src="docs/kurulum/demo-en.gif" alt="Monitor Studio Overview" width="760" />
</p>

## Why Monitor Studio?

Bright white backgrounds fatigue your eyes long before dark UI panels do. Monitor Studio uses a **4-stage monotonic GPU LUT** to soften harsh whites while preserving dark areas and boosting text clarity via an S-curve — and automatically pauses itself whenever you switch to **Adobe After Effects** or **Adobe Premiere Pro** so your color grading stays 100% accurate.

## How to Use

<p align="center">
  <img src="docs/kurulum/usage-en.gif" alt="How to Use Monitor Studio" width="760" />
</p>

1. **Open Quick Control**: Click the Prism icon in your macOS Menu Bar / Dock or Windows System Tray.
2. **Enable Eye Health Mode**: Open the **Eye Health Mode** tab and click **Apply Eye Health Mode** (or **Night / Reading** for darker screens), or fine-tune all 5 per-monitor sliders:
   - **White Dimming** (`0–100%`): Softens harsh bright whites without washing out dark UI panels.
   - **Overall Brightness Drop** (`0 to -50%`): Adds extra brightness reduction on top of hardware dimming.
   - **Clarity (Sharpness)** (`0 to +100%`): Applies a gentle S-curve to keep dark text and icons crisp.
   - **Threshold** (`45–90%`): Controls which luminance level white dimming starts at.
   - **White Tint** (`Cool / Neutral / Warm`): Tints only bright whites toward a comfortable paper tone.
3. **Automatic Creative-App Protection**: Leave **Auto-pause in After Effects & Premiere Pro** enabled — white dimming pauses instantly when either editor is frontmost and resumes automatically when you switch back.
4. **Hardware Brightness & Automation**: Drag the DDC/CI sliders for external monitors, enable the optional **20-20-20 Eye Rest Reminder**, and on macOS configure automatic monitor-connect rules (Reference Mode + ICC + Audio output).

## Key Features

| Feature | macOS (Native Swift/SwiftUI) | Windows (Electron + Win32 Native) |
| :--- | :---: | :---: |
| **Eye Health Mode** (4-stage GPU LUT: White Dimming, Clarity, Overall Dim, Threshold, Tint) | Yes | Yes |
| **6 Presets** (`Eye Health`, `Night / Reading`, `Crisp White`, `Soft Paper`, `Studio`, `Custom`) | Yes | Yes |
| **Hardware DDC/CI Brightness & Contrast** for external monitors | Yes (`IOAVService`) | Yes (`dxva2.dll`) |
| **Auto-Pause in Adobe After Effects & Premiere Pro** | Yes | Yes |
| **20-20-20 Eye Rest Reminder** | Yes (Non-activating HUD) | Yes (System Notification) |
| **Auto Reference Mode & Safe RGB ColorSync ICC Guard** | Yes | — |
| **CoreAudio + DDC Volume Control & Media Keys (F1/F2, F10–F12)** | Yes | — |
| **Menu Bar + Dock / System Tray Access** | Yes | Yes |
| **100% Local & Offline (Zero Telemetry)** | Yes | Yes |

## Installation

### macOS (Apple Silicon / macOS 13+)

<p align="center">
  <img src="docs/kurulum/macos-install.svg" alt="macOS Installation" width="760" />
</p>

1. Download **`MonitorStudyo-v2.1.0-macOS.dmg`** (or `.zip`) from the **Releases** section of this repository.
2. Drag **`Monitör Stüdyo.app`** into `/Applications`.
3. On first launch, if macOS asks for confirmation, open **System Settings → Privacy & Security** and click **Open Anyway**.
4. *(Optional, for F1/F2 & F10–F12 media keys)* Open **System Settings → Privacy & Security → Accessibility** and add `/Applications/Monitör Stüdyo.app`.

### Windows (Windows 10 / 11 x64)

<p align="center">
  <img src="docs/kurulum/windows-install.svg" alt="Windows Installation" width="760" />
</p>

1. Download either **`MonitorStudyo-Setup-v2.1.0.exe`** (installer) or **`MonitorStudyo-Portable-v2.1.0.exe`** (no installation required) from the **Releases** section of this repository.
2. If Windows SmartScreen prompts on first run, click **More info → Run anyway**.
3. Monitor Studio runs quietly in your System Tray and restores linear gamma automatically when you quit.

## Build from Source

### macOS
```bash
./kur.sh
```

### Windows
```powershell
# 1. Compile native Win32 DDC/CI + Gamma helper
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize+ /target:exe /out:windows\native\MonitorStudyoHelper.exe windows\native\MonitorStudyoHelper.cs

# 2. Build Setup.exe and Portable.exe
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
