const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('api', {
  init: () => ipcRenderer.invoke('init'),
  setItems: (items, name, gone) => ipcRenderer.send('set-items', items, name, gone),
  undo: () => ipcRenderer.send('undo'),
  redo: () => ipcRenderer.send('redo'),
  setSettings: patch => ipcRenderer.send('set-settings', patch),
  resize: (w, h) => ipcRenderer.send('resize', w, h),
  moveStart: () => ipcRenderer.send('move-start'),
  moveEnd: () => ipcRenderer.send('move-end'),
  menu: () => ipcRenderer.send('menu'),
  rowMenu: (i, done) => ipcRenderer.send('row-menu', i, done),
  focusWin: () => ipcRenderer.send('focus-win'),
  blurWin: () => ipcRenderer.send('blur-win'),
  on: (ch, f) => ipcRenderer.on(ch, (_e, ...a) => f(...a)),
});
