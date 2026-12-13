const I18N = {
  tr: {
    brand: 'Monitör Stüdyo',
    tabDisplays: 'Ekranlar',
    tabEyeHealth: 'Göz Sağlığı',
    tabStudio: 'Stüdyo',
    tabSettings: 'Ayarlar',
    pomodoroTitle: 'Odak & Pomodoro Sayacı (25 / 5 dk)',
    pomodoroDesc: 'Uzun kurgu ve okuma seanslarında düzenli mola vererek göz yorgunluğunu azalt.',
    start: 'Başlat',
    pause: 'Duraklat',
    reset: 'Sıfırla',
    connectedDisplays: 'Bağlı Ekranlar',
    refresh: 'Yenile',
    eyeHealthTitle: 'Göz Sağlığı İçin Uygun Mod',
    eyeHealthDesc: 'Parlak beyazları güçlü şekilde kısarken metin ve kenar netliğini S-eğrisiyle artırır. After Effects ve Premiere Pro aktifken otomatik duraklatılır.',
    applyEyeHealth: 'Göz Sağlığı Modu Uygula',
    applyNight: 'Gece / Okuma',
    disableAll: 'Kapat',
    smartRulesTitle: 'Akıllı İstisnalar & Göz Dinlendirme',
    pauseCreativeLabel: "After Effects ve Premiere Pro aktifken Beyaz Kısma'yı otomatik duraklat",
    eyeRestLabel: "20-20-20 Göz Dinlendirme Hatırlatıcısı (her 20 dk'da 20 sn uzağa bak)",
    test: 'Test Et',
    generalSettings: 'Genel Ayarlar',
    languageLabel: 'Arayüz Dili / Language',
    launchAtLogin: 'Windows başlangıcında otomatik çalıştır',
    updatesTitle: 'Güncellemeler & Hakkında',
    checkUpdates: 'Güncellemeleri Kontrol Et',
    downloadUpdate: 'Yeni Sürümü İndir',
    brightness: 'Parlaklık (DDC)',
    contrast: 'Kontrast (DDC)',
    whiteDim: 'Beyaz Kısma',
    overallDim: 'Parlaklık Düşüşü',
    clarity: 'Netlik (Keskinlik)',
    threshold: 'Kısma Eşiği',
    warmth: 'Beyaz Tonu',
    active: 'Aktif',
    ddcSupported: 'DDC/CI Donanım',
    gpuOnly: 'GPU Gamma LUT',
    noDisplays: 'Ekran bulunamadı.',
    aboutText: 'Donanım DDC/CI parlaklık & kontrast kontrolü, göz sağlığı beyaz kısma ve netlik eğrisi, Adobe otomatik duraklatma.',
    upToDate: 'Güncel sürümü kullanıyorsunuz.',
    updateAvailable: 'Yeni sürüm mevcut: v',
    updateError: 'Güncelleme kontrol edilemedi.',
    pausedBanner: ' aktif — renk doğruluğu için Beyaz Kısma geçici olarak duraklatıldı.'
  },
  en: {
    brand: 'Monitor Studio',
    tabDisplays: 'Displays',
    tabEyeHealth: 'Eye Health',
    tabStudio: 'Studio',
    tabSettings: 'Settings',
    pomodoroTitle: 'Focus & Pomodoro Timer (25 / 5 min)',
    pomodoroDesc: 'Take structured breaks during long editing and reading sessions to reduce eye strain.',
    start: 'Start',
    pause: 'Pause',
    reset: 'Reset',
    connectedDisplays: 'Connected Displays',
    refresh: 'Refresh',
    eyeHealthTitle: 'Eye Health Comfort Mode',
    eyeHealthDesc: 'Softens bright whites while boosting text & edge clarity via an S-curve LUT. Automatically pauses when After Effects or Premiere Pro is active.',
    applyEyeHealth: 'Apply Eye Health Mode',
    applyNight: 'Night / Reading',
    disableAll: 'Disable',
    smartRulesTitle: 'Smart Exclusions & Eye Rest',
    pauseCreativeLabel: 'Auto-pause White Dimming when After Effects or Premiere Pro is active',
    eyeRestLabel: '20-20-20 Eye Rest Reminder (look 6m away for 20s every 20 min)',
    test: 'Test',
    generalSettings: 'General Settings',
    languageLabel: 'Language / Arayüz Dili',
    launchAtLogin: 'Launch automatically at Windows login',
    updatesTitle: 'Updates & About',
    checkUpdates: 'Check for Updates',
    downloadUpdate: 'Download Update',
    brightness: 'Brightness (DDC)',
    contrast: 'Contrast (DDC)',
    whiteDim: 'White Dimming',
    overallDim: 'Overall Dimming',
    clarity: 'Clarity (Sharpness)',
    threshold: 'Threshold',
    warmth: 'White Tint',
    active: 'Enabled',
    ddcSupported: 'DDC/CI Hardware',
    gpuOnly: 'GPU Gamma LUT',
    noDisplays: 'No displays detected.',
    aboutText: 'Hardware DDC/CI brightness & contrast control, eye-comfort white dimming & clarity LUT, Adobe auto-pause.',
    upToDate: 'You are on the latest version.',
    updateAvailable: 'New version available: v',
    updateError: 'Could not check for updates.',
    pausedBanner: ' is active — White Dimming is temporarily paused for color accuracy.'
  }
};

