'use strict';

const { app, BrowserWindow, Tray, Menu, ipcMain, Notification, shell, nativeImage, screen, dialog, clipboard } = require('electron');
const path = require('path');
const fs = require('fs');
const os = require('os');
const https = require('https');
const crypto = require('crypto');
const { execFile, spawn } = require('child_process');

const GITHUB_REPO = 'oerium/NotchDisplay';
const CREATIVE_PROCESSES = new Set(['afterfx', 'adobe premiere pro', 'photoshop', 'resolve']);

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
let updateCheckTimer = null;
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
    appearanceMode: 'system', // system | light | dark
    accentTheme: 'ocean',     // emerald | ocean | violet | coral | rose | amber | ruby | slate
    launchAtLogin: true,
    didApplyBackgroundDefaultsV3: false,
    pauseInCreativeApps: true,
    eyeRestReminderEnabled: false,
    notchHubEnabled: true,
    notchAutoExpand: true,
    notchPinned: false,
    notchPosition: 'top-center', // top-center | top-left | top-right | bottom-center
    notchDisplayIndex: 0,
    notchWidth: 240,
    notchHeight: 30,
    notchOpacity: 88,
    notchTabs: { media: true, calendar: true, shelf: true, display: true, shortcuts: true },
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
    config = { ...defaultConfig(), ...parsed };
    if (!Array.isArray(config.rules) || !config.rules.length) {
      config.rules = DEFAULT_RULES;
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

function broadcastNotchState() {
  if (!notchWindow || notchWindow.isDestroyed()) return;
  const anyEnabled = displaysCache.some((d) => config.profiles[d.deviceName]?.enabled);
  notchWindow.webContents.send('notch-state', {
    language: config.language,
    accentTheme: config.accentTheme,
    eyeHealthActive: anyEnabled && !isPausedForCreative,
    paused: isPausedForCreative,
    pausedAppName,
    displaysCount: displaysCache.length,
    autoExpand: config.notchAutoExpand !== false,
    pinned: !!config.notchPinned,
    position: config.notchPosition || 'top-center',
    collapsedWidth: Number(config.notchWidth) || 240,
    collapsedHeight: Number(config.notchHeight) || 30,
    opacity: Number(config.notchOpacity) || 88,
    tabs: config.notchTabs || { media: true, calendar: true, shelf: true, display: true }
  });
}

async function applyAllGamma() {
  if (!Array.isArray(displaysCache)) return;
  for (const d of displaysCache) {
    if (isPausedForCreative || activeRuleAction === 'disable') {
      await runHelper(['reset-gamma', d.deviceName]);
      continue;
    }
    if (activeRuleAction && PRESETS[activeRuleAction]) {
      const p = PRESETS[activeRuleAction];
      await runHelper([
        'set-gamma', d.deviceName,
        String(p.strength), String(p.overallDim), String(p.clarity), String(p.threshold), String(p.warmth)
      ]);
      continue;
    }
    const prof = config.profiles[d.deviceName];
    if (!prof || !prof.enabled) {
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
  broadcastNotchState();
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

function startRuleAndCreativePolling() {
  if (pollTimer) clearInterval(pollTimer);
  pollTimer = setInterval(async () => {
    const res = await runHelper(['frontmost-app']);
    const proc = String(res.processName || '').toLowerCase();

    let nextPaused = false;
    let nextApp = '';
    let nextRuleAction = null;

    // 1. Check user-defined rules first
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
      mainWindow?.webContents.send('pause-state', { paused: isPausedForCreative, appName: pausedAppName });
    }
  }, 2200);
}

// ---------- Floating Dynamic Notch Hub Window (Windows) ----------
function positionNotchWindow(expanded = false) {
  if (!notchWindow || notchWindow.isDestroyed()) return;
  const allDisplays = screen.getAllDisplays();
  const idx = Math.max(0, Math.min(allDisplays.length - 1, Number(config.notchDisplayIndex) || 0));
  const target = allDisplays[idx] || screen.getPrimaryDisplay();
  const bounds = target.bounds;
  const isExp = expanded || !!config.notchPinned;
  const w = isExp ? 550 : Math.max(180, Math.min(360, Number(config.notchWidth) || 240));
  const h = isExp ? 276 : Math.max(24, Math.min(44, Number(config.notchHeight) || 30));
  const pos = config.notchPosition || 'top-center';

  let x = Math.round(bounds.x + (bounds.width - w) / 2);
  let y = bounds.y;
  if (pos === 'top-left') x = bounds.x + 16;
  else if (pos === 'top-right') x = bounds.x + bounds.width - w - 16;
  else if (pos === 'bottom-center') y = bounds.y + bounds.height - h;

  notchWindow.setBounds({ x, y, width: w, height: h }, false);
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
    broadcastNotchState();
    return;
  }
  notchWindow = new BrowserWindow({
    width: 250,
    height: 30,
    frame: false,
    transparent: true,
    resizable: false,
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
  notchWindow.setVisibleOnAllWorkspaces(true);
  positionNotchWindow(false);
  notchWindow.loadFile(path.join(__dirname, 'renderer', 'notch.html'));
  notchWindow.webContents.on('did-finish-load', () => broadcastNotchState());
  notchWindow.on('closed', () => { notchWindow = null; });
}

function createWindow(startHidden = false) {
  mainWindow = new BrowserWindow({
    width: 900,
    height: 640,
    show: !startHidden,
    minWidth: 760,
    minHeight: 540,
    title: 'NotchDisplay — Ayarlar',
    icon: getAssetPath('AppIcon.ico'),
    backgroundColor: '#00000000',
    backgroundMaterial: 'acrylic',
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
      backgroundMaterial: 'acrylic',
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

  const work = screen.getPrimaryDisplay().workArea;
  const w = 368;
  const h = Math.min(580, work.height - 24);
  const x = Math.round(work.x + work.width - w - 12);
  const y = Math.round(work.y + work.height - h - 12);
  popoverWindow.setBounds({ x, y, width: w, height: h }, false);
  popoverWindow.show();
  popoverWindow.focus();
}

function createTray() {
  const iconPath = getAssetPath('tray-icon.png');
  const icon = fs.existsSync(iconPath) ? nativeImage.createFromPath(iconPath) : nativeImage.createEmpty();
  tray = new Tray(icon);
  tray.setToolTip('NotchDisplay — Hızlı Kontrol');
  tray.on('click', () => togglePopoverWindow());
  const menu = Menu.buildFromTemplate([
    { label: 'Hızlı Kontrol Paneli', click: () => togglePopoverWindow() },
    { label: 'NotchDisplay — Ayarlar', click: () => { mainWindow?.show(); mainWindow?.focus(); } },
    { type: 'separator' },
    {
      label: 'Çıkış / Quit',
      click: async () => {
        isQuitting = true;
        await resetAllGamma();
        app.quit();
      }
    }
  ]);
  tray.setContextMenu(menu);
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
  const recent = prev.version === version && (Date.now() - (prev.timestamp || 0)) < 10 * 60 * 1000;
  const next = { version, attempts: recent ? (prev.attempts || 0) + 1 : 1, timestamp: Date.now() };
  try { fs.writeFileSync(getUpdateAttemptFile(), JSON.stringify(next), 'utf8'); } catch {}
}

function shouldSkipAutoInstallLoop(version) {
  const prev = readUpdateAttempt();
  return prev.version === version && (prev.attempts || 0) >= 2 && (Date.now() - (prev.timestamp || 0)) < 10 * 60 * 1000;
}

function buildWindowsUpdaterScript({ isPortable }) {
  if (isPortable) {
    return [
      '$ErrorActionPreference = "SilentlyContinue"',
      '$waitPid = [int]$env:OER_WAIT_PID',
      '$installer = $env:OER_INSTALLER',
      '$appExe = $env:OER_APP_EXE',
      'for ($i = 0; $i -lt 50; $i++) { if (-not (Get-Process -Id $waitPid -ErrorAction SilentlyContinue)) { break }; Start-Sleep -Milliseconds 300 }',
      'Start-Sleep -Milliseconds 600',
      'for ($j = 0; $j -lt 12; $j++) { try { Copy-Item -LiteralPath $installer -Destination $appExe -Force -ErrorAction Stop; break } catch { Start-Sleep -Milliseconds 500 } }',
      'if (Test-Path -LiteralPath $appExe) { Start-Process -FilePath $appExe }',
      'Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue'
    ].join('\r\n');
  }
  return [
    '$ErrorActionPreference = "SilentlyContinue"',
    '$waitPid = [int]$env:OER_WAIT_PID',
    '$procName = $env:OER_PROC_NAME',
    '$installer = $env:OER_INSTALLER',
    '$appExe = $env:OER_APP_EXE',
    '$installDir = $env:OER_INSTALL_DIR',
    'for ($i = 0; $i -lt 50; $i++) { if (-not (Get-Process -Id $waitPid -ErrorAction SilentlyContinue)) { break }; Start-Sleep -Milliseconds 300 }',
    'Get-Process -Name $procName -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue',
    'Start-Sleep -Milliseconds 700',
    '$needsAdmin = $false',
    'try { $probe = Join-Path $installDir ".oer-write-test"; [IO.File]::WriteAllText($probe, "ok"); Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue } catch { $needsAdmin = $true }',
    'if ($needsAdmin) {',
    '  Start-Process -FilePath $installer -ArgumentList "/S" -Verb RunAs -Wait',
    '} else {',
    '  $p = Start-Process -FilePath $installer -ArgumentList "/S" -Wait -PassThru',
    '  if ($null -eq $p -or $p.ExitCode -ne 0) { Start-Process -FilePath $installer -ArgumentList "/S" -Verb RunAs -Wait }',
    '}',
    'Start-Sleep -Milliseconds 800',
    'if (-not (Get-Process -Name $procName -ErrorAction SilentlyContinue)) { if (Test-Path -LiteralPath $appExe) { Start-Process -FilePath $appExe } }',
    'Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue'
  ].join('\r\n');
}

async function applyWindowsUpdateAndExit(installerPath) {
  if (updateState.status === 'installing') return;
  updateState = { ...updateState, status: 'installing' };
  broadcastUpdateState();
  recordUpdateAttempt(updateState.latestVersion || '');

  const portableTarget = process.env.PORTABLE_EXECUTABLE_FILE || '';
  const exePath = portableTarget || process.execPath;
  const installDir = path.dirname(exePath);
  const procName = path.basename(exePath, '.exe');
  const isPortable = Boolean(portableTarget);

  try {
    const scriptPath = path.join(os.tmpdir(), `notchdisplay-update-${Date.now()}.ps1`);
    fs.writeFileSync(scriptPath, buildWindowsUpdaterScript({ isPortable }), 'utf8');
    const child = spawn('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', scriptPath
    ], {
      detached: true,
      stdio: 'ignore',
      windowsHide: true,
      env: {
        ...process.env,
        OER_WAIT_PID: String(process.pid),
        OER_PROC_NAME: procName,
        OER_INSTALLER: installerPath,
        OER_APP_EXE: exePath,
        OER_INSTALL_DIR: installDir
      }
    });
    child.unref();
  } catch {
    shell.openPath(installerPath);
  }
  isQuitting = true;
  if (pollTimer) clearInterval(pollTimer);
  if (eyeRestTimer) clearInterval(eyeRestTimer);
  if (updateCheckTimer) clearInterval(updateCheckTimer);
  await resetAllGamma();
  if (tray) { try { tray.destroy(); } catch {} tray = null; }
  for (const w of BrowserWindow.getAllWindows()) {
    try { w.destroy(); } catch {}
  }
  setTimeout(() => app.exit(0), 150);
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
    const hasUpdate = Boolean(remote && isNewerVersion(remote, app.getVersion()));
    const releaseUrl = finalUrl;
    if (!hasUpdate) {
      updateState = { status: 'upToDate', latestVersion: app.getVersion(), installerPath: '', url: releaseUrl, progress: 100 };
      broadcastUpdateState();
      return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: false, url: releaseUrl };
    }
    const assetRegex = isPortable ? /portable.*\.exe$/i : /setup.*\.exe$/i;
    let setupName = isPortable ? `NotchDisplay-Portable-v${remote}.exe` : `NotchDisplay-Setup-v${remote}.exe`;
    let expectedSha = '';
    try {
      const { res: sr } = await fetchHttpsFollow(`https://github.com/${GITHUB_REPO}/releases/download/${rawTag}/SHA256SUMS.txt`);
      let st = '';
      for await (const c of sr) st += c;
      for (const line of st.split(/\r?\n/)) {
        const m = line.trim().match(/^([a-f0-9]{64})\s+\*?(.+)$/i);
        if (m && assetRegex.test(m[2].trim())) { expectedSha = m[1]; setupName = m[2].trim(); break; }
      }
    } catch {}
    const ghName = setupName.replace(/\s+/g, '.');
    const setupUrl = `https://github.com/${GITHUB_REPO}/releases/download/${rawTag}/${encodeURIComponent(ghName)}`;
    if (autoDownload) {
      updateState = { status: 'downloading', latestVersion: remote, installerPath: '', url: releaseUrl, progress: 0 };
      broadcastUpdateState();
      const dest = await downloadAndVerifyUpdate(setupUrl, ghName, expectedSha);
      updateState = { status: 'ready', latestVersion: remote, installerPath: dest, url: releaseUrl, progress: 100 };
      broadcastUpdateState();
      const isTR = config.language !== 'en';
      const skipLoop = shouldSkipAutoInstallLoop(remote);
      if (!isPausedForCreative && (interactive || !skipLoop)) {
        if (lastNotifiedUpdateVersion !== remote) {
          lastNotifiedUpdateVersion = remote;
          try {
            if (Notification.isSupported()) {
              new Notification({
                title: isTR ? `NotchDisplay v${remote} Kuruluyor` : `Installing NotchDisplay v${remote}`,
                body: isTR ? 'Güncelleme doğrulandı; uygulama kapatılıp yeni sürümle açılacak.' : 'Update verified; closing and relaunching now.'
              }).show();
            }
          } catch {}
        }
        setTimeout(() => {
          if (!isPausedForCreative && updateState.installerPath && fs.existsSync(updateState.installerPath)) {
            applyWindowsUpdateAndExit(updateState.installerPath);
          }
        }, 1200);
      } else if (lastNotifiedUpdateVersion !== remote) {
        lastNotifiedUpdateVersion = remote;
        try {
          if (Notification.isSupported()) {
            new Notification({
              title: isTR ? `NotchDisplay v${remote} Hazır` : `NotchDisplay v${remote} Ready`,
              body: isTR ? 'Güncelleme arka planda indirildi. Tek tıkla otomatik güncellenir.' : 'Update downloaded & verified. Click to auto-update.'
            }).show();
          }
        } catch {}
      }
      return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: true, ready: true, url: releaseUrl };
    }
    updateState = { status: 'ready', latestVersion: remote, installerPath: '', url: releaseUrl, progress: 0 };
    broadcastUpdateState();
    return { ok: true, currentVersion: app.getVersion(), latestVersion: remote, hasUpdate: true, url: releaseUrl };
  } catch {
    updateState = { ...updateState, status: 'idle' };
    broadcastUpdateState();
    return { ok: false, currentVersion: app.getVersion() };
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

app.whenReady().then(async () => {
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
  app.setLoginItemSettings({ openAtLogin: Boolean(config.launchAtLogin), name: 'NotchDisplay', args: ['--background'] });
  const list = await runHelper(['list']);
  displaysCache = normalizeDisplays(list);
  const startHidden = process.argv.includes('--background');
  createWindow(startHidden);
  createTray();
  syncNotchWindow();
  await applyAllGamma();
  updateEyeRestTimer();
  startRuleAndCreativePolling();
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
    displaysCache = normalizeDisplays(res);
    broadcastNotchState();
    return displaysCache;
  });

  ipcMain.handle('get-config', () => config);

  ipcMain.handle('save-config', async (_e, next) => {
    config = { ...config, ...next };
    persistConfig();
    app.setLoginItemSettings({ openAtLogin: Boolean(config.launchAtLogin), name: 'NotchDisplay', args: ['--background'] });
    updateEyeRestTimer();
    syncNotchWindow();
    await applyAllGamma();
    if (mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.webContents.send('config-updated', config);
    }
    return config;
  });

  ipcMain.handle('set-brightness', async (_e, index, value) => runHelper(['set-brightness', String(index), String(Math.round(value))]));
  ipcMain.handle('set-contrast', async (_e, index, value) => runHelper(['set-contrast', String(index), String(Math.round(value))]));
  ipcMain.handle('set-rotation', async (_e, deviceName, degrees) => runHelper(['set-rotation', String(deviceName), String(degrees)]));
  ipcMain.handle('set-refresh-rate', async (_e, deviceName, hz) => runHelper(['set-refresh-rate', String(deviceName), String(hz)]));
  ipcMain.handle('arrange-display', async (_e, deviceName, anchorDeviceName, side) => runHelper(['arrange', String(deviceName), String(anchorDeviceName), String(side)]));
  ipcMain.handle('set-primary-display', async (_e, deviceName) => runHelper(['set-primary', String(deviceName)]));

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
    if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('config-updated', config);
    if (popoverWindow && !popoverWindow.isDestroyed()) popoverWindow.webContents.send('config-updated', config);
    return config;
  });

  ipcMain.handle('apply-preset-for-display', async (_e, deviceName, presetId) => {
    const p = PRESETS[presetId];
    if (!p || !deviceName) return config;
    config.profiles[deviceName] = { enabled: true, preset: presetId, ...p };
    persistConfig();
    await applyAllGamma();
    if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('config-updated', config);
    if (popoverWindow && !popoverWindow.isDestroyed()) popoverWindow.webContents.send('config-updated', config);
    return config;
  });

  ipcMain.handle('toggle-popover', () => { togglePopoverWindow(); return { ok: true }; });
  ipcMain.handle('quit-app', async () => { isQuitting = true; await resetAllGamma(); app.quit(); return { ok: true }; });

  ipcMain.handle('get-audio-info', () => new Promise((resolve) => {
    if (process.platform !== 'win32') return resolve({ volume: 50, muted: false, deviceName: 'Sistem Sesi' });
    const ps = `
      [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
      $dev = (Get-CimInstance Win32_SoundDevice | Where-Object { $_.Status -eq 'OK' } | Select-Object -First 1 -ExpandProperty Name)
      if (-not $dev) { $dev = 'Sistem Sesi' }
      @{ volume = 50; muted = $false; deviceName = "$dev" } | ConvertTo-Json -Compress
    `;
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], { windowsHide: true, timeout: 2200 }, (err, stdout) => {
      if (err || !stdout) return resolve({ volume: 50, muted: false, deviceName: 'Sistem Sesi' });
      try { resolve(JSON.parse(stdout.trim())); } catch { resolve({ volume: 50, muted: false, deviceName: 'Sistem Sesi' }); }
    });
  }));

  ipcMain.handle('set-audio-volume', (_e, percent) => {
    if (process.platform !== 'win32') return { ok: false };
    const clamped = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
    const ps = `
      Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume {
  int f(); int g(); int h(); int i();
  int SetMasterVolumeLevelScalar(float fLevel, Guid pguidEventContext);
}
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice {
  int Activate(ref Guid id, int clsCtx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator {
  int f();
  int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice dev);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
public class VolCtrl {
  public static void Set(float level) {
    var e = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
    IMMDevice d; e.GetDefaultAudioEndpoint(0, 1, out d);
    var iid = typeof(IAudioEndpointVolume).GUID;
    object o; d.Activate(ref iid, 23, IntPtr.Zero, out o);
    ((IAudioEndpointVolume)o).SetMasterVolumeLevelScalar(level, Guid.Empty);
  }
}
'@
      [VolCtrl]::Set(${(clamped / 100).toFixed(2)})
    `;
    spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], { windowsHide: true });
    return { ok: true };
  });

  ipcMain.handle('disable-dimming-all', async () => {
    for (const d of displaysCache) {
      const existing = config.profiles[d.deviceName] || {};
      config.profiles[d.deviceName] = { ...existing, enabled: false };
    }
    persistConfig();
    await resetAllGamma();
    broadcastNotchState();
    if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('config-updated', config);
    if (popoverWindow && !popoverWindow.isDestroyed()) popoverWindow.webContents.send('config-updated', config);
    return config;
  });

  ipcMain.handle('apply-preset-for-display', async (_e, deviceName, presetId) => {
    const p = PRESETS[presetId];
    if (!p || !deviceName) return config;
    config.profiles[deviceName] = { enabled: true, preset: presetId, ...p };
    persistConfig();
    await applyAllGamma();
    if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('config-updated', config);
    if (popoverWindow && !popoverWindow.isDestroyed()) popoverWindow.webContents.send('config-updated', config);
    return config;
  });

  ipcMain.handle('toggle-popover', () => { togglePopoverWindow(); return { ok: true }; });
  ipcMain.handle('quit-app', async () => { isQuitting = true; await resetAllGamma(); app.quit(); return { ok: true }; });

  ipcMain.handle('get-audio-info', () => new Promise((resolve) => {
    if (process.platform !== 'win32') return resolve({ volume: 50, muted: false, deviceName: 'Sistem Sesi' });
    const ps = `
      [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
      $dev = (Get-CimInstance Win32_SoundDevice | Where-Object { $_.Status -eq 'OK' } | Select-Object -First 1 -ExpandProperty Name)
      if (-not $dev) { $dev = 'Sistem Sesi' }
      @{ volume = 50; muted = $false; deviceName = "$dev" } | ConvertTo-Json -Compress
    `;
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], { windowsHide: true, timeout: 2200 }, (err, stdout) => {
      if (err || !stdout) return resolve({ volume: 50, muted: false, deviceName: 'Sistem Sesi' });
      try { resolve(JSON.parse(stdout.trim())); } catch { resolve({ volume: 50, muted: false, deviceName: 'Sistem Sesi' }); }
    });
  }));

  ipcMain.handle('set-audio-volume', (_e, percent) => {
    if (process.platform !== 'win32') return { ok: false };
    const clamped = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
    const ps = `
      Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume {
  int f(); int g(); int h(); int i();
  int SetMasterVolumeLevelScalar(float fLevel, Guid pguidEventContext);
}
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice {
  int Activate(ref Guid id, int clsCtx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator {
  int f();
  int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice dev);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
public class VolCtrl {
  public static void Set(float level) {
    var e = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
    IMMDevice d; e.GetDefaultAudioEndpoint(0, 1, out d);
    var iid = typeof(IAudioEndpointVolume).GUID;
    object o; d.Activate(ref iid, 23, IntPtr.Zero, out o);
    ((IAudioEndpointVolume)o).SetMasterVolumeLevelScalar(level, Guid.Empty);
  }
}
'@
      [VolCtrl]::Set(${(clamped / 100).toFixed(2)})
    `;
    spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], { windowsHide: true });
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
    }
    return { ok: true };
  });

  // Live Windows Media (SMTC) info + Media key controls + Quick Shortcuts
  ipcMain.handle('get-media-info', () => new Promise((resolve) => {
    if (process.platform !== 'win32') return resolve({ title: '', artist: '', playing: false });
    const psScript = `
      [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
      Add-Type -AssemblyName System.Runtime.WindowsRuntime
      $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation\`1' })[0]
      function Await($op, $type) { $t = $asTaskGeneric.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(1500) | Out-Null; $t.Result }
      [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime] | Out-Null
      $mgr = Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
      $sess = $mgr.GetCurrentSession()
      if ($null -eq $sess) { '{"title":"","artist":"","playing":false}'; exit }
      $props = Await ($sess.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
      $pb = $sess.GetPlaybackInfo()
      $playing = ($pb.PlaybackStatus -eq 4)
      @{ title = "$($props.Title)"; artist = "$($props.Artist)"; playing = $playing; app = "$($sess.SourceAppUserModelId)" } | ConvertTo-Json -Compress
    `;
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', psScript], { windowsHide: true, timeout: 2500 }, (err, stdout) => {
      if (err || !stdout) return resolve({ title: '', artist: '', playing: false });
      try { resolve(JSON.parse(stdout.trim())); } catch { resolve({ title: '', artist: '', playing: false }); }
    });
  }));

  ipcMain.handle('media-control', (_e, action) => {
    if (process.platform !== 'win32') return { ok: false };
    const vkMap = { playPause: '0xB3', next: '0xB0', prev: '0xB1', mute: '0xAD', volUp: '0xAF', volDown: '0xAE' };
    const vk = vkMap[action];
    if (!vk) return { ok: false };
    const ps = `Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public class K { [DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, int dwFlags, int dwExtraInfo); }'; [K]::keybd_event(${vk},0,0,0); [K]::keybd_event(${vk},0,2,0)`;
    spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], { windowsHide: true });
    return { ok: true };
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

  // File Shelf (Program / File carry tray in Notch)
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
  ipcMain.handle('check-updates', () => checkGitHubUpdates(true, true));
  ipcMain.handle('get-update-state', () => updateState);
  ipcMain.handle('install-ready-update', async () => {
    if (updateState.installerPath && fs.existsSync(updateState.installerPath)) {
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
});

app.on('before-quit', async () => {
  isQuitting = true;
  if (pollTimer) clearInterval(pollTimer);
  if (eyeRestTimer) clearInterval(eyeRestTimer);
  if (updateCheckTimer) clearInterval(updateCheckTimer);
  await resetAllGamma();
});
