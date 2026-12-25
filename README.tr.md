# NotchDisplay

**Dinamik Çentik Merkezi (Uyarlanabilir MacBook Donanım Çentiği Düzenleri, Evrensel Medya & Video Kapak Görseli, Günlük/Haftalık/Aylık Takvim, AirDrop Dosya Rafı, Çentik İçi HUD, Pomodoro & Renk Seçici), Göz Sağlığı Beyaz Kısma, Donanım DDC/CI Parlaklık & Kontrast Kontrolü, Otomatik Monitör Kuralları ve Adobe AE/Premiere Otomatik Renk Koruması — macOS ve Windows için.**

[🇹🇷 Türkçe Rehber](README.tr.md) · [🇬🇧 English Guide](README.md) · [⬇️ Son Sürümü İndir / Download Latest (.dmg & .exe)](https://github.com/oerium/NotchDisplay/releases/latest)

**Platform:** macOS (Apple Silicon & Intel, macOS 14+) ve Windows (10 / 11 x64) | **Sürüm:** `3.5.1` | **Lisans:** MIT

<p align="center">
  <img src="docs/kurulum/v351-yenilikler.svg" alt="NotchDisplay v3.5.1 Yenilikleri" width="760" />
</p>

## `v3.5.1` Yenilikleri

- **Ekran Bazlı Göz Sağlığı & Renk Koruması Seçici:** Çentik içinden doğrudan **Tüm Ekranlar** veya tek bir monitör için Göz Sağlığı / Gece filtresini yönetin; After Effects ve Premiere Pro'da duraklatma durumunu anında görün.
- **Çoklu Çentik Formları & Görünürlük Ayarı:** Klasik, Kapsül, Kompakt ve Yüzen çentik formları; **Sabit Görünür**, **Üzerine Gelince Aç** veya **Oynatma Olunca Göster** seçenekleri.
- **Çentik Arkasında Kalmayan Bildirimler & Akıcı Animasyonlar:** Bildirimler çentiğin arkasında gizlenmeden okunaklı kalır; animasyon gecikmeleri giderildi.
- **Kararlı Medya İleri/Geri & Ses Tuşları + Koşullu Güncelleme:** Medya ve ses tuşlarının kararlılığı artırıldı; Güncelleme düğmesi yalnızca yeni sürüm bulunduğunda görünür.

<p align="center">
  <img src="docs/kurulum/demo-tr.gif" alt="NotchDisplay Tanıtım" width="760" />
</p>

## NotchDisplay Nedir?

NotchDisplay, macOS için geliştirilmiş **Dinamik Çentik Merkezi** ile hem macOS hem Windows için **Göz Sağlığı ve Donanım Ekran Kontrolü**nü tek hafif uygulamada birleştirir:

- **Dinamik Çentik Merkezi (macOS)**: İmleci üst-orta çentiğe götürdüğünde (veya ekranın üstüne dosya sürüklediğinde) akıcı animasyonla açılır, çift ekran kurulumlarında aktif ekranı otomatik takip eder ve pencere değiştirmeden **Medya**, **Takvim**, **Dosya Rafı + AirDrop** ve **Ekran & Göz** kontrollerine anında erişim sağlar.
- **Göz Sağlığı Beyaz Kısma (macOS + Windows)**: **4 aşamalı monotonik GPU LUT** ile koyu arayüzlere dokunmadan yalnızca göz alan parlak beyazları yumuşatır, S-eğrisiyle metin netliğini artırır ve **Adobe After Effects** veya **Adobe Premiere Pro** öne geldiğinde otomatik olarak duraklatılır.
- **Donanım DDC/CI, Monitör Kuralları ve Stüdyo Araçları**: Harici monitörlerde gerçek donanım parlaklık/kontrast kontrolü, monitör tak/çıkar otomasyon kuralları, 25/5 Pomodoro odak sayacı, 20-20-20 göz dinlendirme hatırlatıcısı, tek tıkla `#HEX` renk seçici, canlı **TR / EN** dil geçişi ve **8 Renk Teması + Sistem/Açık/Koyu** görünüm modu.

## Ayrıntılı Kullanım Rehberi

<p align="center">
  <img src="docs/kurulum/usage-tr.gif" alt="NotchDisplay Nasıl Kullanılır" width="760" />
</p>

### 1. Evrensel Medya ve Video Kapak Kontrolü (macOS Çentik)
- Üst çentiğin üzerine gel veya tıkla ve **Medya** sekmesini aç.
- **Spotify**, **Apple Music** ile birlikte **Chrome, Safari, Arc, Brave, Edge, Vivaldi ve Opera** tarayıcılarında oynayan **YouTube, YouTube Music, Facebook, Twitch, Netflix, Instagram, X, Vimeo, SoundCloud, TikTok ve Kick** içeriklerini otomatik algılar.
- Oynayan videonun veya parçanın gerçek kapak görselini gösterir; doğrudan çentik üzerinden **Oynat / Duraklat**, **Sonraki**, **Önceki** ve hızlı uygulama açma kontrollerini sunar. Çentik kapalıyken bile çalan içerik özet olarak görünür.

### 2. Günlük, Haftalık ve Aylık Takvim (macOS Çentik)
- Çentik içindeki **Takvim** sekmesini açıp tek seferlik Takvim izni (`EventKit`) ver.
- **Günlük**, **Haftalık** ve **Aylık** görünümler arasında tek tıkla geçiş yap; `<` / `>` ile dönemler arasında gez, **Bugün** tuşuyla anında bugüne dön ve etkinlik noktalarını gör.
- Toplantı bağlantısı içeren etkinliklerde doğrudan çentik içinden tek tıkla **Katıl** butonunu kullan.

### 3. Dosya Rafı, Sürükle-Bırak ve AirDrop (macOS Çentik)
- Finder'dan veya Masaüstü'nden istediğin dosyaları ekranın üst-orta çentiğine sürükle — **Dosya Rafı** otomatik açılır.
- Birden fazla dosyayı geçici olarak rafta tut, çift tıklayarak aç, sağ tıkla Finder'da göster veya tek tıkla **AirDrop** ile paylaş.
- Raftaki dosyaları doğrudan **After Effects**, **Premiere Pro**, **Mail**, **Slack** veya **Finder** içine sürükleyip taşı.

### 4. Çift Ekran Takibi, Konumlandırma ve Çentik Hassasiyeti (macOS)
- Açık çentiğin sağ üstündeki **Taşıma (`✥`)** ikonuna tıklayarak **Aktif Ekranı Takip Et (Otomatik)** (imlecin hangi ekrandaysa çentik o monitöre taşınır), **Harici Ekran Öncelikli**, **Sadece Dahili Ekran** veya **Manuel** ekran modunu seç; çentiği **Sola / Ortaya / Sağa** hizala.
- **Ayarlar → Menü & Çentik** altından (veya çentik menüsündeki hızlı önayarlardan) **Çentik Hassasiyetini** ayarla: açılma gecikmesi (`0–600 ms`), kapanma gecikmesi (`150–1500 ms`) veya **Yalnızca Tıklamayla Aç** modu.
- Çalışırken çentiği açık tutmak için **Sabitle (Pin)** ikonuna bas.

### 5. Otomatik / Manuel Monitör Kuralları (macOS)
- Menü çubuğu penceresinin sağ üstündeki **`● Otomatik` / `Manuel`** düğmesi, **Ayarlar → Kurallar** bölümünde tanımlanan **harici monitör otomasyon motorunu** açıp kapatır.
- **`Otomatik` açıkken**: Harici bir monitör taktığında veya çıkardığında eşleşen kural otomatik devreye girer (MacBook ve harici monitör Referans Modu / güvenli RGB ICC profili, parlaklık düzeyleri, ses çıkış cihazı & ses seviyesi ve isteğe bağlı Night Shift kapatma).
- **`Manuel` açıkken**: Monitör tak/çıkar olaylarında otomatik değişiklik yapılmaz; ayarlar yalnızca **Uygula** (`⌘R`) tuşuna bastığında veya kaydırıcıları elle değiştirdiğinde uygulanır.
- *Not: **Ayarlar → Kurallar** altında henüz kural tanımlamadıysan veya monitör takıp çıkarmıyorsan, Otomatik/Manuel geçişi anlık görünür bir değişiklik yapmaz.*

### 6. Göz Sağlığı Modu ve Beyaz Kısma (macOS + Windows)
- **Göz Sağlığı** sekmesinden tek tıkla **Göz Sağlığı** veya **Gece / Okuma** profilini seç.
- Her ekran için 5 kaydırıcıyı dilediğin gibi özelleştir:
  - **Beyaz Kısma (`%0–%100`)**: Koyu alanları bozmadan yalnızca parlak beyazları yumuşatır.
  - **Parlaklık Düşüşü (`%0` – `-%50`)**: Donanım parlaklığına ek olarak genel parlaklığı azaltır.
  - **Netlik (`%0` – `+%100`)**: Yumuşak S-eğrisiyle koyu metin ve kenarları keskinleştirir.
  - **Kısma Eşiği (`%45–%90`)**: Beyaz kısmanın başlayacağı parlaklık eşiğini belirler.
  - **Beyaz Tonu (`Serin / Nötr / Sıcak`)**: Parlak beyazları göz yormayan kağıt tonuna dengeler.
- **Kurgu Uygulaması Otomatik Duraklatma**: **Adobe After Effects** ve **Adobe Premiere Pro** için varsayılan olarak açıktır; renk düzenlemede %100 doğruluk korunur.

### 7. Kişiselleştirme ve Stüdyo Araçları
- **Dil ve Renk Temaları (macOS)**: Çentik, Menü Çubuğu veya Ayarlar'dan canlı **Türkçe (TR) / İngilizce (EN)** geçişi yap; **Ayarlar → Genel** bölümünden **8 vurgu rengi teması** ve **Sistem / Açık / Koyu** görünüm modu seç.
- **Pomodoro Sayacı (25 / 5 dk)**: macOS'ta **Ekran & Göz** çentik sekmesinden, Windows'ta **Stüdyo** sekmesinden başlatıp duraklatabilirsin.
- **Ekran Renk Seçici (macOS)**: **HEX** butonuna basıp ekrandaki herhangi bir piksele tıkladığında `#HEX` renk kodu otomatik panoya kopyalanır.
- **20-20-20 Göz Dinlendirme**: Ayarlar'dan açıldığında her 20 dakikada bir 20 saniye uzağa bakman için nazik uyarı verir.

## Özellik Karşılaştırması

| Özellik | macOS (Yerel Swift/SwiftUI) | Windows (Electron + Win32 Yerel) |
| :--- | :---: | :---: |
| **Dinamik Çentik Merkezi** (Hassasiyet Ayarı, Çift Ekran Otomatik Takip, Taşıma & Sabitleme) | Evet | — |
| **Evrensel Medya & Video Kapağı** (Spotify, Apple Music, YouTube, Facebook, Twitch, Netflix & Tarayıcılar) | Evet | — |
| **Takvim Entegrasyonu** (Günlük / Haftalık / Aylık Görünüm + Tek Tık Toplantıya Katıl) | Evet (`EventKit`) | — |
| **Sürükle-Bırak Dosya Rafı + AirDrop** | Evet | — |
| **Çentik İçi HUD** (Parlaklık, Ses, Sessiz, Göz Dinlendirme) | Evet | — |
| **Göz Sağlığı Modu** (4 Aşamalı GPU LUT + 6 Profil + 5 Kaydırıcı) | Evet | Evet |
| **Harici Monitör Donanım DDC/CI Parlaklık & Kontrast** | Evet (`IOAVService`) | Evet (`dxva2.dll`) |
| **Monitör Tak/Çıkar Otomasyon Kuralları (`Otomatik` / `Manuel`)** | Evet | — |
| **After Effects & Premiere Pro Otomatik Duraklatma** | Evet | Evet |
| **25/5 Pomodoro Sayacı & 20-20-20 Göz Dinlendirme** | Evet | Evet |
| **Tek Tık `#HEX` Ekran Renk Seçici** | Evet (`NSColorSampler`) | — |
| **Canlı TR / EN Dil Geçişi, 8 Renk Teması & Sistem/Açık/Koyu Mod** | Evet | — |
| **Otomatik Referans Modu & Güvenli RGB ColorSync ICC Koruması** | Evet | — |
| **Yerel Odaklı ve Sıfır Telemetri** | Evet | Evet |

## İndirme ve Kurulum (`.dmg` ve `.exe` Dosyaları Nerede?)

Kurulum dosyaları (`.dmg` ve `.exe`) kaynak kod listesinde yer almaz; GitHub sayfasının sağındaki **[Releases (Sürümler)](https://github.com/oerium/NotchDisplay/releases/latest)** bölümünde **Assets** başlığı altında paylaşılır:

<p align="center">
  <a href="https://github.com/oerium/NotchDisplay/releases/latest">
    <img src="docs/kurulum/download-where-tr.svg" alt="NotchDisplay .dmg ve .exe dosyaları nerede?" width="780" />
  </a>
</p>

- **Doğrudan İndirme Sayfası:** [github.com/oerium/NotchDisplay/releases/latest](https://github.com/oerium/NotchDisplay/releases/latest)
- **macOS (Apple Silicon & Intel, macOS 14+):** `NotchDisplay-v3.5.1-macOS.dmg` *(önerilen)* veya `NotchDisplay-v3.5.1-macOS.zip`
- **Windows (10 / 11 x64):** `NotchDisplay-Setup-v3.5.1.exe` *(kurulumlu, önerilen)* veya `NotchDisplay-Portable-v3.5.1.exe` *(kurulumsuz)*

### macOS (Apple Silicon & Intel / macOS 14+)

<p align="center">
  <img src="docs/kurulum/macos-install-tr.svg" alt="macOS Kurulumu" width="760" />
</p>

1. **[Releases](https://github.com/oerium/NotchDisplay/releases/latest) → Assets** bölümünden **`NotchDisplay-v3.5.1-macOS.dmg`** (veya **`NotchDisplay-v3.5.1-macOS.zip`**) dosyasını indirin.
2. **`NotchDisplay.app`** uygulamasını `/Applications` klasörüne sürükleyin.
3. İlk açılışta macOS onay isterse **Sistem Ayarları → Gizlilik ve Güvenlik** ekranından **Yine de Aç** seçeneğini kullanın.
4. *(İsteğe bağlı, F1/F2 ve F10–F12 medya tuşları için)* Uygulama kapalıyken **Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik** ekranından `/Applications/NotchDisplay.app` dosyasını ekleyip açın.

### Windows (Windows 10 / 11 x64)

<p align="center">
  <img src="docs/kurulum/windows-install-tr.svg" alt="Windows Kurulumu" width="760" />
</p>

1. **[Releases](https://github.com/oerium/NotchDisplay/releases/latest) → Assets** bölümünden **`NotchDisplay-Setup-v3.5.1.exe`** (kurulumlu) veya **`NotchDisplay-Portable-v3.5.1.exe`** (kurulumsuz taşınabilir) dosyasını indirin.
2. Windows SmartScreen uyarısı çıkarsa **Ek bilgi → Yine de çalıştır** seçeneğini kullanın.
3. Uygulama sistem tepsisinde hafifçe çalışır ve çıkışta ekran gamasını otomatik sıfırlar.

## Kaynak Koddan Derleme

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

## Gizlilik ve Güvenlik

- **Yerel Odaklı ve Sıfır Telemetri**: Hiçbir kullanım verisi, analitik veya hesap bilgisi toplanmaz; tüm ayarlar ve kurallar yalnızca cihazınızda saklanır. (macOS Çentik Medya sekmesinde aktif tarayıcı videosu veya şarkı kapağı gösterilirken yalnızca herkese açık kapak görseli/oEmbed bilgisi çekilir.)
- **Sıkı Yalıtım**: Windows Electron kabuğu `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true` ile çalışır; yerel HTTP portu açmaz ve Win32 yardımcısını yalnızca argüman dizisiyle (`execFile`) çağırır.
- **Renk Güvenliği**: macOS tarafında ISO 15076-1 başlık doğrulaması ile yalnızca 3 kanallı RGB ekran profillerine izin verilir.

## Lisans

MIT Lisansı — ayrıntılar için [LICENSE](LICENSE).