let displays = [];
let config = { language: 'tr', launchAtLogin: false, pauseInCreativeApps: true, eyeRestReminderEnabled: false, profiles: {} };
let latestUrl = '';

const t = (key) => (I18N[config.language] || I18N.tr)[key] || key;

function applyTranslations() {
  document.getElementById('brandTitle').textContent = t('brand');
  document.querySelectorAll('[data-i18n]').forEach((el) => {
    el.textContent = t(el.dataset.i18n);
  });
  document.getElementById('aboutSummary').textContent = t('aboutText');
}

function updatePauseBanner(paused, appName) {
  const banner = document.getElementById('pauseBanner');
  if (paused && appName) {
    banner.textContent = appName + t('pausedBanner');
    banner.classList.remove('hidden');
  } else {
    banner.classList.add('hidden');
  }
}

function getProfile(deviceName) {
  return config.profiles[deviceName] || {
    enabled: false,
    preset: 'eyeHealth',
    strength: 0.72,
    overallDim: 0.22,
    clarity: 0.65,
    threshold: 0.56,
    warmth: 0.22
  };
}

function renderDisplays() {
  const container = document.getElementById('displaysList');
  container.innerHTML = '';
  if (!displays.length) {
    container.innerHTML = `<div class="glass-card muted">${t('noDisplays')}</div>`;
    return;
  }
  displays.forEach((d) => {
    const card = document.createElement('div');
    card.className = 'glass-card';
    card.innerHTML = `
      <div class="card-head">
        <div>
          <strong>${d.name}</strong>
          <div class="muted" style="margin:2px 0 0">${d.width} × ${d.height} • ${d.deviceName}</div>
        </div>
        <span class="badge">${d.supportsDDC ? t('ddcSupported') : t('gpuOnly')}</span>
      </div>
      ${d.supportsDDC ? `
        <div class="slider-row">
          <label>${t('brightness')}</label>
          <input type="range" min="0" max="100" value="${d.brightness}" data-ddc="brightness" data-idx="${d.index}" />
          <span class="val">${d.brightness}%</span>
        </div>
        <div class="slider-row">
          <label>${t('contrast')}</label>
          <input type="range" min="0" max="100" value="${d.contrast}" data-ddc="contrast" data-idx="${d.index}" />
          <span class="val">${d.contrast}%</span>
        </div>
      ` : ''}
    `;
    card.querySelectorAll('input[data-ddc]').forEach((inp) => {
      inp.addEventListener('input', (e) => {
        const val = Number(e.target.value);
        e.target.nextElementSibling.textContent = `${val}%`;
        const idx = Number(e.target.dataset.idx);
        if (e.target.dataset.ddc === 'brightness') {
          window.monitorStudyo.setBrightness(idx, val);
        } else {
          window.monitorStudyo.setContrast(idx, val);
        }
      });
    });
    container.appendChild(card);
  });
}

