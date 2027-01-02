'use strict';

const ACCENT_THEMES = [
  { id: 'emerald', tr: 'Zümrüt', en: 'Emerald', c1: '#33d99e', c2: '#0fb880' },
  { id: 'ocean', tr: 'Okyanus', en: 'Ocean', c1: '#38bdf8', c2: '#0da6e8' },
  { id: 'violet', tr: 'Gece Moru', en: 'Violet', c1: '#a68cfa', c2: '#8c5cf5' },
  { id: 'coral', tr: 'Mercan', en: 'Coral', c1: '#fa913d', c2: '#fa7317' },
  { id: 'rose', tr: 'Gül', en: 'Rose', c1: '#f573b5', c2: '#ed4799' },
  { id: 'amber', tr: 'Kehribar', en: 'Amber', c1: '#facc14', c2: '#ebb308' },
  { id: 'ruby', tr: 'Yakut', en: 'Ruby', c1: '#f77070', c2: '#f04545' },
  { id: 'slate', tr: 'Grafit', en: 'Slate', c1: '#94a3b8', c2: '#63738c' }
];

const I18N = {
  tr: {
    tabGeneral: 'Genel', tabEyeHealth: 'Göz Sağlığı', tabRules: 'Kurallar', tabNotch: 'Menü & Çentik',
    tabDisplays: 'Ekranlar', tabSupport: 'Çökme & Destek', tabAbout: 'Hakkında',
    secAppearance: 'Görünüm ve Renk Teması', appearanceMode: 'Görünüm Modu', modeSystem: 'Sistem', modeLight: 'Açık', modeDark: 'Koyu', accentColor: 'Vurgu Rengi',
    generalSettings: 'Genel Ayarlar', languageLabel: 'Arayüz Dili / Language', launchAtLogin: 'Windows başlangıcında arka planda otomatik çalıştır', autoUpdate: 'Güncellemeleri arka planda otomatik indir ve kur',
    pomodoroTitle: 'Odak & Pomodoro Sayacı (25 / 5 dk)', pomodoroDesc: 'Uzun kurgu ve okuma seanslarında düzenli mola ver.',
    start: 'Başlat', pause: 'Duraklat', reset: 'Sıfırla',
    eyeHealthTitle: 'Göz Sağlığı İçin Uygun Mod',
    eyeHealthDesc: 'Parlak beyazları güçlü şekilde kısarken metin ve kenar netliğini S-eğrisiyle artırır. After Effects ve Premiere Pro aktifken otomatik duraklatılır.',
    applyEyeHealth: 'Göz Sağlığı Modu', applyNight: 'Gece / Okuma', applyCrisp: 'Canlı Beyaz', applyPaper: 'Yumuşak Kağıt',
    applyStudio: 'Stüdyo', applyGaming: 'Oyun', applyCode: 'Kod & Okuma', disableAll: 'Kapat',
    smartRulesTitle: 'Akıllı İstisnalar & Göz Dinlendirme',
    pauseCreativeLabel: 'After Effects, Premiere Pro, Photoshop, Resolve ve tasarım uygulamalarında orijinal renkleri koru',
    eyeRestLabel: "20-20-20 Göz Dinlendirme Hatırlatıcısı (her 20 dk'da 20 sn uzağa bak)", test: 'Test Et',
    studioToolsTitle: 'Stüdyo & Kurgu Araçları',
    editingModeLabel: 'Kurgu Modu (Orijinal renkleri koru — beyaz yumuşatma ve mola uyarılarını tek tuşla duraklat)',
    batteryThermalLabel: 'Pil & Sıcaklık Uyarısı (düşük pil ve donanım ısınma bildirimi)',
    lowBatteryThresholdLabel: 'Eşik:',
    renderIndicatorLabel: 'Render / Yoğun İşlem Göstergesi (gerçek ilerleme varsa %, yoksa dürüst işlem durumu)',
    rulesTitle: 'Uygulamaya Özel Otomatik Kurallar',
    rulesDesc: 'Belirli bir uygulama ön plana geçtiğinde Beyaz Kısma otomatik duraklatılır veya seçtiğin mod uygulanır.',
    ruleDisable: "Beyaz Kısma'yı Duraklat", addRule: '+ Ekle',
    notchTitle: 'Dinamik Çentik & Çoklu Ekran',
    notchDesc: 'Ekranın üst ortasında duran akıllı kapsül. Üzerine geldiğinde genişleyerek medya, takvim, dosya rafı ve ekran kontrollerine tek tıkla erişim sunar.',
    notchEnableLabel: "Dinamik Çentik Merkezi'ni (Medya + Takvim + Dosya Rafı + Ekran) etkinleştir",
    notchScreenModeLabel: 'Çentik Ekran Konumu',
    modeFollowActive: 'Aktif Ekranı Takip Et (Otomatik)',
    modeExternalFirst: 'Harici Ekran Öncelikli',
    modePrimaryOnly: 'Sadece Ana Ekran',
    modeManualDisplay: 'Manuel Ekran Seçimi',
    notchDisplayLabel: 'Manuel Ekran',
    notchVisualStyleLabel: 'Çentik Görünüm Stili',
    styleAmbientGlow: 'A — Ortam Işıltılı (Ambient Glow)',
    styleSpinningVinyl: 'B — Dönen Plak (Spinning Vinyl)',
    styleCinematicWings: 'C — Sinematik Çift Kanat',
    styleMinimal: 'D — Minimal Kapsül',
    notchPosLabel: 'Çentik Hizalaması',
    posTopLeft: 'Üst Sol',
    posTopCenter: 'Üst Orta',
    posTopRight: 'Üst Sağ',
    posBottomCenter: 'Alt Orta',
    notchHeightLabel: 'Kapalı Yükseklik',
    notchWidthLabel: 'Kapalı Genişlik',
    notchOpacityLabel: 'Cam Şeffaflığı',
    notchExpandLabel: 'Fare üzerine gelince çentiği otomatik aç (kapalıysa sadece tıklayınca açılır)',
    notchOpenDelayLabel: 'Açılma Hassasiyeti (Gecikme)',
    notchCloseDelayLabel: 'Kapanma Gecikmesi',
    notchPinLabel: 'Çentiği her zaman açık (sabit) tut',
    notchHUDLabel: 'Parlaklık ve ses göstergesini (HUD) Çentik içinde göster',
    showTaskbarLabel: 'Görev çubuğunda uygulama simgesini göster (kapalıyken arka planda sistem tepsisi ve çentikten çalışır)',
    menuPrefsTitle: 'Hızlı Kontrol Paneli Öğeleri',
    menuShowBrightness: 'Parlaklık kaydırıcısı',
    menuShowContrast: 'Kontrast kaydırıcısı',
    menuShowVolume: 'Ses kartı',
    menuShowProfile: 'Renk Profili seçicisi',
    menuShowPct: 'Yüzde değerlerini göster',
    menuSnapSliders: 'Kaydırıcıları %5 adımlara mıknatısla',
    screenshotShelfTitle: 'Ekran Görüntüsü Askısı',
    screenshotShelfEnable: 'Ekran görüntüsü alınca üst şeritte askıda göster (Win+Shift+S / PrintScreen)',
    screenshotShelfDuration: 'Ekranda Kalma Süresi',
    screenshotShelfMax: 'Askıdaki Maksimum Kart',
    screenshotShelfTest: 'Askıyı Göster / Test Et',
    notchTabsTitle: 'Çentikte Gösterilecek Sekmeler',
    refProfilesTitle: 'Renk Profili & Referans Modları',
    connectedDisplays: 'Bağlı Ekranlar', refresh: 'Yenile',
    brightness: 'Parlaklık (DDC)', contrast: 'Kontrast (DDC)', refreshRate: 'Yenileme (Hz)', rotation: 'Döndürme', setPrimary: 'Ana Ekran Yap', primaryBadge: 'Ana Ekran',
    whiteDim: 'Beyaz Kısma', overallDim: 'Parlaklık Düşüşü', clarity: 'Netlik (Keskinlik)', threshold: 'Kısma Eşiği', warmth: 'Beyaz Tonu', active: 'Aktif',
    updatesTitle: 'Uygulama Güncellemeleri', updatesSub: 'GitHub Releases üzerinden SHA-256 doğrulamalı otomatik güncelleme kontrolü.', checkUpdates: 'Güncellemeleri Kontrol Et',
    feedbackTitle: 'Geri Bildirim & Çökme Raporu', systemHealthy: 'Sistem Stabil',
    feedbackDesc: 'Kişisel yollar otomatik maskelenir. Hata veya önerini aşağıya yazıp tek tıkla raporlayabilirsin.',
    feedbackNoteLabel: 'Geri Bildirim / Hata Açıklaması',
    exportLog: 'Log Dışa Aktar (.txt)', copySummary: 'Sistem & Hata Özetini Kopyala', sendFeedback: "GitHub'da Hata / Çökme Bildir",
    upToDate: 'En güncel sürümü kullanıyorsun.', updateAvailable: 'Yeni sürüm hazır: v', updateError: 'Güncelleme kontrol edilemedi.',
    pausedBanner: ' aktif — renk doğruluğu için Beyaz Kısma geçici olarak duraklatıldı.'
  },
  en: {
    tabGeneral: 'General', tabEyeHealth: 'Eye Comfort', tabRules: 'Rules', tabNotch: 'Menu & Notch',
    tabDisplays: 'Displays', tabSupport: 'Support', tabAbout: 'About',
    secAppearance: 'Appearance & Color Theme', appearanceMode: 'Appearance Mode', modeSystem: 'System', modeLight: 'Light', modeDark: 'Dark', accentColor: 'Accent Color',
    generalSettings: 'General Settings', languageLabel: 'Language / Arayüz Dili', launchAtLogin: 'Launch automatically in background at Windows login', autoUpdate: 'Download and install updates automatically in the background',
    pomodoroTitle: 'Focus & Pomodoro Timer (25 / 5 min)', pomodoroDesc: 'Take structured breaks during long editing and reading sessions.',
    start: 'Start', pause: 'Pause', reset: 'Reset',
    eyeHealthTitle: 'Eye Health Comfort Mode',
    eyeHealthDesc: 'Softens bright whites while boosting text clarity via an S-curve LUT. Automatically pauses when After Effects or Premiere Pro is active.',
    applyEyeHealth: 'Eye Health', applyNight: 'Night / Reading', applyCrisp: 'Crisp White', applyPaper: 'Soft Paper',
    applyStudio: 'Studio', applyGaming: 'Gaming', applyCode: 'Code & Reading', disableAll: 'Disable',
    smartRulesTitle: 'Smart Exclusions & Eye Rest',
    pauseCreativeLabel: 'Preserve original colors in After Effects, Premiere Pro, Photoshop, Resolve & creative apps',
    eyeRestLabel: '20-20-20 Eye Rest Reminder (look 6m away for 20s every 20 min)', test: 'Test',
    studioToolsTitle: 'Studio & Editing Tools',
    editingModeLabel: 'Studio Mode (Preserve original colors — pause white softening & eye-rest alerts in one click)',
    batteryThermalLabel: 'Battery & Thermal Alerts (low battery and hardware thermal notifications)',
    lowBatteryThresholdLabel: 'Threshold:',
    renderIndicatorLabel: 'Render / Heavy Task Indicator (real % if available, otherwise honest process status)',
    rulesTitle: 'App-Specific Automation Rules',
    rulesDesc: 'Automatically pause White Dimming or apply a preset when a specific app becomes active.',
    ruleDisable: 'Pause White Dimming', addRule: '+ Add',
    notchTitle: 'Dynamic Notch & Multi-Display',
    notchDesc: 'Smart capsule at the top-center of your display. Expands on hover for media, calendar, file shelf, and display controls.',
    notchEnableLabel: 'Enable Dynamic Notch Hub (Media + Calendar + File Shelf + Display)',
    notchScreenModeLabel: 'Notch Screen Placement',
    modeFollowActive: 'Follow Active Display (Auto)',
    modeExternalFirst: 'External Display Preferred',
    modePrimaryOnly: 'Primary Display Only',
    modeManualDisplay: 'Manual Display Selection',
    notchDisplayLabel: 'Manual Display',
    notchVisualStyleLabel: 'Notch Visual Style',
    styleAmbientGlow: 'A — Ambient Glow',
    styleSpinningVinyl: 'B — Spinning Vinyl',
    styleCinematicWings: 'C — Cinematic Wings',
    styleMinimal: 'D — Minimal Pill',
    notchPosLabel: 'Notch Alignment',
    posTopLeft: 'Top Left',
    posTopCenter: 'Top Center',
    posTopRight: 'Top Right',
    posBottomCenter: 'Bottom Center',
    notchHeightLabel: 'Collapsed Height',
    notchWidthLabel: 'Collapsed Width',
    notchOpacityLabel: 'Glass Opacity',
    notchExpandLabel: 'Auto-open notch on hover (when off, opens on click only)',
    notchOpenDelayLabel: 'Open Sensitivity (Delay)',
    notchCloseDelayLabel: 'Close Delay',
    notchPinLabel: 'Keep notch always expanded (pinned)',
    notchHUDLabel: 'Show brightness & volume HUD inside Notch',
    showTaskbarLabel: 'Show app icon on Taskbar (when off, runs in background via tray & notch)',
    menuPrefsTitle: 'Quick Control Popover Items',
    menuShowBrightness: 'Brightness slider',
    menuShowContrast: 'Contrast slider',
    menuShowVolume: 'Sound card',
    menuShowProfile: 'Color Profile picker',
    menuShowPct: 'Show percentage values',
    menuSnapSliders: 'Snap sliders to 5% steps',
    screenshotShelfTitle: 'Screenshot Clothesline',
    screenshotShelfEnable: 'Show recent screenshots on top clothesline (Win+Shift+S / PrintScreen)',
    screenshotShelfDuration: 'Display Duration',
    screenshotShelfMax: 'Max Hanging Cards',
    screenshotShelfTest: 'Show / Test Clothesline',
    notchTabsTitle: 'Visible Notch Tabs',
    refProfilesTitle: 'Color Profile & Reference Modes',
    connectedDisplays: 'Connected Displays', refresh: 'Refresh',
    brightness: 'Brightness (DDC)', contrast: 'Contrast (DDC)', refreshRate: 'Refresh (Hz)', rotation: 'Rotation', setPrimary: 'Set as Main', primaryBadge: 'Main',
    whiteDim: 'White Dimming', overallDim: 'Overall Dimming', clarity: 'Clarity', threshold: 'Threshold', warmth: 'White Tint', active: 'Enabled',
    updatesTitle: 'App Updates', updatesSub: 'SHA-256 verified automatic update checks via GitHub Releases.', checkUpdates: 'Check for Updates',
    feedbackTitle: 'Feedback & Crash Report', systemHealthy: 'System Healthy',
    feedbackDesc: 'Personal paths are automatically masked. Write your bug or suggestion below and report in one click.',
    feedbackNoteLabel: 'Feedback / Bug Description',
    exportLog: 'Export Log (.txt)', copySummary: 'Copy System Summary', sendFeedback: 'Report on GitHub',
    upToDate: 'You are on the latest version.', updateAvailable: 'New version ready: v', updateError: 'Could not check for updates.',
    pausedBanner: ' is active — White Dimming is temporarily paused for color accuracy.'
  }
};

