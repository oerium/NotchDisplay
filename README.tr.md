# Monitör Stüdyo

**Dinamik Çentik Merkezi (Medya, Takvim, AirDrop Dosya Rafı, Çentik İçi HUD, Pomodoro & Renk Seçici), Göz Sağlığı Beyaz Kısma, Donanım DDC/CI Parlaklık & Kontrast Kontrolü ve Adobe AE/Premiere Otomatik Renk Koruması — macOS ve Windows için.**

[English Documentation (README.md)](README.md)

**Platform:** macOS (Apple Silicon, macOS 13+) ve Windows (10 / 11 x64) | **Sürüm:** `3.0.0` | **Lisans:** MIT

<p align="center">
  <img src="docs/kurulum/demo-tr.gif" alt="Monitör Stüdyo v3.0 Tanıtım" width="760" />
</p>

## Monitör Stüdyo Nedir?

Monitör Stüdyo, macOS için geliştirilmiş **Dinamik Çentik Merkezi** ile hem macOS hem Windows için **Göz Sağlığı ve Donanım Ekran Kontrolü**nü tek hafif uygulamada birleştirir:

- **Dinamik Çentik Merkezi (macOS)**: İmleci üst-orta çentiğe götürdüğünde (veya ekranın üstüne dosya sürüklediğinde) akıcı animasyonla açılır; pencere değiştirmeden **Medya**, **Takvim**, **Dosya Rafı + AirDrop** ve **Ekran & Göz** kontrollerine anında erişim sağlar.
- **Göz Sağlığı Beyaz Kısma (macOS + Windows)**: **4 aşamalı monotonik GPU LUT** ile koyu arayüzlere dokunmadan yalnızca göz alan parlak beyazları yumuşatır, S-eğrisiyle metin netliğini artırır ve **Adobe After Effects** veya **Adobe Premiere Pro** öne geldiğinde otomatik olarak duraklatılır.
- **Donanım DDC/CI ve Stüdyo Araçları**: Harici monitörlerde gerçek donanım parlaklık/kontrast kontrolü, 25/5 Pomodoro odak sayacı, 20-20-20 göz dinlendirme hatırlatıcısı ve tek tıkla `#HEX` renk seçici.

## Ayrıntılı Kullanım Rehberi

<p align="center">
  <img src="docs/kurulum/usage-tr.gif" alt="Monitör Stüdyo Nasıl Kullanılır" width="760" />
</p>

### 1. Medya ve Playlist Kontrolü (macOS Çentik)
- Üst çentiğin üzerine gel veya tıkla ve **Medya** sekmesini aç.
- **Spotify**, **Apple Music** veya sistem medyasında çalan parça adını, sanatçıyı ve albüm kapağını canlı olarak gör.
- Doğrudan çentik üzerinden **Oynat / Duraklat**, **Sonraki** ve **Önceki** parçaya geç veya **Müzik Uygulamasını Aç** butonuyla playlistlerine ulaş. Çentik kapalıyken bile çalan parça özet olarak görünür.

### 2. Takvim Etkinlikleri (macOS Çentik)
- Çentik içindeki **Takvim** sekmesini açıp tek seferlik Takvim izni ver.
- Önümüzdeki 3 güne ait etkinlikleri saat ve takvim rengiyle birlikte çentikte takip et.
- Toplantı bağlantısı içeren etkinliklerde doğrudan çentik içinden tek tıkla **Katıl** butonunu kullan.

### 3. Dosya Rafı, Sürükle-Bırak ve AirDrop (macOS Çentik)
- Finder'dan veya Masaüstü'nden istediğin dosyaları ekranın üst-orta çentiğine sürükle — **Dosya Rafı** otomatik açılır.
- Birden fazla dosyayı geçici olarak rafta tut, çift tıklayarak aç, sağ tıkla Finder'da göster veya tek tıkla **AirDrop** ile paylaş.
- Raftaki dosyaları doğrudan **After Effects**, **Premiere Pro**, **Mail** veya **Finder** içine sürükleyip taşı.

### 4. Çentiği Taşıma ve Ekran Değiştirme (macOS)
- Açık çentiğin sağ üstündeki **Taşıma** ikonuna tıklayarak çentiği **Sola**, **Ortaya** veya **Sağa** kaydır ya da **Sonraki Ekrana Taşı** seçeneğiyle harici monitörüne al.
- Çalışırken çentiği açık tutmak için **Sabitle (Pin)** ikonuna bas; çentiği veya çentik içi HUD'u dilediğinde **Ayarlar → Menü** sekmesinden açıp kapatabilirsin.

