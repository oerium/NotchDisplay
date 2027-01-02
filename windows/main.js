'use strict';

const { app, BrowserWindow, Tray, Menu, ipcMain, Notification, shell, nativeImage, screen, dialog, clipboard, powerMonitor } = require('electron');
const updateWorker = require('./update-worker.cjs');

const path = require('path');
const fs = require('fs');
const os = require('os');
const https = require('https');
const crypto = require('crypto');
const { execFile, spawn } = require('child_process');

const GITHUB_REPO = 'oerium/NotchDisplay';
const CREATIVE_PROCESSES = new Set(['afterfx', 'adobe premiere pro', 'photoshop', 'resolve', 'capcut', 'lightroom', 'lightroom classic', 'illustrator', 'figma', 'blender']);

const PRESETS = {
  eyeHealth:    { strength: 0.72, overallDim: 0.22, clarity: 0.65, threshold: 0.56, warmth: 0.22 },
  nightReading: { strength: 0.85, overallDim: 0.34, clarity: 0.75, threshold: 0.50, warmth: 0.35 },
  crispWhite:   { strength: 0.42, overallDim: 0.08, clarity: 0.55, threshold: 0.72, warmth: 0.0  },
  softPaper:    { strength: 0.65, overallDim: 0.16, clarity: 0.50, threshold: 0.60, warmth: 0.45 },
  studio:       { strength: 0.28, overallDim: 0.04, clarity: 0.30, threshold: 0.80, warmth: 0.0  },
  gaming:       { strength: 0.18, overallDim: 0.00, clarity: 0.45, threshold: 0.85, warmth: 0.0  },
  codeReading:  { strength: 0.68, overallDim: 0.18, clarity: 0.72, threshold: 0.58, warmth: 0.28 }
};

const DEFAULT_RULES = [
  { id: 'rule-ae', appName: 'Adobe After Effects', processName: 'afterfx', action: 'disable', enabled: true },
  { id: 'rule-pr', appName: 'Adobe Premiere Pro', processName: 'adobe premiere pro', action: 'disable', enabled: true },
  { id: 'rule-ps', appName: 'Adobe Photoshop', processName: 'photoshop', action: 'disable', enabled: true },
  { id: 'rule-code', appName: 'VS Code', processName: 'code', action: 'codeReading', enabled: false }
];

// Prevent multiple competing instances on Windows
const gotSingleInstanceLock = app.requestSingleInstanceLock();
if (!gotSingleInstanceLock) {
  app.quit();
}

let mainWindow = null;
let popoverWindow = null;
let notchWindow = null;
let tray = null;
let isQuitting = false;
let lastNotifiedUpdateVersion = '';
let displaysCache = [];
let isPausedForCreative = false;
let pausedAppName = '';
let activeRuleAction = null; // null | 'disable' | presetId
let eyeRestTimer = null;
let pollTimer = null;
let screenTrackTimer = null;
let lastTrackedDisplayId = null;
let isNotchExpandedState = false;
let updateCheckTimer = null;
let studioPollTimer = null;
let isRulePolling = false;
let isStudioPolling = false;
let gammaStatusByDevice = {};
let previousProfiles = {};
let didAlertLowBatteryWin = false;
let lastAlertedThermalWin = 'none';
let renderStartMs = 0;
let renderActiveAppWin = '';
let renderIdleStreakWin = 0;
let studioState = {
  editingMode: false,
  hasBattery: false,
  batteryPercent: null,
  isCharging: false,
  lowBatteryWarning: false,
  thermalAvailable: false,
  thermalCelsius: null,
  thermalSource: '',
  thermalWarning: 'none',
  renderActive: false,
  renderAppName: '',
  renderProgressPercent: null,
  renderElapsedSeconds: 0
};
let isMediaFetching = false;
let lastMediaResult = { title: '', artist: '', playing: false };
let lastMediaAt = 0;
let eventLog = [];

let updateState = {
  status: 'idle',
  latestVersion: '',
  installerPath: '',
  url: '',
  progress: 0
};

function logEvent(msg) {
  const line = `[${new Date().toISOString()}] ${msg}`;
  eventLog.push(line);
  if (eventLog.length > 200) eventLog.shift();
}

function isWindows11Build22621Plus() {
  if (process.platform !== 'win32') return false;
  const parts = String(os.release() || '').split('.');
  const build = parseInt(parts[2] || '0', 10) || 0;
  return build >= 22621;
}

function getHelperPath() {
  if (app.isPackaged) {
    return path.join(process.resourcesPath, 'native', 'NotchDisplayHelper.exe');
  }
  return path.join(__dirname, 'native', 'NotchDisplayHelper.exe');
}

function getAssetPath(name) {
  if (app.isPackaged) {
    return path.join(process.resourcesPath, 'assets', name);
  }
  return path.join(__dirname, '..', 'assets', name);
}

function runHelper(args, timeoutMs = 4500) {
  return new Promise((resolve) => {
    const helper = getHelperPath();
    if (!fs.existsSync(helper)) {
      resolve({ error: 'helper_missing' });
      return;
    }
    execFile(helper, args, { windowsHide: true, timeout: timeoutMs }, (err, stdout) => {
      if (err) {
        resolve({ error: err.message });
        return;
      }
      try {
        resolve(JSON.parse((stdout || '').trim() || '{}'));
      } catch {
        resolve({ raw: stdout });
      }
    });
  });
}

// M1: Taşınabilir sürümde geçici açılma klasörü değil gerçek .exe yolu kaydedilir (kırık açılış kaydı olmaz)
function applyLoginItem() {
  const portable = process.env.PORTABLE_EXECUTABLE_FILE || '';
  const opts = { openAtLogin: Boolean(config.launchAtLogin), name: 'NotchDisplay', args: ['--background'] };
  if (portable) opts.path = portable;
  try { app.setLoginItemSettings(opts); } catch {}
}

function getConfigPath() {
  return path.join(app.getPath('userData'), 'config.json');
}

function defaultConfig() {
  return {
    language: 'tr',
    appearanceMode: 'system', // system | light | dark
    accentTheme: 'ocean',     // emerald | ocean | violet | coral | rose | amber | ruby | slate
    launchAtLogin: true,
    autoUpdateEnabled: true,
    showTaskbarIcon: false,
    didApplyBackgroundDefaultsV3: false,
    pauseInCreativeApps: true,
    eyeRestReminderEnabled: false,
    editingModeEnabled: false,
    batteryThermalAlertsEnabled: true,
    lowBatteryThreshold: 20,
    renderIndicatorEnabled: true,
    notchHubEnabled: true,
    notchAutoExpand: true,
    notchPinned: false,
    notchHUDEnabled: true,
    notchScreenMode: 'followActive', // followActive | externalFirst | primaryOnly | manual
    notchVisualStyle: 'ambientGlow', // ambientGlow | spinningVinyl | cinematicWings | minimal
    notchShapeForm: 'classic', // classic | floatingIsland | compactSlim | studioBar
    notchDisplayMode: 'alwaysVisible', // alwaysVisible | hoverOnly | autoOnActivity
    notchPosition: 'top-center', // top-center | top-left | top-right | bottom-center
    notchDisplayIndex: 0,
    notchWidth: 240,
    notchHeight: 30,
    notchOpacity: 88,
    notchOpenDelay: 180,
    notchCloseDelay: 450,
    notchTabs: { media: true, calendar: true, shelf: true, display: true, shortcuts: true },
    menuPrefs: {
      showBrightnessSlider: true,
      showContrastSlider: true,
      showVolumeSlider: true,
      showReferenceModePicker: true,
      showPercentage: true,
      snapSliders: false,
      screenshotShelfEnabled: true,
      screenshotShelfDuration: 10,
      screenshotShelfMaxItems: 5
    },
    shelfItems: [],
    calendarNotes: [],
    rules: DEFAULT_RULES,
    profiles: {}
  };
}

let config = defaultConfig();

function loadConfig() {
  try {
    const raw = fs.readFileSync(getConfigPath(), 'utf8');
    const parsed = JSON.parse(raw);
    const def = defaultConfig();
    config = { ...def, ...parsed, menuPrefs: { ...def.menuPrefs, ...(parsed.menuPrefs || {}) }, notchTabs: { ...def.notchTabs, ...(parsed.notchTabs || {}) } };
    // M7: Kullanıcının sildiği kurallar (boş liste) varsayılanlarla ezilmez
    if (!Array.isArray(config.rules)) {
      config.rules = DEFAULT_RULES;
    }
    if (!config.profiles || typeof config.profiles !== 'object') {
      config.profiles = {};
    }
  } catch {
    config = defaultConfig();
  }
}

function persistConfig() {
  try {
    fs.mkdirSync(path.dirname(getConfigPath()), { recursive: true });
    fs.writeFileSync(getConfigPath(), JSON.stringify(config, null, 2), 'utf8');
  } catch {}
}

function broadcastConfig(excludeWebContents = null) {
  const targets = [mainWindow, popoverWindow];
  for (const win of targets) {
    if (win && !win.isDestroyed() && win.webContents !== excludeWebContents) {
      try { win.webContents.send('config-updated', config); } catch {}
    }
  }
}

function broadcastDisplays() {
  const targets = [mainWindow, popoverWindow];
  for (const win of targets) {
    if (win && !win.isDestroyed()) {
      try { win.webContents.send('displays-updated', displaysCache); } catch {}
    }
  }
  broadcastNotchState();
}

function broadcastNotchState() {
  if (!notchWindow || notchWindow.isDestroyed()) return;
  const anyEnabled = displaysCache.some((d) => config.profiles[d.deviceName]?.enabled);
  try {
    notchWindow.webContents.send('notch-state', {
      language: config.language,
      accentTheme: config.accentTheme,
      eyeHealthActive: anyEnabled && !isPausedForCreative && !config.editingModeEnabled,
      paused: isPausedForCreative || !!config.editingModeEnabled,
      pausedAppName: config.editingModeEnabled ? (config.language === 'en' ? 'Studio Mode' : 'Kurgu Modu') : pausedAppName,
      editingMode: !!config.editingModeEnabled,
      studioState,
      displaysCount: displaysCache.length,
      autoExpand: config.notchAutoExpand !== false,
      pinned: !!config.notchPinned,
      hudEnabled: config.notchHUDEnabled !== false,
      screenMode: config.notchScreenMode || 'followActive',
      visualStyle: config.notchVisualStyle || 'ambientGlow',
      shapeForm: config.notchShapeForm || 'classic',
      displayMode: config.notchDisplayMode || 'alwaysVisible',
      position: config.notchPosition || 'top-center',
      collapsedWidth: Number(config.notchWidth) || 240,
      collapsedHeight: Number(config.notchHeight) || 30,
      opacity: Number(config.notchOpacity) || 88,
      openDelay: Math.max(0, Math.min(600, Number(config.notchOpenDelay ?? 180))),
      closeDelay: Math.max(150, Math.min(1500, Number(config.notchCloseDelay ?? 450))),
      tabs: config.notchTabs || { media: true, calendar: true, shelf: true, display: true, shortcuts: true }
    });
  } catch {}
}