let displays = [];
let config = { language: 'tr', appearanceMode: 'system', accentTheme: 'ocean', rules: [], profiles: {} };
let gammaStatusMap = {};
let studioStateCache = {};
let undoableDevices = new Set();
let appVersion = '1.0.0';
const prefersDark = window.matchMedia('(prefers-color-scheme: dark)');

const t = (key) => (I18N[config.language] || I18N.tr)[key] || key;
const esc = (s) => String(s || '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
function debounce(fn, wait) {
  let timer = null;
  return (...args) => {
    if (timer) clearTimeout(timer);
    timer = setTimeout(() => { timer = null; fn(...args); }, wait);
  };
}

function applyTheme() {
  const mode = config.appearanceMode || 'system';
  const resolved = mode === 'system' ? (prefersDark.matches ? 'dark' : 'light') : mode;
  document.documentElement.setAttribute('data-theme', resolved);
  document.documentElement.setAttribute('data-accent', config.accentTheme || 'ocean');
}
prefersDark.addEventListener('change', applyTheme);

function applyI18n() {
  document.querySelectorAll('[data-i18n]').forEach((el) => {
    const k = el.getAttribute('data-i18n');
    const v = t(k);
    if (v) el.textContent = v;
  });
  document.getElementById('supportVerBadge').textContent = `v${appVersion}`;
  document.getElementById('aboutVersionLine').textContent = config.language === 'en'
    ? `Version v${appVersion} — Dynamic Notch & Monitor Control`
    : `Sürüm v${appVersion} — Dinamik Çentik & Monitör Kontrolü`;
}

function renderAccentGrid() {
  const isEn = config.language === 'en';
  document.getElementById('accentGrid').innerHTML = ACCENT_THEMES.map((th) => {
    const sel = (config.accentTheme || 'ocean') === th.id;
    return `
      <button type="button" class="accent-card ${sel ? 'selected' : ''}" data-accent-id="${th.id}">
        <span class="accent-dot" style="background:linear-gradient(135deg,${th.c1},${th.c2})">${sel ? '✓' : ''}</span>
        <span class="accent-name">${esc(isEn ? th.en : th.tr)}</span>
      </button>
    `;
  }).join('');
}

function renderRules() {
  const listEl = document.getElementById('rulesList');
  const rules = config.rules || [];
  if (!rules.length) {
    listEl.innerHTML = `<div class="glass-card muted">—</div>`;
    return;
  }
  const actionLabels = {
    disable: t('ruleDisable'), eyeHealth: t('applyEyeHealth'), codeReading: t('applyCode'),
    nightReading: t('applyNight'), studio: t('applyStudio'), gaming: t('applyGaming')
  };
  listEl.innerHTML = rules.map((r) => `
    <div class="rule-item">
      <label class="toggle-row">
        <input type="checkbox" data-rule-toggle="${esc(r.id)}" ${r.enabled ? 'checked' : ''} />
        <div>
          <div style="font-weight:600">${esc(r.appName)}</div>
          <div class="muted">${esc(r.processName)}.exe → ${esc(actionLabels[r.action] || r.action)}</div>
        </div>
      </label>
      <button class="btn-danger sm" data-rule-del="${esc(r.id)}">✕</button>
    </div>
  `).join('');
}

function renderDisplays() {
  const wrap = document.getElementById('displaysList');
  if (!displays.length) {
    wrap.innerHTML = `<div class="glass-card muted">Ekran bulunamadı / No displays detected.</div>`;
    return;
  }
  wrap.innerHTML = displays.map((d, idx) => {
    const hz = d.refreshRateHz ?? d.refreshRate ?? 60;
    const rates = (Array.isArray(d.availableRefreshRates) && d.availableRefreshRates.length)
      ? d.availableRefreshRates
      : (Array.isArray(d.supportedRates) && d.supportedRates.length ? d.supportedRates : [hz]);
    const rot = d.rotationDegrees ?? d.rotation ?? 0;
    const isDDC = Boolean(d.supportsDDC ?? d.ddcSupported);
    return `
    <div class="glass-card">
      <div class="toggle-between" style="margin-bottom:8px;">
        <div>
          <div style="font-weight:700;font-size:14px;">${esc(d.name || d.deviceName)}</div>
          <div class="muted">${d.width || 0}×${d.height || 0} · ${hz} Hz · ${isDDC ? 'DDC/CI' : 'GPU LUT'}</div>
        </div>
        ${d.isPrimary ? `<span class="ver-badge">${esc(t('primaryBadge'))}</span>` : `<button class="btn-ghost sm" data-primary="${esc(d.deviceName)}">${esc(t('setPrimary'))}</button>`}
      </div>
      ${isDDC ? `
        <div class="slider-row">
          <span>${esc(t('brightness'))}</span>
          <input type="range" min="0" max="100" value="${d.brightness ?? 70}" data-ddc-b="${idx}" />
          <span class="val-mono">${d.brightness ?? 70}%</span>
        </div>
        <div class="slider-row">
          <span>${esc(t('contrast'))}</span>
          <input type="range" min="0" max="100" value="${d.contrast ?? 50}" data-ddc-c="${idx}" />
          <span class="val-mono">${d.contrast ?? 50}%</span>
        </div>
      ` : ''}
      <div class="btn-row" style="margin-top:10px;">
        <select class="glass-select" data-hz="${esc(d.deviceName)}">
          ${rates.map((r) => `<option value="${r}" ${r === hz ? 'selected' : ''}>${r} Hz</option>`).join('')}
        </select>
        <select class="glass-select" data-rot="${esc(d.deviceName)}">
          ${[0, 90, 180, 270].map((deg) => `<option value="${deg}" ${deg === rot ? 'selected' : ''}>${deg}°</option>`).join('')}
        </select>
      </div>
    </div>
  `;
  }).join('');
}

function renderEyeHealthMonitors() {
  const wrap = document.getElementById('eyeHealthMonitors');
  if (!displays.length) { wrap.innerHTML = ''; return; }
  const isTR = config.language !== 'en';
  wrap.innerHTML = displays.map((d) => {
    const p = config.profiles[d.deviceName] || { enabled: false, strength: 0.72, overallDim: 0.22, clarity: 0.65, threshold: 0.56, warmth: 0.22 };
    const st = gammaStatusMap[d.deviceName] || (p.enabled ? 'applied' : 'off');
    const hdrWarn = (p.enabled && st === 'blocked_hdr')
      ? `<div style="margin:6px 0;padding:6px 9px;border-radius:8px;background:rgba(245,158,11,0.16);color:#f59e0b;font-size:11.5px;">⚠ ${isTR ? 'Windows HDR veya Otomatik Renk Yönetimi bu ekranda gama değişimini engelliyor; ayar şu an uygulanamıyor.' : 'Windows HDR or Auto Color Management blocks gamma changes on this display; setting is not currently applied.'}</div>`
      : '';
    const pausedNote = (p.enabled && st === 'suspended')
      ? `<span style="font-size:11px;color:#f59e0b;margin-right:6px;">(${isTR ? 'Duraklatıldı' : 'Paused'})</span>`
      : '';
    const undoBtn = undoableDevices.has(d.deviceName)
      ? `<button type="button" class="btn-ghost sm" data-p-undo="${esc(d.deviceName)}" aria-label="${isTR ? 'Önceki ayara geri dön' : 'Undo last change'}">↺ ${isTR ? 'Geri Al' : 'Undo'}</button>`
      : '';
    const strPct = Math.round((p.strength ?? 0.72) * 100);
    return `
      <div class="glass-card" data-prof-dev="${esc(d.deviceName)}">
        <div class="toggle-between">
          <strong>${esc(d.name || d.deviceName)}</strong>
          <div style="display:flex;align-items:center;gap:8px;">
            ${pausedNote}
            ${undoBtn}
            <label class="toggle-row"><input type="checkbox" data-p-en="${esc(d.deviceName)}" ${p.enabled ? 'checked' : ''} aria-label="${esc(d.name || d.deviceName)} ${esc(t('active'))}" /><span>${esc(t('active'))}</span></label>
          </div>
        </div>
        ${hdrWarn}
        <div class="slider-row">
          <span>${esc(t('whiteDim'))}</span>
          <div style="display:flex;align-items:center;gap:5px;flex:1;">
            <button type="button" class="btn-ghost sm" data-p-step="-5" aria-label="${isTR ? 'Beyaz yumuşatmayı %5 azalt' : 'Decrease white softening by 5%'}" style="padding:2px 7px;">−</button>
            <input type="range" min="0" max="100" value="${strPct}" data-p-key="strength" aria-label="${esc(t('whiteDim'))}" style="flex:1;" />
            <button type="button" class="btn-ghost sm" data-p-step="5" aria-label="${isTR ? 'Beyaz yumuşatmayı %5 artır' : 'Increase white softening by 5%'}" style="padding:2px 7px;">+</button>
          </div>
          <span class="val-mono">${strPct}%</span>
        </div>
        <div class="slider-row"><span>${esc(t('overallDim'))}</span><input type="range" min="0" max="50" value="${Math.round(Math.min(0.5, p.overallDim ?? 0.22) * 100)}" data-p-key="overallDim" aria-label="${esc(t('overallDim'))}" /><span class="val-mono">${Math.round((p.overallDim ?? 0.22) * 100)}%</span></div>
        <div class="slider-row"><span>${esc(t('clarity'))}</span><input type="range" min="0" max="100" value="${Math.round((p.clarity ?? 0.65) * 100)}" data-p-key="clarity" aria-label="${esc(t('clarity'))}" /><span class="val-mono">${Math.round((p.clarity ?? 0.65) * 100)}%</span></div>
        <div class="slider-row"><span>${esc(t('warmth'))}</span><input type="range" min="-100" max="100" value="${Math.round((p.warmth ?? 0.22) * 100)}" data-p-key="warmth" aria-label="${esc(t('warmth'))}" /><span class="val-mono">${Math.round((p.warmth ?? 0.22) * 100)}%</span></div>
        <div class="slider-row"><span>${esc(t('threshold'))}</span><input type="range" min="30" max="95" value="${Math.round((p.threshold ?? 0.56) * 100)}" data-p-key="threshold" aria-label="${esc(t('threshold'))}" /><span class="val-mono">${Math.round((p.threshold ?? 0.56) * 100)}%</span></div>
      </div>
    `;
  }).join('');
}

function renderStudioStatus() {
  const isTR = config.language !== 'en';
  const batEl = document.getElementById('studioBatteryStatus');
  const renEl = document.getElementById('studioRenderStatus');
  if (batEl) {
    const st = studioStateCache || {};
    let batTxt = st.hasBattery && typeof st.batteryPercent === 'number'
      ? (isTR ? `Pil: %${st.batteryPercent}${st.isCharging ? ' (Şarjda)' : ''}` : `Battery: ${st.batteryPercent}%${st.isCharging ? ' (Charging)' : ''}`)
      : (isTR ? 'Masaüstü güç (pil yok)' : 'Desktop power (no battery)');
    let thmTxt = st.thermalAvailable && typeof st.thermalCelsius === 'number'
      ? (isTR ? ` · ACPI Termal Bölge: ${st.thermalCelsius.toFixed(1)}°C` : ` · ACPI Thermal Zone: ${st.thermalCelsius.toFixed(1)}°C`)
      : (isTR ? ' · Sıcaklık: Ölçülemiyor' : ' · Thermal: Unavailable');
    batEl.textContent = batTxt + thmTxt;
  }
  if (renEl) {
    const st = studioStateCache || {};
    if (st.renderActive) {
      const m = String(Math.floor((st.renderElapsedSeconds || 0) / 60)).padStart(2, '0');
      const s = String((st.renderElapsedSeconds || 0) % 60).padStart(2, '0');
      renEl.textContent = typeof st.renderProgressPercent === 'number'
        ? (isTR ? `${st.renderAppName} · İlerleme %${st.renderProgressPercent} (${m}:${s})` : `${st.renderAppName} · Progress ${st.renderProgressPercent}% (${m}:${s})`)
        : (isTR ? `${st.renderAppName} · İşlem aktif (${m}:${s})` : `${st.renderAppName} · Process active (${m}:${s})`);
    } else {
      renEl.textContent = isTR ? 'Aktif render/dışa aktarım algılanmadı' : 'No active render/export detected';
    }
  }
}

function syncFormControls() {
  applyTheme();
  applyI18n();
  renderAccentGrid();
  renderRules();
  renderDisplays();
  renderEyeHealthMonitors();

  document.querySelectorAll('#appearanceSeg button').forEach((b) => {
    b.classList.toggle('active', b.getAttribute('data-val') === (config.appearanceMode || 'system'));
  });
  document.getElementById('selLanguage').value = config.language || 'tr';
  document.getElementById('chkLaunchAtLogin').checked = config.launchAtLogin !== false;
  const chkAU = document.getElementById('chkAutoUpdate');
  if (chkAU) chkAU.checked = config.autoUpdateEnabled !== false;
  document.getElementById('chkPauseCreative').checked = config.pauseInCreativeApps !== false;
  document.getElementById('chkEyeRest').checked = !!config.eyeRestReminderEnabled;
  const chkEM = document.getElementById('chkEditingMode');
  if (chkEM) chkEM.checked = !!config.editingModeEnabled;
  const chkBT = document.getElementById('chkBatteryThermal');
  if (chkBT) chkBT.checked = config.batteryThermalAlertsEnabled !== false;
  const numThr = document.getElementById('numLowBatteryThreshold');
  if (numThr) numThr.value = String(config.lowBatteryThreshold ?? 20);
  const chkRI = document.getElementById('chkRenderIndicator');
  if (chkRI) chkRI.checked = config.renderIndicatorEnabled !== false;
  renderStudioStatus();
  document.getElementById('chkNotchHub').checked = config.notchHubEnabled !== false;
  document.getElementById('chkNotchAutoExpand').checked = config.notchAutoExpand !== false;
  document.getElementById('chkNotchPinned').checked = !!config.notchPinned;
  document.getElementById('chkNotchHUD').checked = config.notchHUDEnabled !== false;
  document.getElementById('chkShowTaskbarIcon').checked = !!config.showTaskbarIcon;

  const screenMode = config.notchScreenMode || 'followActive';
  const selScreenMode = document.getElementById('selNotchScreenMode');
  if (selScreenMode) selScreenMode.value = screenMode;
  const rowManual = document.getElementById('rowManualDisplay');
  if (rowManual) rowManual.style.display = screenMode === 'manual' ? '' : 'none';

  const selStyle = document.getElementById('selNotchVisualStyle');
  if (selStyle) selStyle.value = config.notchVisualStyle || 'cinematicWings';
  const selForm = document.getElementById('selNotchShapeForm');
  if (selForm) selForm.value = config.notchShapeForm || 'classic';
  const selMode = document.getElementById('selNotchDisplayMode');
  if (selMode) selMode.value = config.notchDisplayMode || 'alwaysVisible';

  const pos = config.notchPosition || 'top-center';
  document.querySelectorAll('#notchPosSeg button').forEach((b) => {
    b.classList.toggle('active', b.getAttribute('data-val') === pos);
  });

  const selDisp = document.getElementById('selNotchDisplay');
  if (selDisp) {
    const opts = displays.length
      ? displays.map((d, i) => `<option value="${i}" ${i === (Number(config.notchDisplayIndex) || 0) ? 'selected' : ''}>${esc(d.name || d.deviceName)}${d.isPrimary ? ' (Ana)' : ''}</option>`).join('')
      : '<option value="0">Ana Ekran</option>';
    selDisp.innerHTML = opts;
  }

  const nw = Number(config.notchWidth) || 240;
  const nh = Number(config.notchHeight) || 30;
  const no = Number(config.notchOpacity) || 88;
  const nod = Number.isFinite(Number(config.notchOpenDelay)) ? Number(config.notchOpenDelay) : 180;
  const ncd = Number.isFinite(Number(config.notchCloseDelay)) ? Number(config.notchCloseDelay) : 450;
  document.getElementById('rngNotchWidth').value = nw;
  document.getElementById('valNotchWidth').textContent = `${nw} px`;
  document.getElementById('rngNotchHeight').value = nh;
  document.getElementById('valNotchHeight').textContent = `${nh} px`;
  document.getElementById('rngNotchOpacity').value = no;
  document.getElementById('valNotchOpacity').textContent = `${no}%`;
  document.getElementById('rngNotchOpenDelay').value = nod;
  document.getElementById('valNotchOpenDelay').textContent = `${nod} ms`;
  document.getElementById('rngNotchCloseDelay').value = ncd;
  document.getElementById('valNotchCloseDelay').textContent = `${ncd} ms`;

  const mp = config.menuPrefs || {};
  document.getElementById('chkMenuBrightness').checked = mp.showBrightnessSlider !== false;
  document.getElementById('chkMenuContrast').checked = mp.showContrastSlider !== false;
  document.getElementById('chkMenuVolume').checked = mp.showVolumeSlider !== false;
  document.getElementById('chkMenuProfile').checked = mp.showReferenceModePicker !== false;
  document.getElementById('chkMenuPercentage').checked = mp.showPercentage !== false;
  document.getElementById('chkMenuSnap').checked = !!mp.snapSliders;
  const ssEnabled = mp.screenshotShelfEnabled !== false;
  const ssDur = Number(mp.screenshotShelfDuration || 10);
  const ssMax = Number(mp.screenshotShelfMaxItems || 5);
  const chkSS = document.getElementById('chkScreenshotShelf');
  const rngSS = document.getElementById('rngScreenshotDuration');
  const valSS = document.getElementById('valScreenshotDuration');
  const selSS = document.getElementById('selScreenshotMax');
  const btnSS = document.getElementById('btnTestScreenshotShelf');
  if (chkSS) chkSS.checked = ssEnabled;
  if (rngSS) { rngSS.value = ssDur; rngSS.disabled = !ssEnabled; }
  if (valSS) valSS.textContent = `${ssDur}s`;
  if (selSS) { selSS.value = String(ssMax); selSS.disabled = !ssEnabled; }
  if (btnSS) btnSS.disabled = !ssEnabled;

  const ntabs = config.notchTabs || { media: true, calendar: true, shelf: true, display: true, shortcuts: true };
  document.querySelectorAll('.ntab-chk').forEach((chk) => {
    chk.checked = ntabs[chk.value] !== false;
  });
}

async function init() {
  const info = await window.notchDisplay.getAppInfo();
  appVersion = info.version || '1.0.0';
  config = await window.notchDisplay.getConfig();
  displays = await window.notchDisplay.getDisplays();
  syncFormControls();

  // Tab navigation
  document.getElementById('tabNav').addEventListener('click', (e) => {
    const btn = e.target.closest('.pill-tab');
    if (!btn) return;
    const tab = btn.getAttribute('data-tab');
    document.querySelectorAll('.pill-tab').forEach((b) => b.classList.toggle('active', b === btn));
    document.querySelectorAll('.tab-panel').forEach((p) => p.classList.toggle('active', p.id === `panel-${tab}`));
  });

  // Appearance & 8 Accents
  document.getElementById('appearanceSeg').addEventListener('click', async (e) => {
    const b = e.target.closest('button[data-val]');
    if (!b) return;
    config = await window.notchDisplay.saveConfig({ appearanceMode: b.getAttribute('data-val') });
    syncFormControls();
  });
  document.getElementById('accentGrid').addEventListener('click', async (e) => {
    const c = e.target.closest('.accent-card');
    if (!c) return;
    config = await window.notchDisplay.saveConfig({ accentTheme: c.getAttribute('data-accent-id') });
    syncFormControls();
  });

  // General & Notch & Eye Health toggles
  document.getElementById('selLanguage').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ language: e.target.value });
    syncFormControls();
  });
  document.getElementById('chkLaunchAtLogin').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ launchAtLogin: e.target.checked });
  });
  // H2: Otomatik güncelleme aç/kapa
  document.getElementById('chkAutoUpdate')?.addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ autoUpdateEnabled: e.target.checked });
  });
  document.getElementById('chkPauseCreative').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ pauseInCreativeApps: e.target.checked });
  });
  document.getElementById('chkEyeRest').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ eyeRestReminderEnabled: e.target.checked });
  });
  document.getElementById('chkNotchHub').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchHubEnabled: e.target.checked });
  });
  document.getElementById('chkNotchAutoExpand').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchAutoExpand: e.target.checked });
  });
  document.getElementById('chkNotchPinned').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchPinned: e.target.checked });
  });
  document.getElementById('chkNotchHUD').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchHUDEnabled: e.target.checked });
  });
  document.getElementById('chkShowTaskbarIcon').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ showTaskbarIcon: e.target.checked });
  });
  document.getElementById('selNotchScreenMode').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchScreenMode: e.target.value });
    syncFormControls();
  });
  document.getElementById('selNotchVisualStyle').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchVisualStyle: e.target.value });
  });
  document.getElementById('selNotchShapeForm')?.addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchShapeForm: e.target.value });
  });
  document.getElementById('selNotchDisplayMode')?.addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchDisplayMode: e.target.value });
  });
  document.getElementById('notchPosSeg').addEventListener('click', async (e) => {
    const b = e.target.closest('button[data-val]');
    if (!b) return;
    config = await window.notchDisplay.saveConfig({ notchPosition: b.getAttribute('data-val') });
    syncFormControls();
  });
  document.getElementById('selNotchDisplay').addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ notchDisplayIndex: Number(e.target.value) || 0 });
  });
  const debouncedSaveNotch = debounce(async (patch) => {
    config = await window.notchDisplay.saveConfig(patch);
  }, 90);
  document.getElementById('rngNotchWidth').addEventListener('input', (e) => {
    document.getElementById('valNotchWidth').textContent = `${e.target.value} px`;
    debouncedSaveNotch({ notchWidth: Number(e.target.value) });
  });
  document.getElementById('rngNotchHeight').addEventListener('input', (e) => {
    document.getElementById('valNotchHeight').textContent = `${e.target.value} px`;
    debouncedSaveNotch({ notchHeight: Number(e.target.value) });
  });
  document.getElementById('rngNotchOpacity').addEventListener('input', (e) => {
    document.getElementById('valNotchOpacity').textContent = `${e.target.value}%`;
    debouncedSaveNotch({ notchOpacity: Number(e.target.value) });
  });
  document.getElementById('rngNotchOpenDelay').addEventListener('input', (e) => {
    document.getElementById('valNotchOpenDelay').textContent = `${e.target.value} ms`;
    debouncedSaveNotch({ notchOpenDelay: Number(e.target.value) });
  });
  document.getElementById('rngNotchCloseDelay').addEventListener('input', (e) => {
    document.getElementById('valNotchCloseDelay').textContent = `${e.target.value} ms`;
    debouncedSaveNotch({ notchCloseDelay: Number(e.target.value) });
  });
  const menuPrefMap = {
    chkMenuBrightness: 'showBrightnessSlider',
    chkMenuContrast: 'showContrastSlider',
    chkMenuVolume: 'showVolumeSlider',
    chkMenuProfile: 'showReferenceModePicker',
    chkMenuPercentage: 'showPercentage',
    chkMenuSnap: 'snapSliders',
    chkScreenshotShelf: 'screenshotShelfEnabled'
  };
  for (const [elId, key] of Object.entries(menuPrefMap)) {
    document.getElementById(elId)?.addEventListener('change', async (e) => {
      const nextPrefs = { ...(config.menuPrefs || {}), [key]: e.target.checked };
      config = await window.notchDisplay.saveConfig({ menuPrefs: nextPrefs });
      if (key === 'screenshotShelfEnabled') renderSettings();
    });
  }
  document.getElementById('rngScreenshotDuration')?.addEventListener('input', (e) => {
    const v = Number(e.target.value);
    const lbl = document.getElementById('valScreenshotDuration');
    if (lbl) lbl.textContent = `${v}s`;
  });
  document.getElementById('rngScreenshotDuration')?.addEventListener('change', async (e) => {
    const nextPrefs = { ...(config.menuPrefs || {}), screenshotShelfDuration: Number(e.target.value) };
    config = await window.notchDisplay.saveConfig({ menuPrefs: nextPrefs });
  });
  document.getElementById('selScreenshotMax')?.addEventListener('change', async (e) => {
    const nextPrefs = { ...(config.menuPrefs || {}), screenshotShelfMaxItems: Number(e.target.value) };
    config = await window.notchDisplay.saveConfig({ menuPrefs: nextPrefs });
  });
  document.getElementById('btnTestScreenshotShelf')?.addEventListener('click', () => {
    window.notchDisplay?.screenshotShelfTest();
  });
  document.querySelectorAll('.ntab-chk').forEach((chk) => {
    chk.addEventListener('change', async () => {
      const nextTabs = { ...(config.notchTabs || { media: true, calendar: true, shelf: true, display: true, shortcuts: true }) };
      nextTabs[chk.value] = chk.checked;
      config = await window.notchDisplay.saveConfig({ notchTabs: nextTabs });
    });
  });
  document.getElementById('btnTestEyeRest').addEventListener('click', () => window.notchDisplay.testEyeRest());

  // Presets
  const presetMap = {
    btnPresetEyeHealth: 'eyeHealth', btnPresetNight: 'nightReading', btnPresetCrisp: 'crispWhite',
    btnPresetPaper: 'softPaper', btnPresetStudio: 'studio', btnPresetGaming: 'gaming', btnPresetCode: 'codeReading'
  };
  for (const [id, preset] of Object.entries(presetMap)) {
    document.getElementById(id)?.addEventListener('click', async () => {
      config = await window.notchDisplay.applyPresetAll(preset);
      renderEyeHealthMonitors();
    });
  }
  document.getElementById('btnDisableAll').addEventListener('click', async () => {
    config = await window.notchDisplay.disableDimmingAll();
    renderEyeHealthMonitors();
  });

  // Eye Health per-monitor sliders
  const debouncedApplyProfile = debounce((dev, cur) => window.notchDisplay.applyProfile(dev, cur), 90);
  const debouncedSetBrightness = debounce((idx, val) => window.notchDisplay.setBrightness(idx, val), 90);
  const debouncedSetContrast = debounce((idx, val) => window.notchDisplay.setContrast(idx, val), 90);

  document.getElementById('eyeHealthMonitors').addEventListener('input', (e) => {
    const card = e.target.closest('[data-prof-dev]');
    if (!card) return;
    const dev = card.getAttribute('data-prof-dev');
    const cur = { enabled: true, strength: 0.72, overallDim: 0.22, clarity: 0.65, threshold: 0.56, warmth: 0.22, ...(config.profiles[dev] || {}) };
    undoableDevices.add(dev);
    if (e.target.hasAttribute('data-p-en')) {
      cur.enabled = e.target.checked;
      config.profiles[dev] = cur;
      window.notchDisplay.applyProfile(dev, cur).then(() => renderEyeHealthMonitors());
      return;
    } else if (e.target.hasAttribute('data-p-key')) {
      const k = e.target.getAttribute('data-p-key');
      cur[k] = Number(e.target.value) / 100;
      const row = e.target.closest('.slider-row');
      const valEl = row ? row.querySelector('.val-mono') : e.target.nextElementSibling;
      if (valEl) valEl.textContent = `${e.target.value}%`;
    }
    config.profiles[dev] = cur;
    debouncedApplyProfile(dev, cur);
  });

  document.getElementById('eyeHealthMonitors').addEventListener('click', async (e) => {
    const undoBtn = e.target.closest('button[data-p-undo]');
    if (undoBtn) {
      const dev = undoBtn.getAttribute('data-p-undo');
      const res = await window.notchDisplay.undoProfile(dev);
      if (res && res.ok) {
        undoableDevices.delete(dev);
        if (res.config) config = res.config;
        if (res.gammaStatus) gammaStatusMap = res.gammaStatus;
        renderEyeHealthMonitors();
      }
      return;
    }
    const stepBtn = e.target.closest('button[data-p-step]');
    if (stepBtn) {
      const card = stepBtn.closest('[data-prof-dev]');
      if (!card) return;
      const dev = card.getAttribute('data-prof-dev');
      const delta = Number(stepBtn.getAttribute('data-p-step')) / 100;
      const cur = { enabled: true, strength: 0.72, overallDim: 0.22, clarity: 0.65, threshold: 0.56, warmth: 0.22, ...(config.profiles[dev] || {}) };
      cur.strength = Math.max(0, Math.min(1, Math.round(((cur.strength ?? 0.72) + delta) * 100) / 100));
      undoableDevices.add(dev);
      config.profiles[dev] = cur;
      await window.notchDisplay.applyProfile(dev, cur);
      renderEyeHealthMonitors();
    }
  });

  document.getElementById('chkEditingMode')?.addEventListener('change', async (e) => {
    const res = await window.notchDisplay.toggleEditingMode(e.target.checked);
    if (res && res.config) config = res.config;
    renderStudioStatus();
  });
  document.getElementById('chkBatteryThermal')?.addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ batteryThermalAlertsEnabled: e.target.checked });
  });
  document.getElementById('numLowBatteryThreshold')?.addEventListener('change', async (e) => {
    const val = Math.max(10, Math.min(35, Number(e.target.value) || 20));
    e.target.value = String(val);
    config = await window.notchDisplay.saveConfig({ lowBatteryThreshold: val });
  });
  document.getElementById('chkRenderIndicator')?.addEventListener('change', async (e) => {
    config = await window.notchDisplay.saveConfig({ renderIndicatorEnabled: e.target.checked });
  });

  document.getElementById('refProfilesGrid')?.addEventListener('click', async (e) => {
    const b = e.target.closest('button[data-ref-preset]');
    if (!b) return;
    config = await window.notchDisplay.applyPresetAll(b.getAttribute('data-ref-preset'));
    renderEyeHealthMonitors();
  });

  // Displays controls
  document.getElementById('btnRefresh').addEventListener('click', async () => {
    displays = await window.notchDisplay.getDisplays();
    renderDisplays();
    renderEyeHealthMonitors();
  });
  document.getElementById('displaysList').addEventListener('input', (e) => {
    if (e.target.hasAttribute('data-ddc-b')) {
      e.target.nextElementSibling.textContent = `${e.target.value}%`;
      debouncedSetBrightness(Number(e.target.getAttribute('data-ddc-b')), Number(e.target.value));
    } else if (e.target.hasAttribute('data-ddc-c')) {
      e.target.nextElementSibling.textContent = `${e.target.value}%`;
      debouncedSetContrast(Number(e.target.getAttribute('data-ddc-c')), Number(e.target.value));
    }
  });
  document.getElementById('displaysList').addEventListener('change', async (e) => {
    if (e.target.hasAttribute('data-hz')) {
      await window.notchDisplay.setRefreshRate(e.target.getAttribute('data-hz'), Number(e.target.value));
    } else if (e.target.hasAttribute('data-rot')) {
      await window.notchDisplay.setRotation(e.target.getAttribute('data-rot'), Number(e.target.value));
    }
  });
  document.getElementById('displaysList').addEventListener('click', async (e) => {
    const p = e.target.closest('button[data-primary]');
    if (p) {
      await window.notchDisplay.setPrimaryDisplay(p.getAttribute('data-primary'));
      displays = await window.notchDisplay.getDisplays();
      renderDisplays();
    }
  });

  // Rules
  document.getElementById('btnAddRule').addEventListener('click', async () => {
    const appName = document.getElementById('newRuleApp').value.trim();
    const processName = document.getElementById('newRuleProc').value.trim().toLowerCase().replace(/\.exe$/i, '');
    const action = document.getElementById('newRuleAction').value;
    if (!appName || !processName) return;
    const nextRules = [...(config.rules || []), { id: `rule-${Date.now()}`, appName, processName, action, enabled: true }];
    config = await window.notchDisplay.saveConfig({ rules: nextRules });
    document.getElementById('newRuleApp').value = '';
    document.getElementById('newRuleProc').value = '';
    renderRules();
  });
  document.getElementById('rulesList').addEventListener('click', async (e) => {
    const del = e.target.closest('button[data-rule-del]');
    if (del) {
      const id = del.getAttribute('data-rule-del');
      config = await window.notchDisplay.saveConfig({ rules: (config.rules || []).filter((r) => r.id !== id) });
      renderRules();
    }
  });
  document.getElementById('rulesList').addEventListener('change', async (e) => {
    if (e.target.hasAttribute('data-rule-toggle')) {
      const id = e.target.getAttribute('data-rule-toggle');
      const nextRules = (config.rules || []).map((r) => r.id === id ? { ...r, enabled: e.target.checked } : r);
      config = await window.notchDisplay.saveConfig({ rules: nextRules });
    }
  });

  // Support & About & Updates
  const runUpdateCheck = async (targetEl) => {
    const st = await window.notchDisplay.checkUpdates();
    if (targetEl) {
      targetEl.textContent = st?.hasUpdate ? `${t('updateAvailable')}${st.latestVersion}` : (st?.ok ? t('upToDate') : t('updateError'));
    }
  };
  document.getElementById('btnSupportCheckUpdates').addEventListener('click', () => runUpdateCheck(document.getElementById('supportUpdateStatus')));
  document.getElementById('btnAboutCheckUpdates').addEventListener('click', () => runUpdateCheck(document.getElementById('aboutUpdateStatus')));
  document.getElementById('btnExportLog').addEventListener('click', async () => {
    const res = await window.notchDisplay.exportLog(document.getElementById('fbMessage').value.trim());
    if (res.ok) document.getElementById('supportBanner').textContent = config.language === 'en' ? 'Log exported.' : 'Log dışa aktarıldı.';
  });
  document.getElementById('btnCopySummary').addEventListener('click', async () => {
    await window.notchDisplay.copySummary(document.getElementById('fbMessage').value.trim());
    document.getElementById('supportBanner').textContent = config.language === 'en' ? 'Diagnostic summary copied.' : 'Tanılama özeti panoya kopyalandı.';
  });
  document.getElementById('btnSendFeedback').addEventListener('click', () => {
    window.notchDisplay.submitFeedback({ type: 'Bug', subject: 'NotchDisplay Windows', message: document.getElementById('fbMessage').value.trim() });
  });

  // M11: Ortak Pomodoro (çentikle senkron, 25 dk odak / 5 dk mola)
  const renderPomo = (st) => {
    const sec = st ? st.remaining : 25 * 60;
    const m = String(Math.floor(sec / 60)).padStart(2, '0');
    const s = String(sec % 60).padStart(2, '0');
    document.getElementById('pomodoroDisplay').textContent = `${st && st.isBreak ? '☕ ' : ''}${m}:${s}`;
    document.getElementById('btnPomoToggle').textContent = st && st.running ? t('pause') : t('start');
  };
  window.notchDisplay.onPomodoroState(renderPomo);
  window.notchDisplay.pomodoroGet().then(renderPomo).catch(() => {});
  document.getElementById('btnPomoToggle').addEventListener('click', () => window.notchDisplay.pomodoroToggle());
  document.getElementById('btnPomoReset').addEventListener('click', () => window.notchDisplay.pomodoroReset());

  // Banners & IPC listeners
  const updBanner = document.getElementById('updateBanner');
  const updText = document.getElementById('updateBannerText');
  const btnInstallNow = document.getElementById('btnInstallUpdateNow');
  const applyUpdateUI = (st) => {
    if (!st) return;
    const isTR = config.language !== 'en';
    if (st.status === 'downloading') {
      updBanner.classList.remove('hidden');
      updText.textContent = isTR ? `NotchDisplay v${st.latestVersion} arka planda indiriliyor (${st.progress || 0}%)…` : `Downloading NotchDisplay v${st.latestVersion} (${st.progress || 0}%)…`;
      btnInstallNow.classList.add('hidden');
    } else if (st.status === 'installing') {
      updBanner.classList.remove('hidden');
      updText.textContent = isTR ? `NotchDisplay v${st.latestVersion} kuruluyor, uygulama yeniden başlayacak…` : `Installing NotchDisplay v${st.latestVersion}, restarting shortly…`;
      btnInstallNow.classList.add('hidden');
    } else if (st.status === 'ready') {
      updBanner.classList.remove('hidden');
      updText.textContent = isTR ? `✓ NotchDisplay v${st.latestVersion} indirildi ve SHA-256 doğrulandı.` : `✓ NotchDisplay v${st.latestVersion} downloaded & SHA-256 verified.`;
      btnInstallNow.textContent = isTR ? 'Şimdi Güncelle ve Yeniden Başlat' : 'Install & Restart';
      btnInstallNow.disabled = false;
      btnInstallNow.classList.remove('hidden');
    } else {
      updBanner.classList.add('hidden');
    }
  };
  btnInstallNow.addEventListener('click', () => window.notchDisplay.installReadyUpdate());
  window.notchDisplay.onUpdateStateChanged(applyUpdateUI);
  window.notchDisplay.getUpdateState().then(applyUpdateUI);

  window.notchDisplay.onPauseStateChanged(({ paused, appName }) => {
    const pb = document.getElementById('pauseBanner');
    if (paused) { pb.textContent = `${appName}${t('pausedBanner')}`; pb.classList.remove('hidden'); }
    else pb.classList.add('hidden');
  });

  window.notchDisplay.onConfigUpdated((next) => {
    config = next;
    syncFormControls();
  });
  if (window.notchDisplay.onDisplaysUpdated) {
    window.notchDisplay.onDisplaysUpdated((nextDisplays) => {
      if (Array.isArray(nextDisplays)) {
        displays = nextDisplays;
        syncFormControls();
      }
    });
  }
  if (window.notchDisplay.onStudioState) {
    window.notchDisplay.onStudioState((st) => {
      studioStateCache = st || {};
      renderStudioStatus();
    });
  }
  if (window.notchDisplay.onGammaStatus) {
    window.notchDisplay.onGammaStatus((map) => {
      gammaStatusMap = map || {};
      renderEyeHealthMonitors();
    });
  }
  if (window.notchDisplay.getStudioState) {
    window.notchDisplay.getStudioState().then((st) => { studioStateCache = st || {}; renderStudioStatus(); }).catch(() => {});
  }
  if (window.notchDisplay.getGammaStatus) {
    window.notchDisplay.getGammaStatus().then((map) => { gammaStatusMap = map || {}; renderEyeHealthMonitors(); }).catch(() => {});
  }
}

init();
