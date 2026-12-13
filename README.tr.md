# Monitör Stüdyo

**Dinamik Çentik Merkezi (Dosya Rafı + Çentik İçi HUD + Pomodoro + Renk Seçici), göz sağlığı beyaz kısma, donanım DDC/CI parlaklık & kontrast kontrolü ve Adobe AE/Premiere otomatik renk koruması — macOS ve Windows için.**

[English Documentation (README.md)](README.md)

**Platform:** macOS (Apple Silicon, macOS 13+) ve Windows (10 / 11 x64) | **Sürüm:** `3.0.0` | **Lisans:** MIT

<p align="center">
  <img src="docs/kurulum/demo-tr.gif" alt="Monitör Stüdyo v3.0 Tanıtım" width="760" />
</p>

## v3.0 Yenilikleri — Dinamik Çentik Merkezi + Stüdyo Araçları

- **Dinamik Çentik Merkezi (macOS)**: İmleci ekranın üst-orta çentik bölgesine götürdüğünde akıcı animasyonla açılan 3 sekmeli (**Ekran & Göz**, **Dosya Rafı**, **Stüdyo**) ve sabitlenebilir kontrol merkezi.
- **Sürükle-Bırak Dosya Rafı (Shelf)**: Dosyaları ekranın üst çentiğine sürükleyip geçici olarak rafa bırak; kurgu yaparken doğrudan After Effects, Premiere Pro, Mail veya Finder'a sürükle.
- **Çentik İçi HUD**: Parlaklık (`F1/F2`), Ses (`F10–F12`), Sessiz ve 20-20-20 Göz Dinlendirme bildirimleri doğrudan üst çentik kapsülü içinde gösterilir.
- **Stüdyo Araçları (macOS + Windows)**: Dahili **25/5 Pomodoro Odak Sayacı**, canlı Saat & Pil göstergesi ve tek tıkla ekrandan `#HEX` kopyalayan **Renk Seçici** (`NSColorSampler`).

## Nasıl Kullanılır?

<p align="center">
  <img src="docs/kurulum/usage-tr.gif" alt="Monitör Stüdyo Nasıl Kullanılır" width="760" />
</p>

1. **Üst Çentiğe Gel (macOS) veya Menü Çubuğu / Dock / Sistem Tepsisinden Aç**: Tek hareketle tüm ekranlara, Göz Sağlığı profillerine, Dosya Rafı'na ve Stüdyo araçlarına ulaş.
2. **Göz Sağlığı Modunu Aç**: Tek tıkla **Göz Sağlığı** veya **Gece / Okuma** seç ya da her ekran için 5 kaydırıcıyı (**Beyaz Kısma**, **Parlaklık Düşüşü**, **Netlik S-Eğrisi**, **Kısma Eşiği**, **Beyaz Tonu**) özelleştir.
3. **Dosya Rafı'nı Kullan**: Sık kullandığın video, görsel veya belgeleri üst çentiğe sürükle; işin bitince doğrudan Premiere Pro / After Effects / Finder içine bırak.
4. **Otomatik Kurgu Koruması**: **After Effects** ve **Premiere Pro** öne geldiğinde beyaz kısma anında durur, diğer tüm uygulamalara dönünce otomatik devam eder.

## Öne Çıkan Özellikler

| Özellik | macOS (Yerel Swift/SwiftUI) | Windows (Electron + Win32 Yerel) |
| :--- | :---: | :---: |
| **Dinamik Çentik Merkezi** (Hover/Sürükleme ile Açılma + Çentik İçi HUD + Sabitleme) | Evet | — |
| **Sürükle-Bırak Dosya Rafı (Shelf)** | Evet | — |
| **Stüdyo Araçları** (25/5 Pomodoro Sayacı + Tek Tık `#HEX` Renk Seçici) | Evet | Pomodoro |
| **Göz Sağlığı İçin Uygun Mod** (Beyaz Kısma, Parlaklık Düşüşü, Netlik, Eşik, Beyaz Tonu) | Evet | Evet |
| **Harici Monitör Donanım DDC/CI Parlaklık & Kontrast** | Evet (`IOAVService`) | Evet (`dxva2.dll`) |
| **After Effects & Premiere Pro Otomatik Duraklatma** | Evet | Evet |
| **20-20-20 Göz Dinlendirme Hatırlatıcısı** | Evet (Çentik HUD) | Evet (Sistem Bildirimi) |
| **Otomatik Referans Modu & Güvenli RGB ColorSync ICC Koruması** | Evet | — |
| **CoreAudio + DDC Ses Kontrolü ve Medya Tuşları (F1/F2, F10–F12)** | Evet | — |
| **%100 Yerel ve Çevrimdışı (Sıfır Veri Paylaşımı)** | Evet | Evet |

## Kurulum

### macOS (Apple Silicon / macOS 13+)

<p align="center">
  <img src="docs/kurulum/macos-install-tr.svg" alt="macOS Kurulumu" width="760" />
</p>

1. Bu deponun **Releases** bölümünden **`MonitorStudyo-v3.0.0-macOS.dmg`** (veya `.zip`) dosyasını indirin.
2. **`Monitör Stüdyo.app`** uygulamasını `/Applications` klasörüne sürükleyin.
3. İlk açılışta macOS onay isterse **Sistem Ayarları → Gizlilik ve Güvenlik** ekranından **Yine de Aç** seçeneğini kullanın.
4. *(İsteğe bağlı, F1/F2 ve F10–F12 medya tuşları için)* Uygulama kapalıyken **Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik** ekranından `/Applications/Monitör Stüdyo.app` dosyasını ekleyip açın.

### Windows (Windows 10 / 11 x64)

<p align="center">
  <img src="docs/kurulum/windows-install-tr.svg" alt="Windows Kurulumu" width="760" />
</p>

1. Bu deponun **Releases** bölümünden **`MonitorStudyo-Setup-v3.0.0.exe`** (kurulumlu) veya **`MonitorStudyo-Portable-v3.0.0.exe`** (kurulumsuz taşınabilir) dosyasını indirin.
2. Windows SmartScreen uyarısı çıkarsa **Ek bilgi → Yine de çalıştır** seçeneğini kullanın.
3. Uygulama sistem tepsisinde hafifçe çalışır ve çıkışta ekran gamasını otomatik sıfırlar.

## Kaynak Koddan Derleme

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

## Gizlilik ve Güvenlik

- **%100 Yerel**: Hiçbir veri toplanmaz, sunucuya gönderilmez.
- **Sıkı Yalıtım**: Windows Electron kabuğu `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true` ile çalışır; yerel HTTP portu açmaz ve Win32 yardımcısını yalnızca argüman dizisiyle (`execFile`) çağırır.
- **Renk Güvenliği**: macOS tarafında ISO 15076-1 başlık doğrulaması ile `GRAY`, `CMYK`, `Lab`, `XYZ` ve `prtr` profilleri otomatik engellenir.

## Lisans

MIT Lisansı — ayrıntılar için [LICENSE](LICENSE).