function sendNotchHUD(kind, value, label = '') {
  if (config.notchHUDEnabled === false || !notchWindow || notchWindow.isDestroyed()) return;
  try {
    notchWindow.webContents.send('notch-hud', { kind, value: Math.max(0, Math.min(100, Math.round(Number(value) || 0))), label });
  } catch {}
}

function broadcastStudioState() {
  studioState.editingMode = !!config.editingModeEnabled;
  const targets = [mainWindow, popoverWindow, notchWindow];
  for (const win of targets) {
    if (win && !win.isDestroyed()) {
      try { win.webContents.send('studio-state', studioState); } catch {}
    }
  }
}

function broadcastGammaStatus() {
  const targets = [mainWindow, popoverWindow];
  for (const win of targets) {
    if (win && !win.isDestroyed()) {
      try { win.webContents.send('gamma-status', gammaStatusByDevice); } catch {}
    }
  }
}

async function applyAllGamma() {
  if (!Array.isArray(displaysCache)) return;
  for (const d of displaysCache) {
    if (config.editingModeEnabled || isPausedForCreative || activeRuleAction === 'disable') {
      await runHelper(['reset-gamma', d.deviceName]);
      const prof = config.profiles[d.deviceName];
      gammaStatusByDevice[d.deviceName] = (prof && prof.enabled) ? 'suspended' : 'off';
      continue;
    }
    if (activeRuleAction && PRESETS[activeRuleAction]) {
      const p = PRESETS[activeRuleAction];
      const r = await runHelper([
        'set-gamma', d.deviceName,
        String(p.strength), String(p.overallDim), String(p.clarity), String(p.threshold), String(p.warmth)
      ]);
      noteGammaResult(d, r);
      continue;
    }
    const prof = config.profiles[d.deviceName];
    if (!prof || !prof.enabled) {
      await runHelper(['reset-gamma', d.deviceName]);
      gammaStatusByDevice[d.deviceName] = 'off';
    } else {
      const r = await runHelper([
        'set-gamma',
        d.deviceName,
        String(prof.strength ?? 0.72),
        String(prof.overallDim ?? 0.22),
        String(prof.clarity ?? 0.65),
        String(prof.threshold ?? 0.56),
        String(prof.warmth ?? 0.22)
      ]);
      noteGammaResult(d, r);
    }
  }
  broadcastGammaStatus();
  broadcastNotchState();
}

// M8: SetDeviceGammaRamp başarısızsa (HDR / Otomatik Renk Yönetimi açık) kullanıcı bir kez uyarılır
const gammaWarned = new Set();
function noteGammaResult(d, r) {
  const failed = !r || r.error || r.ok === false;
  if (!failed) {
    gammaWarned.delete(d.deviceName);
    gammaStatusByDevice[d.deviceName] = 'applied';
    return;
  }
  gammaStatusByDevice[d.deviceName] = 'blocked_hdr';
  logEvent(`Gama uygulanamadı: ${d.deviceName} (${(r && r.error) || 'ok=false'})`);
  if (gammaWarned.has(d.deviceName)) return;
  gammaWarned.add(d.deviceName);
  const isTR = config.language !== 'en';
  try {
    if (Notification.isSupported()) {
      new Notification({
        title: isTR ? 'Göz Sağlığı kısması uygulanamadı' : 'Eye-care dimming could not be applied',
        body: isTR
          ? `${d.name || d.deviceName}: Windows HDR veya Otomatik Renk Yönetimi açıkken gama ayarı engellenir. Ayarlar > Ekran'dan HDR'yi kapatıp yeniden deneyin.`
          : `${d.name || d.deviceName}: Windows blocks gamma changes while HDR or Auto Color Management is on. Turn off HDR in Settings > Display and try again.`,
        silent: true
      }).show();
    }
  } catch {}
}

async function resetAllGamma() {
  if (!Array.isArray(displaysCache)) return;
  for (const d of displaysCache) {
    await runHelper(['reset-gamma', d.deviceName], 2000);
  }
}

function updateEyeRestTimer() {
  if (eyeRestTimer) {
    clearInterval(eyeRestTimer);
    eyeRestTimer = null;
  }
  if (config.eyeRestReminderEnabled && !config.editingModeEnabled) {
    eyeRestTimer = setInterval(() => showEyeRestNotification(), 20 * 60 * 1000);
  }
}

function startStudioHealthPolling() {
  if (studioPollTimer) clearInterval(studioPollTimer);
  const poll = async () => {
    if (isStudioPolling || isQuitting || process.platform !== 'win32') return;
    isStudioPolling = true;
    try {
      const alertsOn = config.batteryThermalAlertsEnabled !== false;
      const renderOn = config.renderIndicatorEnabled !== false;
      if (alertsOn) {
        const h = await runHelper(['system-health'], 2500);
        if (h && !h.error) {
          studioState.hasBattery = !!h.hasBattery;
          studioState.batteryPercent = typeof h.batteryPercent === 'number' ? h.batteryPercent : null;
          studioState.isCharging = !!h.isCharging;
          studioState.thermalAvailable = !!h.thermalAvailable;
          studioState.thermalCelsius = typeof h.thermalCelsius === 'number' ? h.thermalCelsius : null;
          studioState.thermalSource = typeof h.thermalSource === 'string' ? h.thermalSource : '';

          if (studioState.thermalAvailable && studioState.thermalCelsius !== null) {
            const c = studioState.thermalCelsius;
            const nextLevel = c >= 95 ? 'critical' : (c >= 85 ? 'serious' : 'none');
            studioState.thermalWarning = nextLevel;
            if (c < 80) {
              lastAlertedThermalWin = 'none';
            } else if (nextLevel !== 'none' && nextLevel !== lastAlertedThermalWin) {
              lastAlertedThermalWin = nextLevel;
              const isTR = config.language !== 'en';
              const isCrit = nextLevel === 'critical';
              try {
                if (Notification.isSupported()) {
                  new Notification({
                    title: isCrit
                      ? (isTR ? `Kritik Isınma: ${c.toFixed(1)}°C` : `Critical Thermal Warning: ${c.toFixed(1)}°C`)
                      : (isTR ? `Yüksek Sıcaklık: ${c.toFixed(1)}°C` : `High Temperature Warning: ${c.toFixed(1)}°C`),
                    body: isTR
                      ? 'ACPI Termal Bölge sıcaklığı yükseldi — soğutma ve hava akışını kontrol edin.'
                      : 'ACPI Thermal Zone temperature is elevated — check cooling and airflow.',
                    silent: true
                  }).show();
                }
              } catch {}
              logEvent(`Termal uyarı (${studioState.thermalSource || 'ACPI Thermal Zone'}): ${c.toFixed(1)}°C (${nextLevel})`);
            }
          } else {
            studioState.thermalWarning = 'none';
            lastAlertedThermalWin = 'none';
          }

          const thr = Math.max(10, Math.min(35, Number(config.lowBatteryThreshold) || 20));
          const isLow = studioState.hasBattery && studioState.batteryPercent !== null && !studioState.isCharging && studioState.batteryPercent <= thr;
          studioState.lowBatteryWarning = isLow;
          if (studioState.isCharging || (studioState.batteryPercent !== null && studioState.batteryPercent >= thr + 5)) {
            didAlertLowBatteryWin = false;
          } else if (isLow && !didAlertLowBatteryWin) {
            didAlertLowBatteryWin = true;
            const isTR = config.language !== 'en';
            try {
              if (Notification.isSupported()) {
                new Notification({
                  title: isTR ? `Düşük Pil: %${studioState.batteryPercent}` : `Low Battery: ${studioState.batteryPercent}%`,
                  body: isTR ? 'Kurgu veya render öncesi güç adaptörünü bağlayın.' : 'Connect power before editing or rendering.',
                  silent: true
                }).show();
              }
            } catch {}
            logEvent(`Pil uyarısı: %${studioState.batteryPercent}`);
          }
        }
      } else {
        studioState.lowBatteryWarning = false;
      }

      if (renderOn) {
        const r = await runHelper(['render-status'], 2500);
        if (r && !r.error && r.active) {
          renderIdleStreakWin = 0;
          if (!renderStartMs || renderActiveAppWin !== r.appName) {
            renderStartMs = Date.now();
            renderActiveAppWin = r.appName || '';
          }
          studioState.renderActive = true;
          studioState.renderAppName = r.appName || '';
          studioState.renderProgressPercent = typeof r.progressPercent === 'number' ? r.progressPercent : null;
          studioState.renderElapsedSeconds = Math.max(0, Math.floor((Date.now() - renderStartMs) / 1000));
        } else if (renderStartMs) {
          renderIdleStreakWin += 1;
          if (renderIdleStreakWin >= 2) {
            const durSec = Math.floor((Date.now() - renderStartMs) / 1000);
            const doneApp = renderActiveAppWin;
            renderStartMs = 0;
            renderActiveAppWin = '';
            renderIdleStreakWin = 0;
            studioState.renderActive = false;
            studioState.renderAppName = '';
            studioState.renderProgressPercent = null;
            studioState.renderElapsedSeconds = 0;
            if (durSec >= 20) {
              const isTR = config.language !== 'en';
              try {
                if (Notification.isSupported()) {
                  new Notification({
                    title: isTR ? 'Render / İşlem Tamamlandı' : 'Render / Task Finished',
                    body: isTR ? `${doneApp} işlemi tamamlandı.` : `${doneApp} task completed.`,
                    silent: false
                  }).show();
                }
              } catch {}
              logEvent(`Render göstergesi: ${doneApp} tamamlandı.`);
            }
          }
        } else {
          studioState.renderActive = false;
          studioState.renderAppName = '';
          studioState.renderProgressPercent = null;
          studioState.renderElapsedSeconds = 0;
        }
      } else {
        studioState.renderActive = false;
        studioState.renderAppName = '';
        studioState.renderProgressPercent = null;
        studioState.renderElapsedSeconds = 0;
        renderStartMs = 0;
      }
      broadcastStudioState();
      broadcastNotchState();
    } finally {
      isStudioPolling = false;
    }
  };
  poll();
  studioPollTimer = setInterval(poll, 6000);
}