### 5. Göz Sağlığı Modu ve Beyaz Kısma (macOS + Windows)
- **Göz Sağlığı** sekmesinden tek tıkla **Göz Sağlığı** veya **Gece / Okuma** profilini seç.
- Her ekran için 5 kaydırıcıyı dilediğin gibi özelleştir:
  - **Beyaz Kısma (`%0–%100`)**: Koyu alanları bozmadan yalnızca parlak beyazları yumuşatır.
  - **Parlaklık Düşüşü (`%0` – `-%50`)**: Donanım parlaklığına ek olarak genel parlaklığı azaltır.
  - **Netlik (`%0` – `+%100`)**: Yumuşak S-eğrisiyle koyu metin ve kenarları keskinleştirir.
  - **Kısma Eşiği (`%45–%90`)**: Beyaz kısmanın başlayacağı parlaklık eşiğini belirler.
  - **Beyaz Tonu (`Serin / Nötr / Sıcak`)**: Parlak beyazları göz yormayan kağıt tonuna dengeler.
- **Kurgu Uygulaması Otomatik Duraklatma**: **Adobe After Effects** ve **Adobe Premiere Pro** için varsayılan olarak açıktır; renk düzenlemede %100 doğruluk korunur.

### 6. Stüdyo Araçları (Pomodoro, Renk Seçici ve 20-20-20)
- **Pomodoro Sayacı (25 / 5 dk)**: macOS'ta **Ekran & Göz** çentik sekmesinden, Windows'ta **Stüdyo** sekmesinden başlatıp duraklatabilirsin.
- **Ekran Renk Seçici (macOS)**: **HEX** butonuna basıp ekrandaki herhangi bir piksele tıkladığında `#HEX` renk kodu otomatik panoya kopyalanır.
- **20-20-20 Göz Dinlendirme**: Ayarlar'dan açıldığında her 20 dakikada bir 20 saniye uzağa bakman için nazik uyarı verir.

## Özellik Karşılaştırması

| Özellik | macOS (Yerel Swift/SwiftUI) | Windows (Electron + Win32 Yerel) |
| :--- | :---: | :---: |
| **Dinamik Çentik Merkezi** (Hover/Sürükle, Sola/Sağa/Ekrana Taşıma, Sabitleme) | Evet | — |
| **Medya & Playlist Kontrolü** (Çalan Parça, Kapak, Oynat/Duraklat/Geç) | Evet | — |
| **Takvim Entegrasyonu** (3 Günlük Etkinlikler + Tek Tık Toplantıya Katıl) | Evet (`EventKit`) | — |
| **Sürükle-Bırak Dosya Rafı + AirDrop** | Evet | — |
| **Çentik İçi HUD** (Parlaklık, Ses, Sessiz, Göz Dinlendirme) | Evet | — |
| **Göz Sağlığı Modu** (4 Aşamalı GPU LUT + 6 Profil + 5 Kaydırıcı) | Evet | Evet |
| **Harici Monitör Donanım DDC/CI Parlaklık & Kontrast** | Evet (`IOAVService`) | Evet (`dxva2.dll`) |
| **After Effects & Premiere Pro Otomatik Duraklatma** | Evet | Evet |
| **25/5 Pomodoro Sayacı & 20-20-20 Göz Dinlendirme** | Evet | Evet |
| **Tek Tık `#HEX` Ekran Renk Seçici** | Evet (`NSColorSampler`) | — |
| **Otomatik Referans Modu & Güvenli RGB ColorSync ICC Koruması** | Evet | — |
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

1. **Releases** bölümünden **`MonitorStudyo-Setup-v3.0.0.exe`** (kurulumlu) veya **`MonitorStudyo-Portable-v3.0.0.exe`** (kurulumsuz taşınabilir) dosyasını indirin.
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
- **Renk Güvenliği**: macOS tarafında ISO 15076-1 başlık doğrulaması ile yalnızca 3 kanallı RGB ekran profillerine izin verilir.

## Lisans

MIT Lisansı — ayrıntılar için [LICENSE](LICENSE).
