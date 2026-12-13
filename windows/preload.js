const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('monitorStudyo', {
  getAppInfo: () => ipcRenderer.invoke('get-app-info'),
  getDisplays: () => ipcRenderer.invoke('get-displays'),
  getConfig: () => ipcRenderer.invoke('get-config'),
  saveConfig: (cfg) => ipcRenderer.invoke('save-config', cfg),
  setBrightness: (index, value) => ipcRenderer.invoke('set-brightness', index, value),
  setContrast: (index, value) => ipcRenderer.invoke('set-contrast', index, value),
  applyProfile: (deviceName, profile) => ipcRenderer.invoke('apply-profile', deviceName, profile),
  applyPresetAll: (presetId) => ipcRenderer.invoke('apply-preset-all', presetId),
  disableDimmingAll: () => ipcRenderer.invoke('disable-dimming-all'),
  testEyeRest: () => ipcRenderer.invoke('test-eye-rest'),
  checkUpdates: () => ipcRenderer.invoke('check-updates'),
  openExternal: (url) => ipcRenderer.invoke('open-external', url),
  onPauseStateChanged: (cb) => ipcRenderer.on('pause-state', (_e, payload) => cb(payload))
});