function showEyeRestNotification() {
  const isTR = config.language !== 'en';
  try {
    if (Notification.isSupported()) {
      new Notification({
        title: isTR ? 'NotchDisplay — 20-20-20 Göz Dinlendirme' : 'NotchDisplay — 20-20-20 Eye Rest',
        body: isTR
          ? '20 saniye boyunca 6 metre uzağa bakarak gözlerini dinlendir.'
          : 'Look 20 feet (6m) away for 20 seconds to relax your eyes.'
      }).show();
    }
  } catch {}
}

function startRuleAndCreativePolling() {
  if (pollTimer) clearInterval(pollTimer);
  pollTimer = setInterval(async () => {
    if (isRulePolling || isQuitting) return;
    isRulePolling = true;
    try {
      const res = await runHelper(['frontmost-app'], 2500);
      const proc = String(res.processName || '').toLowerCase();

      let nextPaused = false;
      let nextApp = '';
      let nextRuleAction = null;

      const matchedRule = (config.rules || []).find(
        (r) => r.enabled && r.processName && proc === String(r.processName).toLowerCase()
      );
      if (matchedRule) {
        nextRuleAction = matchedRule.action;
        if (matchedRule.action === 'disable') {
          nextPaused = true;
          nextApp = matchedRule.appName || matchedRule.processName;
        }
      } else if (config.pauseInCreativeApps && CREATIVE_PROCESSES.has(proc)) {
        nextPaused = true;
        nextApp = proc === 'afterfx' ? 'After Effects' : proc === 'adobe premiere pro' ? 'Premiere Pro' : proc;
        nextRuleAction = 'disable';
      }

      if (nextPaused !== isPausedForCreative || nextRuleAction !== activeRuleAction || nextApp !== pausedAppName) {
        isPausedForCreative = nextPaused;
        pausedAppName = nextApp;
        activeRuleAction = nextRuleAction;
        logEvent(`Rule state changed: paused=${nextPaused} app=${nextApp} action=${nextRuleAction || 'none'}`);
        await applyAllGamma();
        if (mainWindow && !mainWindow.isDestroyed()) {
          mainWindow.webContents.send('pause-state', { paused: isPausedForCreative, appName: pausedAppName });
        }
      }
    } finally {
      isRulePolling = false;
    }
  }, 3000);
}

// ---------- Floating Dynamic Notch Hub Window (Windows) ----------
function resolveNotchTargetDisplay() {
  const allDisplays = screen.getAllDisplays();
  const primary = screen.getPrimaryDisplay();
  const mode = config.notchScreenMode || 'followActive';
  if (mode === 'primaryOnly' || allDisplays.length <= 1) return primary;
  if (mode === 'externalFirst') {
    return allDisplays.find((d) => d.id !== primary.id) || primary;
  }
  if (mode === 'followActive') {
    try {
      const pt = screen.getCursorScreenPoint();
      return screen.getDisplayNearestPoint(pt) || primary;
    } catch {
      return primary;
    }
  }
  const idx = Math.max(0, Math.min(allDisplays.length - 1, Number(config.notchDisplayIndex) || 0));
  return allDisplays[idx] || primary;
}

function positionNotchWindow(expanded = false) {
  if (!notchWindow || notchWindow.isDestroyed()) return;
  isNotchExpandedState = Boolean(expanded || config.notchPinned);
  const target = resolveNotchTargetDisplay();
  lastTrackedDisplayId = target?.id ?? null;
  const bounds = target.bounds;
  const isExp = isNotchExpandedState;
  const w = isExp ? 550 : Math.max(180, Math.min(360, Number(config.notchWidth) || 240));
  const h = isExp ? 276 : Math.max(24, Math.min(44, Number(config.notchHeight) || 30));
  const pos = config.notchPosition || 'top-center';

  let x = Math.round(bounds.x + (bounds.width - w) / 2);
  let y = bounds.y;
  if (pos === 'top-left') x = bounds.x + 16;
  else if (pos === 'top-right') x = bounds.x + bounds.width - w - 16;
  else if (pos === 'bottom-center') y = bounds.y + bounds.height - h;

  try {
    // Toggle resizable around setBounds so Windows HiDPI never ignores size changes
    notchWindow.setResizable(true);
    notchWindow.setBounds({ x, y, width: w, height: h }, false);
    notchWindow.setResizable(false);
    notchWindow.setAlwaysOnTop(true, 'screen-saver');
  } catch {}
}

function updateNotchScreenTracker() {
  if (screenTrackTimer) {
    clearInterval(screenTrackTimer);
    screenTrackTimer = null;
  }
  if (config.notchHubEnabled === false || (config.notchScreenMode || 'followActive') !== 'followActive') return;
  screenTrackTimer = setInterval(() => {
    if (isQuitting || !notchWindow || notchWindow.isDestroyed() || isNotchExpandedState) return;
    if (screen.getAllDisplays().length <= 1) return;
    const target = resolveNotchTargetDisplay();
    if (target && target.id !== lastTrackedDisplayId) {
      positionNotchWindow(false);
    }
  }, 650);
}

function syncNotchWindow() {
  if (config.notchHubEnabled === false) {
    if (notchWindow && !notchWindow.isDestroyed()) {
      notchWindow.close();
      notchWindow = null;
    }
    return;
  }
  if (notchWindow && !notchWindow.isDestroyed()) {
    positionNotchWindow(!!config.notchPinned);
    if (!notchWindow.isVisible()) {
      notchWindow.showInactive();
    }
    broadcastNotchState();
    return;
  }
  const initW = Math.max(180, Math.min(360, Number(config.notchWidth) || 240));
  const initH = Math.max(24, Math.min(44, Number(config.notchHeight) || 30));
  notchWindow = new BrowserWindow({
    width: initW,
    height: initH,
    minWidth: 120,
    minHeight: 24,
    show: false,
    frame: false,
    transparent: true,
    backgroundColor: '#00000000',
    resizable: true,
    movable: false,
    minimizable: false,
    maximizable: false,
    focusable: true,
    alwaysOnTop: true,
    skipTaskbar: true,
    hasShadow: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });
  notchWindow.setAlwaysOnTop(true, 'screen-saver');
  notchWindow.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
  notchWindow.loadFile(path.join(__dirname, 'renderer', 'notch.html'));
  notchWindow.once('ready-to-show', () => {
    if (!notchWindow || notchWindow.isDestroyed()) return;
    positionNotchWindow(!!config.notchPinned);
    notchWindow.showInactive();
    broadcastNotchState();
  });
  notchWindow.webContents.on('did-finish-load', () => broadcastNotchState());
  notchWindow.on('closed', () => { notchWindow = null; });
}

function createWindow(startHidden = false) {
  const winOpts = {
    width: 900,
    height: 640,
    show: !startHidden,
    skipTaskbar: !config.showTaskbarIcon,
    minWidth: 760,
    minHeight: 540,
    title: config.language === 'en' ? 'NotchDisplay — Settings' : 'NotchDisplay — Ayarlar',
    icon: getAssetPath('AppIcon.ico'),
    backgroundColor: '#18191d',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  };
  if (isWindows11Build22621Plus()) {
    winOpts.backgroundMaterial = 'acrylic';
  }
  mainWindow = new BrowserWindow(winOpts);

  mainWindow.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  mainWindow.on('close', (e) => {
    if (!isQuitting) {
      e.preventDefault();
      mainWindow.hide();
    }
  });
}

function normalizeDisplays(rawList) {
  if (Array.isArray(rawList) && rawList.length > 0) {
    return rawList.map((d, i) => {
      const hz = Number(d.refreshRateHz ?? d.refreshRate ?? 60) || 60;
      const rates = Array.isArray(d.availableRefreshRates) && d.availableRefreshRates.length
        ? d.availableRefreshRates
        : (Array.isArray(d.supportedRates) && d.supportedRates.length ? d.supportedRates : [hz]);
      const rot = Number(d.rotationDegrees ?? d.rotation ?? 0) || 0;
      const ddc = Boolean(d.supportsDDC ?? d.ddcSupported);
      return {
        ...d,
        index: d.index ?? i,
        refreshRateHz: hz,
        refreshRate: hz,
        availableRefreshRates: rates,
        supportedRates: rates,
        rotationDegrees: rot,
        rotation: rot,
        supportsDDC: ddc,
        ddcSupported: ddc
      };
    });
  }
  return screen.getAllDisplays().map((sd, i) => ({
    index: i,
    deviceName: `\\\\.\\DISPLAY${i + 1}`,
    name: sd.label || (i === 0 ? 'Ana Ekran' : `Ekran ${i + 1}`),
    originX: sd.bounds.x,
    originY: sd.bounds.y,
    width: sd.bounds.width,
    height: sd.bounds.height,
    refreshRateHz: sd.displayFrequency || 60,
    refreshRate: sd.displayFrequency || 60,
    availableRefreshRates: [sd.displayFrequency || 60],
    supportedRates: [sd.displayFrequency || 60],
    rotationDegrees: sd.rotation || 0,
    rotation: sd.rotation || 0,
    isPrimary: i === 0,
    supportsDDC: false,
    ddcSupported: false,
    brightness: 75,
    contrast: 50
  }));
}

function togglePopoverWindow() {
  if (popoverWindow && !popoverWindow.isDestroyed()) {
    if (popoverWindow.isVisible()) {
      popoverWindow.hide();
      return;
    }
  } else {
    // Do NOT combine transparent: true with backgroundMaterial: 'acrylic' (causes invisible/frozen DWM window on Windows)
    popoverWindow = new BrowserWindow({
      width: 368,
      height: 560,
      show: false,
      frame: false,
      transparent: true,
      resizable: false,
      minimizable: false,
      maximizable: false,
      alwaysOnTop: true,
      skipTaskbar: true,
      backgroundColor: '#00000000',
      webPreferences: {
        preload: path.join(__dirname, 'preload.js'),
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: true
      }
    });
    popoverWindow.loadFile(path.join(__dirname, 'renderer', 'popover.html'));
    popoverWindow.on('blur', () => {
      if (popoverWindow && !popoverWindow.isDestroyed() && popoverWindow.isVisible()) {
        popoverWindow.hide();
      }
    });
    popoverWindow.on('closed', () => { popoverWindow = null; });
  }

  // M9: Açılır pencere tepsi simgesinin (veya imlecin) bulunduğu ekranda, görev çubuğu kenarına göre açılır
  let anchor = screen.getCursorScreenPoint();
  try {
    const tb = tray && !tray.isDestroyed() ? tray.getBounds() : null;
    if (tb && tb.width > 0) anchor = { x: tb.x + Math.round(tb.width / 2), y: tb.y + Math.round(tb.height / 2) };
  } catch {}
  const disp = screen.getDisplayNearestPoint(anchor);
  const work = disp.workArea;
  const bounds = disp.bounds;
  const w = 368;
  const h = Math.min(580, work.height - 24);
  const taskbarTop = work.y > bounds.y;
  const taskbarLeft = work.x > bounds.x;
  const x = taskbarLeft ? Math.round(work.x + 12) : Math.round(Math.min(work.x + work.width - w - 12, Math.max(work.x + 12, anchor.x - w / 2)));
  const y = taskbarTop ? Math.round(work.y + 12) : Math.round(work.y + work.height - h - 12);
  popoverWindow.setBounds({ x, y, width: w, height: h }, false);
  popoverWindow.show();
  popoverWindow.focus();
}