function renderEyeHealth() {
  const container = document.getElementById('eyeHealthMonitors');
  container.innerHTML = '';
  displays.forEach((d) => {
    const prof = getProfile(d.deviceName);
    const card = document.createElement('div');
    card.className = 'glass-card';
    card.innerHTML = `
      <div class="card-head">
        <strong>${d.name}</strong>
        <label class="toggle-row">
          <input type="checkbox" ${prof.enabled ? 'checked' : ''} data-toggle-dim="${d.deviceName}" />
          <span>${t('active')}</span>
        </label>
      </div>
      <div class="slider-row">
        <label>${t('whiteDim')}</label>
        <input type="range" min="0" max="100" value="${Math.round(prof.strength * 100)}" data-field="strength" />
        <span class="val">${Math.round(prof.strength * 100)}%</span>
      </div>
      <div class="slider-row">
        <label>${t('overallDim')}</label>
        <input type="range" min="0" max="50" value="${Math.round(prof.overallDim * 100)}" data-field="overallDim" />
        <span class="val">-${Math.round(prof.overallDim * 100)}%</span>
      </div>
      <div class="slider-row">
        <label>${t('clarity')}</label>
        <input type="range" min="0" max="100" value="${Math.round(prof.clarity * 100)}" data-field="clarity" />
        <span class="val">+${Math.round(prof.clarity * 100)}%</span>
      </div>
      <div class="slider-row">
        <label>${t('threshold')}</label>
        <input type="range" min="45" max="90" value="${Math.round(prof.threshold * 100)}" data-field="threshold" />
        <span class="val">${Math.round(prof.threshold * 100)}%</span>
      </div>
      <div class="slider-row">
        <label>${t('warmth')}</label>
        <input type="range" min="-100" max="100" value="${Math.round(prof.warmth * 100)}" data-field="warmth" />
        <span class="val">${Math.round(prof.warmth * 100)}</span>
      </div>
    `;

    const chk = card.querySelector('input[data-toggle-dim]');
    chk.addEventListener('change', () => {
      const next = { ...getProfile(d.deviceName), enabled: chk.checked };
      config.profiles[d.deviceName] = next;
      window.monitorStudyo.applyProfile(d.deviceName, next);
    });

    card.querySelectorAll('input[data-field]').forEach((inp) => {
      inp.addEventListener('input', () => {
        const field = inp.dataset.field;
        const raw = Number(inp.value);
        const next = { ...getProfile(d.deviceName), enabled: true, preset: 'custom', [field]: raw / 100 };
        chk.checked = true;
        config.profiles[d.deviceName] = next;
        const valEl = inp.nextElementSibling;
        if (field === 'overallDim') valEl.textContent = `-${raw}%`;
        else if (field === 'clarity') valEl.textContent = `+${raw}%`;
        else if (field === 'warmth') valEl.textContent = `${raw}`;
        else valEl.textContent = `${raw}%`;
        window.monitorStudyo.applyProfile(d.deviceName, next);
      });
    });

    container.appendChild(card);
  });
}

