const { app, BrowserWindow, Tray, Menu, ipcMain, Notification, shell, nativeImage } = require('electron');
const path = require('path');
const fs = require('fs');
const https = require('https');
const crypto = require('crypto');
const { execFile, spawn } = require('child_process');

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
let updateCheckTimer = null;
let updateState = {
  status: 'idle', // idle | checking | downloading | ready | upToDate | error
  latestVersion: '',
  installerPath: '',
  url: '',
  progress: 0
};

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
    mainWindow.webContents.send('update-state', updateState);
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

async function checkGitHubUpdates(autoDownload = true) {
  if (updateState.status === 'downloading') return { ok: true, currentVersion: app.getVersion(), ...updateState };
  updateState = { ...updateState, status: 'checking' };
  broadcastUpdateState();
  try {
    // Rate-limit-free github.com/releases/latest redirect + SHA256SUMS.txt
    const { res, finalUrl } = await fetchHttpsFollow(`https://github.com/${GITHUB_REPO}/releases/latest`, { method: 'HEAD' });
    res.resume();
    const tagMatch = String(finalUrl || '').match(/\/releases\/tag\/([^/?#]+)/i);
    if (!tagMatch) throw new Error('No release tag');
    const rawTag = decodeURIComponent(tagMatch[1]);
    const remote = rawTag.replace(/^[vV]/, '').trim();
    const hasUpdate = Boolean(remote && isNewerVersion(remote, app.getVersion()));
    const releaseUrl = finalUrl;
    if (!hasUpdate) {
      updateState = { status: 'upToDate', latestVersion: app.getVersion(), installerPath: '', url: releaseUrl, progress: 100 };
      broadcastUpdateState();
      return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: false, url: releaseUrl };
    }
    let setupName = `NotchDisplay-Setup-v${remote}.exe`;
    let expectedSha = '';
    try {
      const { res: sr } = await fetchHttpsFollow(`https://github.com/${GITHUB_REPO}/releases/download/${rawTag}/SHA256SUMS.txt`);
      let st = '';
      for await (const c of sr) st += c;
      for (const line of st.split(/\r?\n/)) {
        const m = line.trim().match(/^([a-f0-9]{64})\s+\*?(.+)$/i);
        if (m && /setup.*\.exe$/i.test(m[2].trim())) { expectedSha = m[1]; setupName = m[2].trim(); break; }
      }
    } catch {}
    const setupUrl = `https://github.com/${GITHUB_REPO}/releases/download/${rawTag}/${encodeURIComponent(setupName)}`;
    if (autoDownload) {
      updateState = { status: 'downloading', latestVersion: remote, installerPath: '', url: releaseUrl, progress: 0 };
      broadcastUpdateState();
      const dest = await downloadAndVerifyUpdate(setupUrl, setupName, expectedSha);
      updateState = { status: 'ready', latestVersion: remote, installerPath: dest, url: releaseUrl, progress: 100 };
      broadcastUpdateState();
      const isTR = config.language !== 'en';
      new Notification({
        title: isTR ? `NotchDisplay v${remote} Hazır` : `NotchDisplay v${remote} Ready`,
        body: isTR ? 'Güncelleme arka planda indirildi. Tek tıkla otomatik güncellenir.' : 'Update downloaded & verified. Click to auto-update.'
      }).show();
      return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: true, ready: true, url: releaseUrl };
    }
    updateState = { status: 'ready', latestVersion: remote, installerPath: '', url: releaseUrl, progress: 0 };
    broadcastUpdateState();
    return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: true, url: releaseUrl };
  } catch {
    updateState = { ...updateState, status: 'error' };
    broadcastUpdateState();
    return { ok: false, currentVersion: app.getVersion() };
  }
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
  setTimeout(() => checkGitHubUpdates(true), 5000);
  updateCheckTimer = setInterval(() => checkGitHubUpdates(true), 4 * 60 * 60 * 1000);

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

  ipcMain.handle('check-updates', () => checkGitHubUpdates(true));
  ipcMain.handle('get-update-state', () => updateState);
  ipcMain.handle('install-ready-update', async () => {
    if (updateState.installerPath && fs.existsSync(updateState.installerPath)) {
      try {
        const dir = path.dirname(updateState.installerPath);
        const helperCmd = path.join(dir, 'apply-update.cmd');
        const script = [
          '@echo off',
          'timeout /t 1 /nobreak >nul',
          `"${updateState.installerPath}" /S`,
          `start "" "${process.execPath}"`,
          'del "%~f0"'
        ].join('\r\n');
        fs.writeFileSync(helperCmd, script, 'utf8');
        const child = spawn('cmd.exe', ['/c', helperCmd], { detached: true, stdio: 'ignore', windowsHide: true });
        child.unref();
      } catch {
        shell.openPath(updateState.installerPath);
      }
      isQuitting = true;
      await resetAllGamma();
      setTimeout(() => app.quit(), 350);
      return { ok: true };
    }
    if (updateState.url) shell.openExternal(updateState.url);
    return { ok: false };
  });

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
  if (updateCheckTimer) clearInterval(updateCheckTimer);
  await resetAllGamma();
});