function createTray() {
  const iconPath = getAssetPath('tray-icon.png');
  const icon = fs.existsSync(iconPath) ? nativeImage.createFromPath(iconPath) : nativeImage.createEmpty();
  tray = new Tray(icon);
  tray.on('click', () => togglePopoverWindow());
  refreshTrayMenu();
}

// H10: Tepsi menüsü ve pencere başlığı dil değişiminde yenilenir
function refreshTrayMenu() {
  if (!tray || tray.isDestroyed()) return;
  const en = config.language === 'en';
  tray.setToolTip(en ? 'NotchDisplay — Quick Control' : 'NotchDisplay — Hızlı Kontrol');
  const menu = Menu.buildFromTemplate([
    { label: en ? 'Quick Control Panel' : 'Hızlı Kontrol Paneli', click: () => togglePopoverWindow() },
    { label: en ? 'NotchDisplay — Settings' : 'NotchDisplay — Ayarlar', click: () => { mainWindow?.show(); mainWindow?.focus(); } },
    { type: 'separator' },
    { label: en ? 'Quit' : 'Çıkış', click: () => { isQuitting = true; app.quit(); } }
  ]);
  tray.setContextMenu(menu);
  if (mainWindow && !mainWindow.isDestroyed()) mainWindow.setTitle(en ? 'NotchDisplay — Settings' : 'NotchDisplay — Ayarlar');
}

// ---------- Rate-Limit-Free SHA-256 Verified In-Place Auto-Updater ----------
function isNewerVersion(remote, current) {
  const pa = String(remote || '').replace(/^[vV]/, '').split('.').map((n) => parseInt(n, 10) || 0);
  const pb = String(current || '').replace(/^[vV]/, '').split('.').map((n) => parseInt(n, 10) || 0);
  for (let i = 0; i < Math.max(pa.length, pb.length); i += 1) {
    if ((pa[i] || 0) !== (pb[i] || 0)) return (pa[i] || 0) > (pb[i] || 0);
  }
  return false;
}

function computeFileSha256(filePath) {
  return new Promise((resolve, reject) => {
    const h = crypto.createHash('sha256');
    const s = fs.createReadStream(filePath);
    s.on('data', (d) => h.update(d));
    s.on('error', reject);
    s.on('end', () => resolve(h.digest('hex')));
  });
}

function fetchHttpsFollow(targetUrl, options = {}, redirects = 0) {
  return new Promise((resolve, reject) => {
    if (redirects > 8) return reject(new Error('Too many redirects'));
    const headers = { 'User-Agent': `NotchDisplay/${app.getVersion()}`, ...(options.headers || {}) };
    const req = https.request(targetUrl, { method: options.method || 'GET', headers, timeout: 25000 }, (res) => {
      if ([301, 302, 303, 307, 308].includes(res.statusCode) && res.headers.location) {
        res.resume();
        const next = new URL(res.headers.location, targetUrl).toString();
        return resolve(fetchHttpsFollow(next, options, redirects + 1));
      }
      resolve({ res, finalUrl: targetUrl });
    });
    req.on('error', reject);
    req.on('timeout', () => req.destroy(new Error('Timeout')));
    req.end();
  });
}

function broadcastUpdateState() {
  if (mainWindow && !mainWindow.isDestroyed()) {
    try { mainWindow.webContents.send('update-state', updateState); } catch {}
  }
}

async function downloadAndVerifyUpdate(assetUrl, assetName, expectedSha256) {
  const dir = path.join(app.getPath('userData'), 'updates');
  fs.mkdirSync(dir, { recursive: true });
  const dest = path.join(dir, assetName);
  if (fs.existsSync(dest)) {
    if (!expectedSha256 || (await computeFileSha256(dest)).toLowerCase() === expectedSha256.toLowerCase()) {
      return dest;
    }
  }
  const tmp = `${dest}.part`;
  const { res } = await fetchHttpsFollow(assetUrl);
  if (res.statusCode >= 400) { res.resume(); throw new Error(`HTTP ${res.statusCode}`); }
  const total = parseInt(res.headers['content-length'] || '0', 10) || 0;
  let got = 0;
  await new Promise((resolve, reject) => {
    const out = fs.createWriteStream(tmp);
    res.on('data', (c) => {
      got += c.length;
      if (total > 0) {
        updateState.progress = Math.round((got / total) * 100);
        broadcastUpdateState();
      }
    });
    res.on('error', reject);
    out.on('error', reject);
    out.on('finish', resolve);
    res.pipe(out);
  });
  if (expectedSha256) {
    const actual = await computeFileSha256(tmp);
    if (actual.toLowerCase() !== expectedSha256.toLowerCase()) {
      try { fs.unlinkSync(tmp); } catch {}
      throw new Error('SHA-256 verification failed');
    }
  }
  if (fs.existsSync(dest)) fs.unlinkSync(dest);
  fs.renameSync(tmp, dest);
  return dest;
}

function cleanupLegacyStartupEntries() {
  if (process.platform !== 'win32') return;
  const ps = `
    $runPath = 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Run'
    $props = Get-ItemProperty -Path $runPath -ErrorAction SilentlyContinue
    if ($props) {
      foreach ($p in $props.PSObject.Properties) {
        if ($p.Name -match 'Monit|MonitorStudio|Monitor Studio' -or "$($p.Value)" -match 'Monit.*St.*dyo|MonitorStudio') {
          Remove-ItemProperty -Path $runPath -Name $p.Name -ErrorAction SilentlyContinue
        }
      }
    }
    $startupDir = [Environment]::GetFolderPath('Startup')
    Get-ChildItem -Path $startupDir -Filter '*Monit*' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
  `;
  spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', ps], { windowsHide: true });
}

function getUpdateAttemptFile() {
  return path.join(app.getPath('userData'), 'update-attempt.json');
}

function readUpdateAttempt() {
  try { return JSON.parse(fs.readFileSync(getUpdateAttemptFile(), 'utf8')); } catch { return { version: '', attempts: 0, timestamp: 0 }; }
}

function recordUpdateAttempt(version) {
  const prev = readUpdateAttempt();
  const recent = prev.version === version && (Date.now() - (prev.timestamp || 0)) < 6 * 60 * 60 * 1000;
  const next = { version, attempts: recent ? (prev.attempts || 0) + 1 : 1, timestamp: Date.now() };
  try { fs.writeFileSync(getUpdateAttemptFile(), JSON.stringify(next), 'utf8'); } catch {}
}

function shouldSkipAutoInstallLoop(version) {
  const prev = readUpdateAttempt();
  return prev.version === version && (prev.attempts || 0) >= 3 && (Date.now() - (prev.timestamp || 0)) < 6 * 60 * 60 * 1000;
}

async function applyWindowsUpdateAndExit(installerPath, { relaunch = true, exit = true } = {}) {
  if (updateState.status === 'installing') return;
  updateState = { ...updateState, status: 'installing' };
  broadcastUpdateState();
  recordUpdateAttempt(updateState.latestVersion || '');

  try {
    await updateWorker.prepare(app.getPath('userData'), {
      file: installerPath, sha: updateState.sha, version: updateState.latestVersion, relaunch
    }, 'NotchDisplay.exe', '--background');
    logEvent(`Güncelleme uygulanıyor: v${updateState.latestVersion} (yeniden açma: ${relaunch})`);
  } catch (err) {
    logEvent(`Updater.exe başlatılamadı: ${err.message}`);
    updateState = { ...updateState, status: 'ready' };
    return;
  }
  if (!exit) return;
  isQuitting = true;
  if (pollTimer) clearInterval(pollTimer);
  if (studioPollTimer) clearInterval(studioPollTimer);
  if (screenTrackTimer) clearInterval(screenTrackTimer);
  if (eyeRestTimer) clearInterval(eyeRestTimer);
  if (updateCheckTimer) clearInterval(updateCheckTimer);
  stopScreenshotShelfWatchers();
  await Promise.race([resetAllGamma(), new Promise(resolve => setTimeout(resolve, 4000))]).catch(() => {});
  if (tray) { try { tray.destroy(); } catch {} tray = null; }
  for (const w of BrowserWindow.getAllWindows()) {
    try { w.destroy(); } catch {}
  }
  setTimeout(() => app.exit(0), 150);
}

/** Hazır güncelleme: kullanıcı ≥2 dk boştaysa ve kreatif uygulama açık değilse sessizce kur (arka plan). */
let idleApplyTimer = null;
function scheduleIdleUpdateApply() {
  if (idleApplyTimer) return;
  idleApplyTimer = setInterval(() => {
    if (updateState.status !== 'ready' || !updateState.installerPath || !fs.existsSync(updateState.installerPath)) return;
    if (config.autoUpdateEnabled === false || isPausedForCreative || shouldSkipAutoInstallLoop(updateState.latestVersion)) return;
    let idleSec = 0;
    try { idleSec = powerMonitor.getSystemIdleTime(); } catch {}
    if (idleSec >= 120) applyWindowsUpdateAndExit(updateState.installerPath, { relaunch: true });
  }, 30000);
}