async function init() {
  const info = await window.monitorStudyo.getAppInfo();
  document.getElementById('versionPill').textContent = `v${info.version}`;
  config = await window.monitorStudyo.getConfig();
  displays = await window.monitorStudyo.getDisplays();

  document.getElementById('selLanguage').value = config.language || 'tr';
  document.getElementById('chkLaunchAtLogin').checked = Boolean(config.launchAtLogin);
  document.getElementById('chkPauseCreative').checked = config.pauseInCreativeApps !== false;
  document.getElementById('chkEyeRest').checked = Boolean(config.eyeRestReminderEnabled);

  applyTranslations();
  updatePauseBanner(info.paused, info.pausedAppName);
  renderDisplays();
  renderEyeHealth();

  window.monitorStudyo.onPauseStateChanged(({ paused, appName }) => {
    updatePauseBanner(paused, appName);
  });

  document.querySelectorAll('.tab-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      document.querySelectorAll('.tab-btn').forEach((b) => b.classList.remove('active'));
      document.querySelectorAll('.tab-panel').forEach((p) => p.classList.remove('active'));
      btn.classList.add('active');
      document.getElementById(`panel-${btn.dataset.tab}`).classList.add('active');
    });
  });

  document.getElementById('btnRefresh').addEventListener('click', async () => {
    displays = await window.monitorStudyo.getDisplays();
    renderDisplays();
    renderEyeHealth();
  });

  document.getElementById('btnPresetEyeHealth').addEventListener('click', async () => {
    config = await window.monitorStudyo.applyPresetAll('eyeHealth');
    renderEyeHealth();
  });

  document.getElementById('btnPresetNight').addEventListener('click', async () => {
    config = await window.monitorStudyo.applyPresetAll('nightReading');
    renderEyeHealth();
  });

  document.getElementById('btnDisableAll').addEventListener('click', async () => {
    config = await window.monitorStudyo.disableDimmingAll();
    renderEyeHealth();
  });

  document.getElementById('chkPauseCreative').addEventListener('change', async (e) => {
    config = await window.monitorStudyo.saveConfig({ pauseInCreativeApps: e.target.checked });
  });

  document.getElementById('chkEyeRest').addEventListener('change', async (e) => {
    config = await window.monitorStudyo.saveConfig({ eyeRestReminderEnabled: e.target.checked });
  });

  document.getElementById('btnTestEyeRest').addEventListener('click', () => {
    window.monitorStudyo.testEyeRest();
  });

  document.getElementById('selLanguage').addEventListener('change', async (e) => {
    config = await window.monitorStudyo.saveConfig({ language: e.target.value });
    applyTranslations();
    renderDisplays();
    renderEyeHealth();
  });

  document.getElementById('chkLaunchAtLogin').addEventListener('change', async (e) => {
    config = await window.monitorStudyo.saveConfig({ launchAtLogin: e.target.checked });
  });

  document.getElementById('btnCheckUpdates').addEventListener('click', async () => {
    const status = document.getElementById('updateStatus');
    const dlBtn = document.getElementById('btnDownloadUpdate');
    dlBtn.classList.add('hidden');
    const res = await window.monitorStudyo.checkUpdates();
    if (!res.ok) {
      status.textContent = t('updateError');
    } else if (res.hasUpdate) {
      latestUrl = res.url;
      status.textContent = `${t('updateAvailable')}${res.latestVersion}`;
      dlBtn.classList.remove('hidden');
    } else {
      status.textContent = `${t('upToDate')} (v${res.currentVersion})`;
    }
  });

  document.getElementById('btnDownloadUpdate').addEventListener('click', () => {
    if (latestUrl) window.monitorStudyo.openExternal(latestUrl);
  });

  let pomoSeconds = 25 * 60;
  let pomoBreak = false;
  let pomoInterval = null;
  const pomoDisplay = document.getElementById('pomodoroDisplay');
  const btnPomoToggle = document.getElementById('btnPomoToggle');
  const renderPomo = () => {
    const m = String(Math.floor(pomoSeconds / 60)).padStart(2, '0');
    const s = String(pomoSeconds % 60).padStart(2, '0');
    pomoDisplay.textContent = `${m}:${s}`;
  };
  btnPomoToggle.addEventListener('click', () => {
    if (pomoInterval) {
      clearInterval(pomoInterval);
      pomoInterval = null;
      btnPomoToggle.textContent = t('start');
    } else {
      btnPomoToggle.textContent = t('pause');
      pomoInterval = setInterval(() => {
        if (pomoSeconds > 0) {
          pomoSeconds -= 1;
          renderPomo();
        } else {
          clearInterval(pomoInterval);
          pomoInterval = null;
          pomoBreak = !pomoBreak;
          pomoSeconds = pomoBreak ? 5 * 60 : 25 * 60;
          btnPomoToggle.textContent = t('start');
          renderPomo();
          window.monitorStudyo.testEyeRest();
        }
      }, 1000);
    }
  });
  document.getElementById('btnPomoReset').addEventListener('click', () => {
    if (pomoInterval) { clearInterval(pomoInterval); pomoInterval = null; }
    pomoBreak = false;
    pomoSeconds = 25 * 60;
    btnPomoToggle.textContent = t('start');
    renderPomo();
  });
}

init();
