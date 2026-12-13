# Monitör Stüdyo

**macOS ve Windows için göz sağlığı beyaz kısma, donanım DDC/CI parlaklık & kontrast kontrolü ve video kurgu uygulamalarında otomatik renk koruması.**

[English Documentation (README.md)](README.md)

**Platform:** macOS (Apple Silicon, macOS 13+) ve Windows (10 / 11 x64) | **Sürüm:** `2.1.0` | **Lisans:** MIT

<p align="center">
  <img src="docs/kurulum/demo.gif" alt="Monitör Stüdyo Tanıtım" width="760" />
</p>

## Neden Monitör Stüdyo?

Parlak beyaz sayfalar koyu arayüzlerden çok önce gözleri yorar. Monitör Stüdyo, **4 aşamalı monotonik GPU LUT** kullanarak koyu alanlara dokunmadan yalnızca göz alan beyazları yumuşatır, S-eğrisiyle metin ve kenar netliğini artırır ve **Adobe After Effects** veya **Adobe Premiere Pro** öne geldiğinde renk doğruluğu için otomatik olarak duraklatılır.

## Öne Çıkan Özellikler

| Özellik | macOS (Yerel Swift/SwiftUI) | Windows (Electron + Win32 Yerel) |
| :--- | :---: | :---: |
| **Göz Sağlığı İçin Uygun Mod** (Beyaz Kısma, Parlaklık Düşüşü, Netlik, Eşik, Beyaz Tonu) | Evet | Evet |
| **6 Hazır Profil** (`Göz Sağlığı`, `Gece / Okuma`, `Net Beyaz`, `Yumuşak Kağıt`, `Stüdyo`, `Özel`) | Evet | Evet |
| **Harici Monitör Donanım DDC/CI Parlaklık & Kontrast** | Evet (`IOAVService`) | Evet (`dxva2.dll`) |
| **After Effects & Premiere Pro Otomatik Duraklatma** | Evet | Evet |
| **20-20-20 Göz Dinlendirme Hatırlatıcısı** | Evet (Odak çalmayan HUD) | Evet (Sistem Bildirimi) |
| **Otomatik Referans Modu & Güvenli RGB ColorSync ICC Koruması** | Evet | — |
| **CoreAudio + DDC Ses Kontrolü ve Medya Tuşları (F1/F2, F10–F12)** | Evet | — |
| **Menü Çubuğu + Dock / Sistem Tepsisi Erişimi** | Evet | Evet |
| **%100 Yerel ve Çevrimdışı (Sıfır Veri Paylaşımı)** | Evet | Evet |

## Kurulum

### macOS (Apple Silicon / macOS 13+)

<p align="center">
  <img src="docs/kurulum/macos-install.svg" alt="macOS Kurulumu" width="760" />
</p>

1. Bu deponun **Releases** bölümünden **`MonitorStudyo-v2.1.0-macOS.dmg`** (veya `.zip`) dosyasını indirin.
2. **`Monitör Stüdyo.app`** uygulamasını `/Applications` klasörüne sürükleyin.
3. İlk açılışta macOS onay isterse **Sistem Ayarları → Gizlilik ve Güvenlik** ekranından **Yine de Aç** seçeneğini kullanın.
4. *(İsteğe bağlı, F1/F2 ve F10–F12 medya tuşları için)* Uygulama kapalıyken **Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik** ekranından `/Applications/Monitör Stüdyo.app` dosyasını ekleyip açın.

### Windows (Windows 10 / 11 x64)

<p align="center">
  <img src="docs/kurulum/windows-install.svg" alt="Windows Kurulumu" width="760" />
</p>

1. Bu deponun **Releases** bölümünden **`MonitorStudyo-Setup-v2.1.0.exe`** (kurulumlu) veya **`MonitorStudyo-Portable-v2.1.0.exe`** (kurulumsuz taşınabilir) dosyasını indirin.
2. Windows SmartScreen uyarısı çıkarsa **Ek bilgi → Yine de çalıştır** seçeneğini kullanın.
3. Uygulama sistem tepsisinde hafifçe çalışır ve çıkışta ekran gamasını otomatik sıfırlar.

## Kaynak Koddan Derleme

### macOS
```bash
./kur.sh
```

### Windows
```powershell
# 1. Yerel Win32 DDC/CI + Gamma yardımcısını derle
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize+ /target:exe /out:windows\native\MonitorStudyoHelper.exe windows\native\MonitorStudyoHelper.cs

# 2. Setup.exe ve Portable.exe paketlerini üret
cd windows
npm install
npm run build:win
```

## Gizlilik ve Güvenlik

- **%100 Yerel**: Hiçbir veri toplanmaz, sunucuya gönderilmez.
- **Sıkı Yalıtım**: Windows Electron kabuğu `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true` ile çalışır; yerel HTTP portu açmaz ve Win32 yardımcısını yalnızca argüman dizisiyle (`execFile`) çağırır.
- **Renk Güvenliği**: macOS tarafında ISO 15076-1 başlık doğrulaması ile `GRAY`, `CMYK`, `Lab`, `XYZ` ve `prtr` profilleri otomatik engellenir.

## Lisans

MIT Lisansı — ayrıntılar için [LICENSE](LICENSE).