async function checkGitHubUpdates(autoDownload = true, interactive = false) {
  if (['checking', 'downloading', 'installing'].includes(updateState.status)) {
    return { ok: true, currentVersion: app.getVersion(), ...updateState };
  }
  const isPortable = Boolean(process.env.PORTABLE_EXECUTABLE_FILE);
  updateState = { ...updateState, status: 'checking' };
  broadcastUpdateState();
  try {
    const { res, finalUrl } = await fetchHttpsFollow(`https://github.com/${GITHUB_REPO}/releases/latest`, { method: 'HEAD' });
    res.resume();
    const tagMatch = String(finalUrl || '').match(/\/releases\/tag\/([^/?#]+)/i);
    if (!tagMatch) throw new Error('No release tag');
    const rawTag = decodeURIComponent(tagMatch[1]);
    const remote = rawTag.replace(/^[vV]/, '').trim();
    if (!/^\d+\.\d+\.\d+$/.test(remote)) throw new Error('Invalid version');
    const hasUpdate = Boolean(remote && isNewerVersion(remote, app.getVersion()));
    const releaseUrl = finalUrl;
    if (!hasUpdate) {
      updateState = { status: 'upToDate', latestVersion: app.getVersion(), installerPath: '', url: releaseUrl, progress: 100 };
      broadcastUpdateState();
      return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: false, url: releaseUrl };
    }
    const assetRegex = isPortable ? /portable.*\.exe$/i : /setup.*\.exe$/i;
    let setupName = isPortable ? `NotchDisplay-Portable-v${remote}.exe` : `NotchDisplay-Setup-v${remote}.exe`;
    // C3: Fail-closed — SHA256SUMS.txt alınamazsa veya TEK eşleşen paket yoksa hiçbir şey kurulmaz
    let expectedSha = '';
    {
      const { res: sr } = await fetchHttpsFollow(`https://github.com/${GITHUB_REPO}/releases/download/${rawTag}/SHA256SUMS.txt`);
      if (sr.statusCode !== 200) { sr.resume(); throw new Error(`SHA256SUMS HTTP ${sr.statusCode}`); }
      let st = '';
      for await (const c of sr) { st += c; if (st.length > 256 * 1024) throw new Error('SHA256SUMS too large'); }
      const matches = [];
      for (const line of st.split(/\r?\n/)) {
        const m = line.trim().match(/^([a-f0-9]{64})\s+\*?(.+)$/i);
        if (m && m[2].trim() === setupName && assetRegex.test(m[2].trim())) matches.push({ sha: m[1].toLowerCase(), name: m[2].trim() });
      }
      if (matches.length !== 1) throw new Error('No verifiable Windows package in SHA256SUMS');
      expectedSha = matches[0].sha;
      setupName = matches[0].name;
    }
    if (!/^[a-f0-9]{64}$/.test(expectedSha)) throw new Error('Missing SHA-256');
    const ghName = setupName.replace(/\s+/g, '.');
    const setupUrl = `https://github.com/${GITHUB_REPO}/releases/download/${rawTag}/${encodeURIComponent(ghName)}`;
    if (autoDownload) {
      updateState = { status: 'downloading', latestVersion: remote, installerPath: '', url: releaseUrl, progress: 0 };
      broadcastUpdateState();
      const dest = await downloadAndVerifyUpdate(setupUrl, ghName, expectedSha);
      updateState = { status: 'ready', latestVersion: remote, installerPath: dest, sha: expectedSha, url: releaseUrl, progress: 100 };
      broadcastUpdateState();
      const isTR = config.language !== 'en';
      if (interactive) {
        // Kullanıcı "Güncelle" dedi: hemen kur ve yeniden aç
        setTimeout(() => applyWindowsUpdateAndExit(dest, { relaunch: true }), 800);
      } else {
        // Arka plan: kullanıcı boştayken veya uygulama kapanırken sessizce kurulacak
        scheduleIdleUpdateApply();
        if (lastNotifiedUpdateVersion !== remote) {
          lastNotifiedUpdateVersion = remote;
          logEvent(`Güncelleme hazır: v${remote}`);
          try {
            if (Notification.isSupported()) {
              new Notification({
                title: isTR ? `NotchDisplay v${remote} hazır` : `NotchDisplay v${remote} ready`,
                body: isTR ? 'Güncelleme doğrulandı; bilgisayar boştayken veya uygulama kapanırken otomatik kurulacak.' : 'Update verified; it will install automatically when your PC is idle or the app quits.',
                silent: true
              }).show();
            }
          } catch {}
        }
      }
      return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: true, ready: true, url: releaseUrl };
    }
    updateState = { status: 'ready', latestVersion: remote, installerPath: '', url: releaseUrl, progress: 0 };
    broadcastUpdateState();
    return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: true, url: releaseUrl };
  } catch (err) {
    logEvent(`Güncelleme kontrolü başarısız: ${err.message}`);
    updateState = { ...updateState, status: 'idle' };
    broadcastUpdateState();
    return { ok: false, currentVersion: app.getVersion(), error: err.message };
  }
}

function buildDiagnosticSummary(userNote = '') {
  return [
    `NotchDisplay Windows Diagnostic Report`,
    `Version: v${app.getVersion()}`,
    `OS: Windows ${os.release()} (${process.arch})`,
    `Displays: ${displaysCache.length}`,
    `Notch Hub Enabled: ${config.notchHubEnabled !== false}`,
    `Active Rules: ${(config.rules || []).filter((r) => r.enabled).length}`,
    userNote ? `\nUser Note:\n${userNote}` : '',
    `\nRecent Log:\n${eventLog.slice(-40).join('\n') || '(empty)'}`
  ].filter(Boolean).join('\n');
}

// M11: Tek Pomodoro (25 dk odak / 5 dk mola döngüsü) — Ayarlar ve Çentik aynı zamanlayıcıyı gösterir
let pomo = { running: false, isBreak: false, remaining: 25 * 60 };
let pomoTimer = null;
function broadcastPomo() {
  for (const w of BrowserWindow.getAllWindows()) {
    try { if (!w.isDestroyed()) w.webContents.send('pomodoro-state', pomo); } catch {}
  }
}
function pomoTick() {
  if (pomo.remaining > 0) {
    pomo = { ...pomo, remaining: pomo.remaining - 1 };
  } else {
    const isBreak = !pomo.isBreak;
    pomo = { ...pomo, isBreak, remaining: isBreak ? 5 * 60 : 25 * 60 };
    const en = config.language === 'en';
    try {
      if (Notification.isSupported()) {
        new Notification({
          title: isBreak ? (en ? 'Break time (5 min)' : 'Mola zamanı (5 dk)') : (en ? 'Focus starts (25 min)' : 'Odak başlıyor (25 dk)'),
          body: en ? 'Look 20 feet away for 20 seconds.' : 'Gözlerini 20 saniye uzağa odakla.',
          silent: false
        }).show();
      }
    } catch {}
  }
  broadcastPomo();
}

