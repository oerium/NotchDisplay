const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('notchDisplay', {
  getAppInfo: () => ipcRenderer.invoke('get-app-info'),
  getDisplays: () => ipcRenderer.invoke('get-displays'),
  getConfig: () => ipcRenderer.invoke('get-config'),
  saveConfig: (cfg) => ipcRenderer.invoke('save-config', cfg),
  setBrightness: (index, value) => ipcRenderer.invoke('set-brightness', index, value),
  setContrast: (index, value) => ipcRenderer.invoke('set-contrast', index, value),
  setRotation: (deviceName, degrees) => ipcRenderer.invoke('set-rotation', deviceName, degrees),
  setRefreshRate: (deviceName, hz) => ipcRenderer.invoke('set-refresh-rate', deviceName, hz),
  arrangeDisplay: (deviceName, anchorDeviceName, side) => ipcRenderer.invoke('arrange-display', deviceName, anchorDeviceName, side),
  setPrimaryDisplay: (deviceName) => ipcRenderer.invoke('set-primary-display', deviceName),
  applyProfile: (deviceName, profile) => ipcRenderer.invoke('apply-profile', deviceName, profile),
  applyPresetAll: (presetId) => ipcRenderer.invoke('apply-preset-all', presetId),
  disableDimmingAll: () => ipcRenderer.invoke('disable-dimming-all'),
  testEyeRest: () => ipcRenderer.invoke('test-eye-rest'),
  checkUpdates: () => ipcRenderer.invoke('check-updates'),
  getUpdateState: () => ipcRenderer.invoke('get-update-state'),
  installReadyUpdate: () => ipcRenderer.invoke('install-ready-update'),
  openExternal: (url) => ipcRenderer.invoke('open-external', url),
  submitFeedback: (payload) => ipcRenderer.invoke('submit-feedback', payload),
  onPauseStateChanged: (cb) => ipcRenderer.on('pause-state', (_e, payload) => cb(payload)),
  onUpdateStateChanged: (cb) => ipcRenderer.on('update-state', (_e, payload) => cb(payload))
});
