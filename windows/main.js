const { app, BrowserWindow, Tray, Menu, ipcMain, Notification, shell, nativeImage } = require('electron');
const path = require('path');
const fs = require('fs');
const https = require('https');
const { execFile } = require('child_process');

const GITHUB_REPO = 'oerium/NotchDisplay';
const CREATIVE_PROCESSES = new Set(['afterfx', 'adobe premiere pro']);

const PRESETS = {
  eyeHealth:    { strength: 0.72, overallDim: 0.22, clarity: 0.65, threshold: 0.56, warmth: 0.22 },
  nightReading: { strength: 0.85, overallDim: 0.34, clarity: 0.75, threshold: 0.50, warmth: 0.35 },
  crispWhite:   { strength: 0.42, overallDim: 0.08, clarity: 0.55, threshold: 0.72, warmth: 0.0  },
  softPaper:    { strength: 0.65, overallDim: 0.16, clarity: 0.50, threshold: 0.60, warmth: 0.45 },
  studio:       { strength: 0.28, overallDim: 0.04, clarity: 0.30, threshold: 0.80, warmth: 0.0  },
  gaming:       { strength: 0.18, overallDim: 0.00, clarity: 0.45, threshold: 0.85, warmth: 0.0  },
  codeReading:  { strength: 0.68, overallDim: 0.18, clarity: 0.72, threshold: 0.58, warmth: 0.28 }
};

let mainWindow = null;
let tray = null;
let isQuitting = false;
let displaysCache = [];
let isPausedForCreative = false;
let pausedAppName = '';
let eyeRestTimer = null;
let pollTimer = null;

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