function registerIpcHandlers() {
  ipcMain.handle('pomodoro-get', () => pomo);
  ipcMain.handle('pomodoro-toggle', () => {
    if (pomo.running) { clearInterval(pomoTimer); pomoTimer = null; pomo = { ...pomo, running: false }; }
    else { pomo = { ...pomo, running: true }; pomoTimer = setInterval(pomoTick, 1000); }
    broadcastPomo();
    return pomo;
  });
  ipcMain.handle('pomodoro-reset', () => {
    if (pomoTimer) { clearInterval(pomoTimer); pomoTimer = null; }
    pomo = { running: false, isBreak: false, remaining: 25 * 60 };
    broadcastPomo();
    return pomo;
  });
  ipcMain.handle('get-app-info', () => ({
    version: app.getVersion(),
    platform: process.platform,
    repo: GITHUB_REPO,
    paused: isPausedForCreative,
    pausedAppName
  }));

  ipcMain.handle('get-displays', async () => {
    const res = await runHelper(['list']);
    displaysCache = normalizeDisplays(res);
    broadcastNotchState();
    return displaysCache;
  });

  ipcMain.handle('get-config', () => config);

  ipcMain.handle('save-config', async (event, next) => {
    const prev = config;
    const mergedMenu = next && next.menuPrefs ? { ...(config.menuPrefs || {}), ...next.menuPrefs } : config.menuPrefs;
    const mergedTabs = next && next.notchTabs ? { ...(config.notchTabs || {}), ...next.notchTabs } : config.notchTabs;
    config = { ...config, ...next, menuPrefs: mergedMenu, notchTabs: mergedTabs };
    persistConfig();

    if (next && Object.prototype.hasOwnProperty.call(next, 'launchAtLogin') && next.launchAtLogin !== prev.launchAtLogin) {
      applyLoginItem();
    }
    if (next && Object.prototype.hasOwnProperty.call(next, 'showTaskbarIcon') && mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.setSkipTaskbar(!config.showTaskbarIcon);
    }
    if (next && (Object.prototype.hasOwnProperty.call(next, 'eyeRestReminderEnabled') || Object.prototype.hasOwnProperty.call(next, 'editingModeEnabled'))) {
      updateEyeRestTimer();
    }
    if (next && Object.prototype.hasOwnProperty.call(next, 'language')) {
      refreshTrayMenu();
      broadcastNotchState();
    }

    syncNotchWindow();
    updateNotchScreenTracker();
    syncScreenshotShelfWatchers();

    const gammaTouched = next && (
      Object.prototype.hasOwnProperty.call(next, 'profiles') ||
      Object.prototype.hasOwnProperty.call(next, 'rules') ||
      Object.prototype.hasOwnProperty.call(next, 'pauseInCreativeApps') ||
      Object.prototype.hasOwnProperty.call(next, 'editingModeEnabled')
    );
    if (gammaTouched) {
      await applyAllGamma();
    }
    broadcastStudioState();

    broadcastConfig(event?.sender || null);
    return config;
  });

  ipcMain.handle('set-brightness', async (_e, index, value) => {
    const v = Math.round(value);
    sendNotchHUD('brightness', v);
    return runHelper(['set-brightness', String(index), String(v)], 2500);
  });
  ipcMain.handle('set-contrast', async (_e, index, value) => {
    const v = Math.round(value);
    sendNotchHUD('contrast', v);
    return runHelper(['set-contrast', String(index), String(v)], 2500);
  });
  ipcMain.handle('set-rotation', async (_e, deviceName, degrees) => runHelper(['set-rotation', String(deviceName), String(degrees)], 4000));
  ipcMain.handle('set-refresh-rate', async (_e, deviceName, hz) => runHelper(['set-refresh-rate', String(deviceName), String(hz)], 4000));
  ipcMain.handle('arrange-display', async (_e, deviceName, anchorDeviceName, side) => runHelper(['arrange', String(deviceName), String(anchorDeviceName), String(side)], 4000));
  ipcMain.handle('set-primary-display', async (_e, deviceName) => runHelper(['set-primary', String(deviceName)], 4000));

  ipcMain.handle('apply-profile', async (event, deviceName, profile) => {
    if (config.profiles[deviceName]) {
      previousProfiles[deviceName] = { ...config.profiles[deviceName] };
    }
    config.profiles[deviceName] = profile;
    persistConfig();
    await applyAllGamma();
    broadcastConfig(event?.sender || null);
    return { ok: true, canUndo: !!previousProfiles[deviceName], gammaStatus: gammaStatusByDevice };
  });

  ipcMain.handle('undo-profile', async (event, deviceName) => {
    if (!previousProfiles[deviceName]) return { ok: false };
    const prev = previousProfiles[deviceName];
    delete previousProfiles[deviceName];
    config.profiles[deviceName] = prev;
    persistConfig();
    await applyAllGamma();
    broadcastConfig(event?.sender || null);
    return { ok: true, config, gammaStatus: gammaStatusByDevice };
  });

  ipcMain.handle('toggle-editing-mode', async (event, enabled) => {
    const next = typeof enabled === 'boolean' ? enabled : !config.editingModeEnabled;
    config.editingModeEnabled = next;
    persistConfig();
    updateEyeRestTimer();
    await applyAllGamma();
    broadcastStudioState();
    broadcastConfig(event?.sender || null);
    logEvent(next ? 'Kurgu Modu açıldı (orijinal renkler korunuyor).' : 'Kurgu Modu kapatıldı.');
    return { ok: true, editingMode: next, config };
  });

  ipcMain.handle('get-studio-state', () => ({ ...studioState, editingMode: !!config.editingModeEnabled }));
  ipcMain.handle('get-gamma-status', () => gammaStatusByDevice);

  ipcMain.handle('apply-preset-all', async (event, presetId) => {
    const p = PRESETS[presetId];
    if (!p) return { ok: false };
    for (const d of displaysCache) {
      config.profiles[d.deviceName] = { enabled: true, preset: presetId, ...p };
    }
    persistConfig();
    await applyAllGamma();
    broadcastConfig(event?.sender || null);
    return config;
  });

  ipcMain.handle('apply-preset-for-display', async (event, deviceName, presetId) => {
    const p = PRESETS[presetId];
    if (!p || !deviceName) return config;
    config.profiles[deviceName] = { enabled: true, preset: presetId, ...p };
    persistConfig();
    await applyAllGamma();
    broadcastConfig(event?.sender || null);
    return config;
  });

  ipcMain.handle('disable-dimming-all', async (event) => {
    for (const d of displaysCache) {
      const existing = config.profiles[d.deviceName] || {};
      config.profiles[d.deviceName] = { ...existing, enabled: false };
    }
    persistConfig();
    await resetAllGamma();
    broadcastNotchState();
    broadcastConfig(event?.sender || null);
    return config;
  });

  ipcMain.handle('toggle-popover', () => { togglePopoverWindow(); return { ok: true }; });
  ipcMain.handle('quit-app', async () => { isQuitting = true; app.quit(); return { ok: true }; });

  // Native Win32 COM audio control via NotchDisplayHelper.exe (zero PowerShell/Add-Type stalls)
  ipcMain.handle('get-audio-info', async () => {
    if (process.platform !== 'win32') return { volume: 50, muted: false, deviceName: 'Sistem Sesi' };
    const res = await runHelper(['get-volume'], 2000);
    return {
      volume: typeof res.volume === 'number' ? res.volume : 50,
      muted: Boolean(res.muted),
      deviceName: config.language === 'en' ? 'System Audio' : 'Sistem Sesi'
    };
  });

  ipcMain.handle('set-audio-volume', async (_e, percent) => {
    const clamped = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
    sendNotchHUD('volume', clamped);
    if (process.platform !== 'win32') return { ok: false };
    return runHelper(['set-volume', String(clamped)], 2000);
  });

  ipcMain.handle('copy-text', (_e, text) => {
    if (typeof text === 'string' && text.length) clipboard.writeText(text);
    return { ok: true };
  });

  ipcMain.handle('notch-set-expanded', (_e, expanded) => {
    positionNotchWindow(!!expanded);
    return { ok: true };
  });

  ipcMain.handle('show-main-window', () => {
    if (mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.show();
      mainWindow.focus();
    } else {
      createWindow(false);
    }
    return { ok: true };
  });

  // Live Windows Media (SMTC) info with overlap guard + 3s cache so PowerShell never stacks
  ipcMain.handle('get-media-info', () => new Promise((resolve) => {
    if (process.platform !== 'win32') return resolve({ title: '', artist: '', playing: false });
    const now = Date.now();
    if (isMediaFetching || (now - lastMediaAt) < 3000) {
      return resolve(lastMediaResult);
    }
    isMediaFetching = true;
    const psScript = `
      [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
      Add-Type -AssemblyName System.Runtime.WindowsRuntime
      $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation\`1' })[0]
      function Await($op, $type) { $t = $asTaskGeneric.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(1200) | Out-Null; $t.Result }
      [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime] | Out-Null
      $mgr = Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
      $sess = $mgr.GetCurrentSession()
      if ($null -eq $sess) { '{"title":"","artist":"","playing":false}'; exit }
      $props = Await ($sess.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
      $pb = $sess.GetPlaybackInfo()
      $playing = ($pb.PlaybackStatus -eq 4)
      @{ title = "$($props.Title)"; artist = "$($props.Artist)"; playing = $playing; app = "$($sess.SourceAppUserModelId)" } | ConvertTo-Json -Compress
    `;
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', psScript], { windowsHide: true, timeout: 2400 }, (err, stdout) => {
      isMediaFetching = false;
      lastMediaAt = Date.now();
      if (err || !stdout) return resolve(lastMediaResult);
      try {
        lastMediaResult = JSON.parse(stdout.trim());
        resolve(lastMediaResult);
      } catch {
        resolve(lastMediaResult);
      }
    });
  }));

  // Native Win32 media keys via NotchDisplayHelper.exe (instant, zero PowerShell compile lag)
  ipcMain.handle('media-control', async (_e, action) => {
    if (process.platform !== 'win32') return { ok: false };
    return runHelper(['media-key', String(action || '')], 2000);
  });

  ipcMain.handle('run-shortcut', (_e, id) => {
    if (process.platform !== 'win32') return { ok: false };
    if (id === 'screenshot') shell.openExternal('ms-screenclip:');
    else if (id === 'displaySettings') shell.openExternal('ms-settings:display');
    else if (id === 'soundSettings') shell.openExternal('ms-settings:sound');
    else if (id === 'calculator') spawn('calc.exe', [], { detached: true, stdio: 'ignore' }).unref();
    else if (id === 'notepad') spawn('notepad.exe', [], { detached: true, stdio: 'ignore' }).unref();
    else if (id === 'lock') spawn('rundll32.exe', ['user32.dll,LockWorkStation'], { detached: true, stdio: 'ignore' }).unref();
    return { ok: true };
  });

  // File Shelf
  ipcMain.handle('shelf-list', () => config.shelfItems || []);
  ipcMain.handle('shelf-add', (_e, filePaths) => {
    const existing = new Set((config.shelfItems || []).map((x) => x.path));
    const next = [...(config.shelfItems || [])];
    for (const p of (filePaths || [])) {
      if (!p || existing.has(p)) continue;
      next.unshift({ id: `sh-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`, path: p, name: path.basename(p) });
      existing.add(p);
    }
    config.shelfItems = next.slice(0, 20);
    persistConfig();
    return config.shelfItems;
  });
  ipcMain.handle('shelf-remove', (_e, id) => {
    config.shelfItems = (config.shelfItems || []).filter((x) => x.id !== id);
    persistConfig();
    return config.shelfItems;
  });
  ipcMain.handle('shelf-clear', () => {
    config.shelfItems = [];
    persistConfig();
    return [];
  });
  ipcMain.handle('shelf-open', (_e, p) => { if (p && fs.existsSync(p)) shell.openPath(p); return { ok: true }; });
  ipcMain.handle('shelf-reveal', (_e, p) => { if (p && fs.existsSync(p)) shell.showItemInFolder(p); return { ok: true }; });

  // Calendar Notes
  ipcMain.handle('calendar-list', () => config.calendarNotes || []);
  ipcMain.handle('calendar-add', (_e, { date, text }) => {
    const next = [{ id: `cal-${Date.now()}`, date, text }, ...(config.calendarNotes || [])].slice(0, 50);
    config.calendarNotes = next;
    persistConfig();
    return next;
  });
  ipcMain.handle('calendar-remove', (_e, id) => {
    config.calendarNotes = (config.calendarNotes || []).filter((x) => x.id !== id);
    persistConfig();
    return config.calendarNotes;
  });

  ipcMain.handle('test-eye-rest', () => { showEyeRestNotification(); return { ok: true }; });
  ipcMain.handle('screenshot-shelf-test', () => { showScreenshotShelfRecentOrPreview(); return { ok: true }; });
  ipcMain.handle('screenshot-shelf-list', () => getScreenshotShelfRecentItems());
  ipcMain.handle('screenshot-shelf-action', async (_e, payload) => {
    await handleScreenshotShelfAction(payload || {});
    return { ok: true };
  });
  ipcMain.on('screenshot-shelf-hover', (_e, hovering) => {
    screenshotShelfState.hovering = !!hovering;
    if (!screenshotShelfState.hovering && screenshotShelfState.visible && !screenshotShelfState.pinned && screenshotShelfState.remainingSeconds < 3) {
      screenshotShelfState.remainingSeconds = 3;
      broadcastScreenshotShelfState();
    }
  });
  ipcMain.on('screenshot-shelf-drag', (event, filePath) => {
    if (!filePath || !fs.existsSync(filePath)) return;
    try {
      const icon = nativeImage.createFromPath(filePath).resize({ width: 84, height: 54 });
      event.sender.startDrag({ file: filePath, icon });
    } catch {}
  });
  ipcMain.handle('check-updates', () => checkGitHubUpdates(true, true));
  ipcMain.handle('get-update-state', () => updateState);
  ipcMain.handle('install-ready-update', async () => {
    if (updateState.status === 'ready' && updateState.installerPath && fs.existsSync(updateState.installerPath)) {
      await applyWindowsUpdateAndExit(updateState.installerPath);
      return { ok: true };
    }
    if (updateState.url) shell.openExternal(updateState.url);
    return { ok: false };
  });

  ipcMain.handle('export-log', async (_e, userNote) => {
    const res = await dialog.showSaveDialog(mainWindow, {
      defaultPath: `NotchDisplay-Log-${Date.now()}.txt`,
      filters: [{ name: 'Text', extensions: ['txt'] }]
    });
    if (res.canceled || !res.filePath) return { ok: false };
    fs.writeFileSync(res.filePath, buildDiagnosticSummary(userNote), 'utf8');
    return { ok: true, path: res.filePath };
  });

  ipcMain.handle('copy-summary', (_e, userNote) => {
    clipboard.writeText(buildDiagnosticSummary(userNote));
    return { ok: true };
  });

  ipcMain.handle('open-external', (_e, url) => {
    if (typeof url === 'string' && url.startsWith('https://github.com/')) shell.openExternal(url);
  });

  ipcMain.handle('submit-feedback', (_e, payload) => {
    const title = encodeURIComponent(`[Windows v${app.getVersion()}] ${payload?.type || 'Feedback'}: ${payload?.subject || ''}`);
    const body = encodeURIComponent(buildDiagnosticSummary(payload?.message || ''));
    shell.openExternal(`https://github.com/${GITHUB_REPO}/issues/new?title=${title}&body=${body}`);
    return { ok: true };
  });
}

if (gotSingleInstanceLock) {
  app.on('second-instance', () => {
    if (mainWindow && !mainWindow.isDestroyed()) {
      if (mainWindow.isMinimized()) mainWindow.restore();
      mainWindow.show();
      mainWindow.focus();
    } else {
      createWindow(false);
    }
    syncNotchWindow();
  });

  app.whenReady().then(async () => {
    updateWorker.confirmStartup(app, app.getPath('userData'));
    if (process.platform === 'win32') {
      app.setAppUserModelId('com.notchdisplay.app');
    }
    loadConfig();
    logEvent(`NotchDisplay v${app.getVersion()} started`);
    if (!config.didApplyBackgroundDefaultsV3) {
      config.launchAtLogin = true;
      config.didApplyBackgroundDefaultsV3 = true;
      persistConfig();
    }
    cleanupLegacyStartupEntries();
    applyLoginItem();

    // 1. Initialize instant display list & register ALL IPC handlers BEFORE creating any window
    displaysCache = normalizeDisplays([]);
    registerIpcHandlers();

    // 2. Show UI immediately (zero DDC startup freeze)
    const startHidden = process.argv.includes('--background');
    createWindow(startHidden);
    createTray();
    syncNotchWindow();

    // Keep notch positioned cleanly when monitors or DPI change
    const reposition = () => {
      if (notchWindow && !notchWindow.isDestroyed()) {
        positionNotchWindow(!!config.notchPinned);
      }
    };
    screen.on('display-metrics-changed', reposition);
    screen.on('display-added', reposition);
    screen.on('display-removed', reposition);

    // 3. Query native DDC/CI display list asynchronously in the background
    runHelper(['list'], 6000).then(async (list) => {
      displaysCache = normalizeDisplays(list);
      await applyAllGamma();
      broadcastDisplays();
    });

    updateEyeRestTimer();
    updateNotchScreenTracker();
    syncScreenshotShelfWatchers();
    startRuleAndCreativePolling();
    startStudioHealthPolling();
    // Uyku dönüşünde Windows gama tablolarını sıfırlayabileceği için kayıtlı profilleri geri yükle
    powerMonitor.on('resume', () => {
      setTimeout(() => {
        if (!isQuitting) applyAllGamma().catch(() => {});
      }, 900);
    });
    // H2: Otomatik güncelleme ayarı gerçekten dikkate alınır
    const autoCheck = () => { if (config.autoUpdateEnabled !== false) checkGitHubUpdates(true); };
    setTimeout(autoCheck, 20000);
    updateCheckTimer = setInterval(autoCheck, 3 * 60 * 60 * 1000);
    setTimeout(() => { scheduleUsagePing().catch(() => {}); }, 15000);
  });
}

// H3: Electron async before-quit'i beklemez; ilk çıkışta durdurulur, gama sıfırlanır, sonra gerçekten kapanılır
let quitCleanupDone = false;
app.on('before-quit', (e) => {
  isQuitting = true;
  if (quitCleanupDone) return;
  e.preventDefault();
  if (pollTimer) clearInterval(pollTimer);
  if (studioPollTimer) clearInterval(studioPollTimer);
  if (screenTrackTimer) clearInterval(screenTrackTimer);
  if (eyeRestTimer) clearInterval(eyeRestTimer);
  if (updateCheckTimer) clearInterval(updateCheckTimer);
  stopScreenshotShelfWatchers();
  const finish = async () => {
    try { await Promise.race([resetAllGamma(), new Promise((r) => setTimeout(r, 4000))]); } catch {}
    // Hazır güncelleme varsa kapanırken sessizce kurulur (yeniden açılmaz)
    if (config.autoUpdateEnabled !== false && !shouldSkipAutoInstallLoop(updateState.latestVersion) && updateState.status === 'ready' && updateState.installerPath && fs.existsSync(updateState.installerPath)) {
      await applyWindowsUpdateAndExit(updateState.installerPath, { relaunch: false, exit: false });
    }
    quitCleanupDone = true;
    app.quit();
  };
  finish();
});

// MARK: - Ekran Görüntüsü Askısı (Screenshot Clothesline — Windows Parity)
const SCREENSHOT_TILTS = [-2.4, 1.8, -1.6, 2.2, -1.9, 1.5, -2.1, 1.7];
const SCREENSHOT_EXTS = new Set(['.png', '.jpg', '.jpeg', '.webp', '.bmp']);
let screenshotShelfWindow = null;
let screenshotDirWatchers = [];
let screenshotClipboardTimer = null;
let screenshotCountdownTimer = null;
let screenshotHideTimer = null;
let screenshotKnownFiles = new Set();
let screenshotLastClipHash = '';
let screenshotSelfCopyHash = '';
let screenshotTiltIdx = 0;

const screenshotShelfState = {
  items: [],
  visible: false,
  pinned: false,
  hovering: false,
  remainingSeconds: 10,
  copiedId: null
};

function getScreenshotShelfPrefs() {
  const mp = (config && config.menuPrefs) || {};
  return {
    enabled: mp.screenshotShelfEnabled !== false,
    duration: Math.max(5, Math.min(30, Number(mp.screenshotShelfDuration || 10))),
    maxItems: Math.max(3, Math.min(8, Number(mp.screenshotShelfMaxItems || 5)))
  };
}

function resolveWindowsScreenshotDirs() {
  const candidates = [];
  try { candidates.push(path.join(app.getPath('pictures'), 'Screenshots')); } catch {}
  try { candidates.push(path.join(os.homedir(), 'Pictures', 'Screenshots')); } catch {}
  if (process.env.OneDrive) {
    candidates.push(path.join(process.env.OneDrive, 'Pictures', 'Screenshots'));
    candidates.push(path.join(process.env.OneDrive, 'Resimler', 'Ekran Görüntüleri'));
  }
  const unique = [];
  for (const dir of candidates) {
    if (dir && fs.existsSync(dir) && !unique.includes(dir)) unique.push(dir);
  }
  return unique;
}

function ensureScreenshotShelfWindow() {
  if (screenshotShelfWindow && !screenshotShelfWindow.isDestroyed()) return screenshotShelfWindow;
  screenshotShelfWindow = new BrowserWindow({
    width: 440,
    height: 128,
    frame: false,
    transparent: true,
    resizable: false,
    movable: false,
    minimizable: false,
    maximizable: false,
    focusable: false,
    skipTaskbar: true,
    alwaysOnTop: true,
    hasShadow: false,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false
    }
  });
  screenshotShelfWindow.setAlwaysOnTop(true, 'screen-saver');
  screenshotShelfWindow.loadFile(path.join(__dirname, 'renderer', 'screenshot-shelf.html'));
  screenshotShelfWindow.on('closed', () => { screenshotShelfWindow = null; });
  return screenshotShelfWindow;
}

function layoutScreenshotShelfWindow() {
  if (!screenshotShelfWindow || screenshotShelfWindow.isDestroyed()) return;
  const cursorPt = screen.getCursorScreenPoint();
  const disp = screen.getDisplayNearestPoint(cursorPt) || screen.getPrimaryDisplay();
  const bounds = disp.bounds;
  const count = Math.max(1, screenshotShelfState.items.length);
  const w = Math.min(bounds.width - 48, Math.max(236, count * 104 + 76));
  const h = 128;
  const x = Math.round(bounds.x + (bounds.width - w) / 2);
  const y = Math.round(bounds.y + 34);
  screenshotShelfWindow.setBounds({ x, y, width: w, height: h }, false);
}

function broadcastScreenshotShelfState() {
  if (!screenshotShelfWindow || screenshotShelfWindow.isDestroyed()) return;
  screenshotShelfWindow.webContents.send('screenshot-shelf-state', {
    items: screenshotShelfState.items,
    visible: screenshotShelfState.visible,
    pinned: screenshotShelfState.pinned,
    remainingSeconds: screenshotShelfState.remainingSeconds,
    copiedId: screenshotShelfState.copiedId,
    lang: (config && config.language) || 'tr'
  });
}

function showScreenshotShelf() {
  if (!screenshotShelfState.items.length) return;
  if (screenshotHideTimer) { clearTimeout(screenshotHideTimer); screenshotHideTimer = null; }
  const prefs = getScreenshotShelfPrefs();
  const win = ensureScreenshotShelfWindow();
  layoutScreenshotShelfWindow();
  screenshotShelfState.visible = true;
  screenshotShelfState.remainingSeconds = Math.round(prefs.duration);
  if (!win.isVisible()) win.showInactive();
  broadcastScreenshotShelfState();
  if (win.webContents.isLoading()) {
    win.webContents.once('did-finish-load', () => broadcastScreenshotShelfState());
  }
  if (screenshotCountdownTimer) clearInterval(screenshotCountdownTimer);
  screenshotCountdownTimer = setInterval(() => {
    if (!screenshotShelfState.visible) {
      clearInterval(screenshotCountdownTimer);
      screenshotCountdownTimer = null;
      return;
    }
    if (screenshotShelfState.pinned || screenshotShelfState.hovering) return;
    if (screenshotShelfState.remainingSeconds > 1) {
      screenshotShelfState.remainingSeconds -= 1;
      broadcastScreenshotShelfState();
    } else {
      dismissScreenshotShelf();
    }
  }, 1000);
}

function dismissScreenshotShelf() {
  if (screenshotCountdownTimer) { clearInterval(screenshotCountdownTimer); screenshotCountdownTimer = null; }
  screenshotShelfState.visible = false;
  screenshotShelfState.pinned = false;
  screenshotShelfState.hovering = false;
  broadcastScreenshotShelfState();
  if (screenshotHideTimer) clearTimeout(screenshotHideTimer);
  screenshotHideTimer = setTimeout(() => {
    if (screenshotShelfWindow && !screenshotShelfWindow.isDestroyed() && !screenshotShelfState.visible) {
      screenshotShelfWindow.hide();
    }
  }, 240);
}