function runHelper(args) {
  return new Promise((resolve) => {
    const helper = getHelperPath();
    if (!fs.existsSync(helper)) {
      resolve({ error: 'helper_missing' });
      return;
    }
    execFile(helper, args, { windowsHide: true, timeout: 6000 }, (err, stdout) => {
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

function getConfigPath() {
  return path.join(app.getPath('userData'), 'config.json');
}

function defaultConfig() {
  return {
    language: 'tr',
    launchAtLogin: true,
    didApplyBackgroundDefaultsV3: false,
    pauseInCreativeApps: true,
    eyeRestReminderEnabled: false,
    profiles: {}
  };
}

let config = defaultConfig();

function loadConfig() {
  try {
    const raw = fs.readFileSync(getConfigPath(), 'utf8');
    config = { ...defaultConfig(), ...JSON.parse(raw) };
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

async function applyAllGamma() {
  if (!Array.isArray(displaysCache)) return;
  for (const d of displaysCache) {
    const prof = config.profiles[d.deviceName];
    if (!prof || !prof.enabled || isPausedForCreative) {
      await runHelper(['reset-gamma', d.deviceName]);
    } else {
      await runHelper([
        'set-gamma',
        d.deviceName,
        String(prof.strength ?? 0.72),
        String(prof.overallDim ?? 0.22),
        String(prof.clarity ?? 0.65),
        String(prof.threshold ?? 0.56),
        String(prof.warmth ?? 0.22)
      ]);
    }
  }
}

async function resetAllGamma() {
  if (!Array.isArray(displaysCache)) return;
  for (const d of displaysCache) {
    await runHelper(['reset-gamma', d.deviceName]);
  }
}

function updateEyeRestTimer() {
  if (eyeRestTimer) {
    clearInterval(eyeRestTimer);
    eyeRestTimer = null;
  }
  if (config.eyeRestReminderEnabled) {
    eyeRestTimer = setInterval(() => showEyeRestNotification(), 20 * 60 * 1000);
  }
}

function showEyeRestNotification() {
  const isTR = config.language !== 'en';
  new Notification({
    title: isTR ? 'NotchDisplay — 20-20-20 Göz Dinlendirme' : 'NotchDisplay — 20-20-20 Eye Rest',
    body: isTR
      ? '20 saniye boyunca 6 metre uzağa bakarak gözlerini dinlendir.'
      : 'Look 20 feet (6m) away for 20 seconds to relax your eyes.'
  }).show();
}

function startCreativeAppPolling() {
  if (pollTimer) clearInterval(pollTimer);
  pollTimer = setInterval(async () => {
    if (!config.pauseInCreativeApps) {
      if (isPausedForCreative) {
        isPausedForCreative = false;
        pausedAppName = '';
        await applyAllGamma();
        mainWindow?.webContents.send('pause-state', { paused: false, appName: '' });
      }
      return;
    }
    const res = await runHelper(['frontmost-app']);
    const proc = (res.processName || '').toLowerCase();
    const shouldPause = CREATIVE_PROCESSES.has(proc);
    if (shouldPause !== isPausedForCreative) {
      isPausedForCreative = shouldPause;
      pausedAppName = shouldPause ? (proc === 'afterfx' ? 'After Effects' : 'Premiere Pro') : '';
      await applyAllGamma();
      mainWindow?.webContents.send('pause-state', { paused: isPausedForCreative, appName: pausedAppName });
    }
  }, 2500);
}

function createWindow(startHidden = false) {
  mainWindow = new BrowserWindow({
    width: 820,
    height: 620,
    show: !startHidden,
    minWidth: 720,
    minHeight: 540,
    title: 'NotchDisplay',
    icon: getAssetPath('AppIcon.ico'),
    backgroundColor: '#111420',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });

  mainWindow.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  mainWindow.on('close', (e) => {
    if (!isQuitting) {
      e.preventDefault();
      mainWindow.hide();
    }
  });
}

function createTray() {
  const iconPath = getAssetPath('tray-icon.png');
  const icon = fs.existsSync(iconPath) ? nativeImage.createFromPath(iconPath) : nativeImage.createEmpty();
  tray = new Tray(icon);
  tray.setToolTip('NotchDisplay');
  tray.on('click', () => {
    if (!mainWindow) return;
    if (mainWindow.isVisible()) {
      mainWindow.focus();
    } else {
      mainWindow.show();
    }
  });
  const menu = Menu.buildFromTemplate([
    { label: 'NotchDisplay', click: () => mainWindow?.show() },
    { type: 'separator' },
    {
      label: 'Quit',
      click: async () => {
        isQuitting = true;
        await resetAllGamma();
        app.quit();
      }
    }
  ]);
  tray.setContextMenu(menu);
}

function isNewerVersion(remote, current) {
  const pa = String(remote || '').replace(/^[vV]/, '').split('.').map((n) => parseInt(n, 10) || 0);
  const pb = String(current || '').replace(/^[vV]/, '').split('.').map((n) => parseInt(n, 10) || 0);
  for (let i = 0; i < Math.max(pa.length, pb.length); i += 1) {
    const x = pa[i] || 0;
    const y = pb[i] || 0;
    if (x !== y) return x > y;
  }
  return false;
}

function checkGitHubUpdates() {
  return new Promise((resolve) => {
    const req = https.get(
      `https://api.github.com/repos/${GITHUB_REPO}/releases/latest`,
      { headers: { 'User-Agent': `NotchDisplay/${app.getVersion()}` }, timeout: 8000 },
      (res) => {
        let body = '';
        res.on('data', (chunk) => (body += chunk));
        res.on('end', () => {
          if (res.statusCode !== 200) {
            resolve({ ok: false, currentVersion: app.getVersion() });
            return;
          }
          try {
            const json = JSON.parse(body);
            const remote = String(json.tag_name || '').replace(/^[vV]/, '').trim();
            resolve({
              ok: true,
              currentVersion: app.getVersion(),
              latestVersion: remote,
              hasUpdate: Boolean(remote && isNewerVersion(remote, app.getVersion())),
              url: json.html_url || `https://github.com/${GITHUB_REPO}/releases`
            });
          } catch {
            resolve({ ok: false, currentVersion: app.getVersion() });
          }
        });
      }
    );
    req.on('error', () => resolve({ ok: false, currentVersion: app.getVersion() }));
  });
}

app.whenReady().then(async () => {
  loadConfig();
  if (!config.didApplyBackgroundDefaultsV3) {
    config.launchAtLogin = true;
    config.didApplyBackgroundDefaultsV3 = true;
    persistConfig();
  }
  app.setLoginItemSettings({ openAtLogin: Boolean(config.launchAtLogin), args: ['--background'] });
  const list = await runHelper(['list']);
  displaysCache = Array.isArray(list) ? list : [];
  const startHidden = process.argv.includes('--background');
  createWindow(startHidden);
  createTray();
  await applyAllGamma();
  updateEyeRestTimer();
  startCreativeAppPolling();

  ipcMain.handle('get-app-info', () => ({
    version: app.getVersion(),
    platform: process.platform,
    repo: GITHUB_REPO,
    paused: isPausedForCreative,
    pausedAppName
  }));

  ipcMain.handle('get-displays', async () => {
    const res = await runHelper(['list']);
    if (Array.isArray(res)) displaysCache = res;
    return displaysCache;
  });

  ipcMain.handle('get-config', () => config);

  ipcMain.handle('save-config', async (_e, next) => {
    config = { ...config, ...next };
    persistConfig();
    app.setLoginItemSettings({ openAtLogin: Boolean(config.launchAtLogin), args: ['--background'] });
    updateEyeRestTimer();
    await applyAllGamma();
    return config;
  });

  ipcMain.handle('set-brightness', async (_e, index, value) => {
    return runHelper(['set-brightness', String(index), String(Math.round(value))]);
  });

  ipcMain.handle('set-contrast', async (_e, index, value) => {
    return runHelper(['set-contrast', String(index), String(Math.round(value))]);
  });

  ipcMain.handle('set-rotation', async (_e, deviceName, degrees) => {
    return runHelper(['set-rotation', String(deviceName), String(degrees)]);
  });

  ipcMain.handle('set-refresh-rate', async (_e, deviceName, hz) => {
    return runHelper(['set-refresh-rate', String(deviceName), String(hz)]);
  });

  ipcMain.handle('arrange-display', async (_e, deviceName, anchorDeviceName, side) => {
    return runHelper(['arrange', String(deviceName), String(anchorDeviceName), String(side)]);
  });

  ipcMain.handle('set-primary-display', async (_e, deviceName) => {
    return runHelper(['set-primary', String(deviceName)]);
  });

  ipcMain.handle('apply-profile', async (_e, deviceName, profile) => {
    config.profiles[deviceName] = profile;
    persistConfig();
    await applyAllGamma();
    return { ok: true };
  });

  ipcMain.handle('apply-preset-all', async (_e, presetId) => {
    const p = PRESETS[presetId];
    if (!p) return { ok: false };
    for (const d of displaysCache) {
      config.profiles[d.deviceName] = { enabled: true, preset: presetId, ...p };
    }
    persistConfig();
    await applyAllGamma();
    return config;
  });

  ipcMain.handle('disable-dimming-all', async () => {
    for (const d of displaysCache) {
      const existing = config.profiles[d.deviceName] || {};
      config.profiles[d.deviceName] = { ...existing, enabled: false };
    }
    persistConfig();
    await resetAllGamma();
    return config;
  });

  ipcMain.handle('test-eye-rest', () => {
    showEyeRestNotification();
    return { ok: true };
  });

  ipcMain.handle('check-updates', () => checkGitHubUpdates());

  ipcMain.handle('open-external', (_e, url) => {
    if (typeof url === 'string' && url.startsWith('https://github.com/')) {
      shell.openExternal(url);
    }
  });

  ipcMain.handle('submit-feedback', (_e, payload) => {
    const title = encodeURIComponent(`[Windows v${app.getVersion()}] ${payload?.type || 'Feedback'}: ${payload?.subject || ''}`);
    const body = encodeURIComponent(`${payload?.message || ''}\n\n---\nPlatform: Windows (${process.arch})\nVersion: ${app.getVersion()}`);
    shell.openExternal(`https://github.com/${GITHUB_REPO}/issues/new?title=${title}&body=${body}`);
    return { ok: true };
  });
});

app.on('before-quit', async () => {
  isQuitting = true;
  if (pollTimer) clearInterval(pollTimer);
  if (eyeRestTimer) clearInterval(eyeRestTimer);
  await resetAllGamma();
});