function addScreenshotFileToShelf(filePath, isClipboardTemp) {
  try {
    if (!fs.existsSync(filePath)) return;
    const stat = fs.statSync(filePath);
    if (!stat.isFile() || stat.size <= 0) return;
    const img = nativeImage.createFromPath(filePath);
    if (img.isEmpty()) return;
    const thumb = img.resize({ width: 220 });
    const dataUrl = thumb.toDataURL();
    const prefs = getScreenshotShelfPrefs();
    const tiltAngle = SCREENSHOT_TILTS[screenshotTiltIdx % SCREENSHOT_TILTS.length];
    screenshotTiltIdx += 1;
    const item = {
      id: `ss-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
      filePath,
      dataUrl,
      isClipboardTemp: !!isClipboardTemp,
      tiltAngle
    };
    screenshotShelfState.items = [item, ...screenshotShelfState.items.filter((x) => x.filePath !== filePath)].slice(0, prefs.maxItems);
    showScreenshotShelf();
  } catch {}
}

function showScreenshotShelfRecentOrPreview() {
  if (screenshotShelfState.items.length > 0) {
    showScreenshotShelf();
    return;
  }
  const loaded = getScreenshotShelfRecentItems();
  const prefs = getScreenshotShelfPrefs();
  if (loaded.length > 0) {
    screenshotShelfState.items = loaded.slice(0, prefs.maxItems);
    showScreenshotShelf();
  }
}

function getScreenshotShelfRecentItems() {
  const dirs = resolveWindowsScreenshotDirs();
  const found = [];
  for (const dir of dirs) {
    try {
      for (const name of fs.readdirSync(dir)) {
        const ext = path.extname(name).toLowerCase();
        if (!SCREENSHOT_EXTS.has(ext)) continue;
        const fp = path.join(dir, name);
        const st = fs.statSync(fp);
        if (st.isFile() && st.size > 0) found.push({ fp, mtime: st.mtimeMs });
      }
    } catch {}
  }
  found.sort((a, b) => b.mtime - a.mtime);
  const existing = [...screenshotShelfState.items];
  for (const entry of found.slice(0, 10)) {
    if (existing.some((x) => x.filePath === entry.fp)) continue;
    try {
      const img = nativeImage.createFromPath(entry.fp);
      if (img.isEmpty()) continue;
      const thumb = img.resize({ width: 220 });
      existing.push({
        id: `ss-hist-${entry.mtime}-${Math.random().toString(36).slice(2, 6)}`,
        filePath: entry.fp,
        dataUrl: thumb.toDataURL(),
        isClipboardTemp: false,
        tiltAngle: SCREENSHOT_TILTS[existing.length % SCREENSHOT_TILTS.length]
      });
    } catch {}
  }
  return existing.slice(0, 10);
}

async function handleScreenshotShelfAction(payload) {
  const { action, id, filePath: directPath } = payload || {};
  if (action === 'dismiss') { dismissScreenshotShelf(); return; }
  if (action === 'pin') {
    screenshotShelfState.pinned = !screenshotShelfState.pinned;
    broadcastScreenshotShelfState();
    return;
  }
  const item = screenshotShelfState.items.find((x) => x.id === id) || (directPath ? { id, filePath: directPath, isClipboardTemp: false } : null);
  if (!item) return;
  if (action === 'open') {
    shell.openPath(item.filePath).catch(() => {});
  } else if (action === 'copy') {
    try {
      const img = nativeImage.createFromPath(item.filePath);
      if (!img.isEmpty()) {
        const buf = img.toPNG();
        screenshotSelfCopyHash = crypto.createHash('sha1').update(buf).digest('hex');
        screenshotLastClipHash = screenshotSelfCopyHash;
        clipboard.writeImage(img);
        screenshotShelfState.copiedId = item.id;
        broadcastScreenshotShelfState();
        setTimeout(() => {
          if (screenshotShelfState.copiedId === item.id) {
            screenshotShelfState.copiedId = null;
            broadcastScreenshotShelfState();
          }
        }, 1200);
      }
    } catch {}
  } else if (action === 'trash') {
    try {
      if (item.isClipboardTemp) {
        if (fs.existsSync(item.filePath)) fs.unlinkSync(item.filePath);
      } else {
        await shell.trashItem(item.filePath);
      }
    } catch {}
    screenshotShelfState.items = screenshotShelfState.items.filter((x) => x.id !== item.id);
    if (screenshotShelfState.items.length === 0) {
      dismissScreenshotShelf();
    } else {
      layoutScreenshotShelfWindow();
      broadcastScreenshotShelfState();
    }
  }
}

function stopScreenshotShelfWatchers() {
  for (const w of screenshotDirWatchers) { try { w.close(); } catch {} }
  screenshotDirWatchers = [];
  if (screenshotClipboardTimer) { clearInterval(screenshotClipboardTimer); screenshotClipboardTimer = null; }
  if (screenshotCountdownTimer) { clearInterval(screenshotCountdownTimer); screenshotCountdownTimer = null; }
  if (screenshotHideTimer) { clearTimeout(screenshotHideTimer); screenshotHideTimer = null; }
}

function syncScreenshotShelfWatchers() {
  stopScreenshotShelfWatchers();
  const prefs = getScreenshotShelfPrefs();
  if (!prefs.enabled) {
    dismissScreenshotShelf();
    return;
  }
  const dirs = resolveWindowsScreenshotDirs();
  screenshotKnownFiles = new Set();
  for (const dir of dirs) {
    try {
      for (const name of fs.readdirSync(dir)) {
        screenshotKnownFiles.add(path.join(dir, name));
      }
      const watcher = fs.watch(dir, (_ev, filename) => {
        if (!filename) return;
        const fp = path.join(dir, filename.toString());
        if (screenshotKnownFiles.has(fp)) return;
        if (!SCREENSHOT_EXTS.has(path.extname(fp).toLowerCase())) return;
        screenshotKnownFiles.add(fp);
        setTimeout(() => addScreenshotFileToShelf(fp, false), 260);
      });
      screenshotDirWatchers.push(watcher);
    } catch {}
  }
  screenshotClipboardTimer = setInterval(() => {
    try {
      const img = clipboard.readImage();
      if (!img || img.isEmpty()) return;
      const png = img.toPNG();
      if (!png || png.length === 0) return;
      const h = crypto.createHash('sha1').update(png).digest('hex');
      if (h === screenshotLastClipHash || h === screenshotSelfCopyHash) return;
      screenshotLastClipHash = h;
      const tempDir = path.join(os.tmpdir(), 'NotchDisplay-Screenshots');
      fs.mkdirSync(tempDir, { recursive: true });
      const filePath = path.join(tempDir, `Ekran-Goruntusu-${Date.now()}.png`);
      fs.writeFileSync(filePath, png);
      addScreenshotFileToShelf(filePath, true);
    } catch {}
  }, 950);
}

const USAGE_ENDPOINT_CONFIG_URL = 'https://raw.githubusercontent.com/oerium/NotchDisplay/main/docs/usage-endpoint.txt';
const USAGE_ENDPOINT_PREFIX = 'https://script.google.com/macros/s/';

function httpRequestFollowRedirects(urlString, options = {}, redirectCount = 0) {
  return new Promise((resolve, reject) => {
    if (redirectCount > 5) {
      reject(new Error('Too many redirects'));
      return;
    }
    let parsed;
    try {
      parsed = new URL(urlString);
    } catch (err) {
      reject(err);
      return;
    }
    const method = options.method || 'GET';
    const body = options.body || null;
    const headers = { ...(options.headers || {}) };
    if (body && method === 'POST') {
      headers['Content-Length'] = Buffer.byteLength(body);
    }
    const req = https.request(parsed, { method, headers, timeout: options.timeout || 5000 }, (res) => {
      const status = res.statusCode || 0;
      const location = res.headers && res.headers.location;
      if ([301, 302, 303, 307, 308].includes(status) && location) {
        res.resume();
        const nextUrl = new URL(location, parsed).toString();
        const nextMethod = [301, 302, 303].includes(status) ? 'GET' : method;
        const nextBody = nextMethod === 'GET' ? null : body;
        const nextHeaders = nextMethod === 'GET' ? {} : headers;
        httpRequestFollowRedirects(nextUrl, { method: nextMethod, body: nextBody, headers: nextHeaders, timeout: options.timeout || 5000 }, redirectCount + 1)
          .then(resolve)
          .catch(reject);
        return;
      }
      const chunks = [];
      res.on('data', (chunk) => chunks.push(chunk));
      res.on('end', () => {
        resolve({ statusCode: status, body: Buffer.concat(chunks).toString('utf8') });
      });
    });
    req.on('timeout', () => {
      req.destroy(new Error('Request timeout'));
    });
    req.on('error', reject);
    if (body && method === 'POST') {
      req.write(body);
    }
    req.end();
  });
}

async function scheduleUsagePing() {
  try {
    const today = new Date().toISOString().slice(0, 10);
    const statePath = path.join(app.getPath('userData'), 'usage-ping.json');
    let state = {};
    try {
      state = JSON.parse(fs.readFileSync(statePath, 'utf8')) || {};
    } catch {}

    if (state.lastPingDate === today) return;

    if (!state.installId || typeof state.installId !== 'string') {
      state.installId = crypto.randomUUID();
      try {
        fs.mkdirSync(path.dirname(statePath), { recursive: true });
        fs.writeFileSync(statePath, JSON.stringify(state, null, 2), 'utf8');
      } catch {}
    }

    const cfgRes = await httpRequestFollowRedirects(USAGE_ENDPOINT_CONFIG_URL, { method: 'GET', timeout: 5000 });
    if (cfgRes.statusCode < 200 || cfgRes.statusCode >= 300) return;
    const endpoint = String(cfgRes.body || '').trim();
    if (!endpoint.startsWith(USAGE_ENDPOINT_PREFIX)) return;

    const payload = JSON.stringify({
      installId: state.installId,
      app: 'NotchDisplay',
      os: 'Windows',
      version: app.getVersion() || '1.0.0'
    });

    const postRes = await httpRequestFollowRedirects(endpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: payload,
      timeout: 8000
    });
    if (postRes.statusCode >= 200 && postRes.statusCode < 300) {
      state.lastPingDate = today;
      try {
        fs.mkdirSync(path.dirname(statePath), { recursive: true });
        fs.writeFileSync(statePath, JSON.stringify(state, null, 2), 'utf8');
      } catch {}
    }
  } catch {}
}

