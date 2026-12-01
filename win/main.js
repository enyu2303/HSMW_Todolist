// 할일목록 (Windows판, Mac에서도 실행 가능) — Mac판(main.swift)과 같은 기능·디자인
const { app, BrowserWindow, ipcMain, Menu, Tray, screen, shell, nativeImage } = require('electron');
const fs = require('fs');
const path = require('path');
const { makeIcon } = require('./icon');

if (!app.requestSingleInstanceLock()) { app.quit(); }

// ── 저장 위치: %APPDATA%\할일목록\할일.md (Mac판과 같은 형식) ──
const dataDir = path.join(app.getPath('appData'), '할일목록');
fs.mkdirSync(dataDir, { recursive: true });
const todoFile = path.join(dataDir, '할일.md');
const settingsFile = path.join(dataDir, 'settings.json');

const DEF = { fontMode: 'game', theme: 'ggd', ggdSkin: 'brown', width: 300, fontScale: 1, alpha: 1, collapsed: false, hidden: false, x: null, y: null, display: null };
let S = { ...DEF };
try { S = { ...DEF, ...JSON.parse(fs.readFileSync(settingsFile, 'utf8')) }; } catch (_) {}
const saveS = () => { try { fs.writeFileSync(settingsFile, JSON.stringify(S, null, 2)); } catch (_) {} };

let items = [];
let lastMtime = 0;
const mtime = () => { try { return fs.statSync(todoFile).mtimeMs; } catch (_) { return 0; } };
function parse(text) {
  const out = [];
  for (const raw of text.split(/\r?\n/)) {
    const t = raw.trim();
    if (/^- \[[xX]\] /.test(t)) out.push({ text: t.slice(6), done: true });
    else if (t.startsWith('- [ ] ')) out.push({ text: t.slice(6), done: false });
    else if (t.startsWith('- ')) out.push({ text: t.slice(2), done: false });
  }
  return out;
}
function loadItems() {
  try { items = parse(fs.readFileSync(todoFile, 'utf8')); } catch (_) { items = []; }
  lastMtime = mtime();
}
function saveItems() {
  fs.writeFileSync(todoFile, items.map(i => `- [${i.done ? 'x' : ' '}] ${i.text}`).join('\n') + '\n');
  lastMtime = mtime();
}
if (!fs.existsSync(todoFile)) {
  items = [
    { text: '아래 칸에 할 일 적고 Enter', done: false },
    { text: '눌러서 체크 · 더블클릭 수정', done: false },
    { text: '줄 끌어서 순서 바꾸기 · 오른쪽 클릭 메뉴', done: false },
  ];
  saveItems();
}
loadItems();

let win = null, setWin = null, tray = null;
const send = (ch, ...a) => { for (const w of [win, setWin]) if (w && !w.isDestroyed()) w.webContents.send(ch, ...a); };

// ── 실행 취소 (Mac판과 같음): 바꾸기 직전 목록을 통째로 기억했다가 되돌림, 100번까지, 앱을 끄면 사라짐 ──
const undoStack = [], redoStack = [];
const clone = l => l.map(i => ({ text: i.text, done: !!i.done }));
const same = (a, b) => a.length === b.length && a.every((x, k) => x.text === b[k].text && x.done === b[k].done);
function record(before, name) {
  if (!name || same(before, items)) return;
  undoStack.push({ items: clone(before), name });
  if (undoStack.length > 100) undoStack.shift();
  redoStack.length = 0;
}
function step(from, to) {
  const e = from.pop();
  if (!e) return;
  to.push({ items: clone(items), name: e.name });   // 되돌린 걸 다시 실행할 수 있게
  items = e.items; saveItems(); send('items', items);
}
const undoLast = () => step(undoStack, redoStack);
const redoLast = () => step(redoStack, undoStack);
function undoMenuItems() {
  const u = undoStack[undoStack.length - 1], r = redoStack[redoStack.length - 1];
  return [
    { label: u ? `실행 취소: ${u.name}` : '실행 취소', accelerator: 'CmdOrCtrl+Z', registerAccelerator: false, enabled: !!u, click: undoLast },
    { label: r ? `다시 실행: ${r.name}` : '다시 실행', accelerator: process.platform === 'darwin' ? 'Shift+Cmd+Z' : 'Ctrl+Y', registerAccelerator: false, enabled: !!r, click: redoLast },
  ];
}
// 지운 글 보관 (앱을 껐다 켜도 찾을 수 있게): 같은 폴더 '지운 항목.md' 맨 뒤에 날짜와 함께
const deletedFile = path.join(dataDir, '지운 항목.md');
function keepDeleted(gone) {
  if (!gone || !gone.length) return;
  const d = new Date(), p = n => String(n).padStart(2, '0');
  const at = `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
  try { fs.appendFileSync(deletedFile, gone.map(i => `- [${i.done ? 'x' : ' '}] ${i.text}  (${at} 지움)`).join('\n') + '\n'); } catch (_) {}
}
function changeItems(list, name, gone) {
  const b = clone(items);
  items = clone(list); saveItems();
  keepDeleted(gone);
  record(b, name);
}

// 파일을 밖에서 고쳐도 반영
fs.watchFile(todoFile, { interval: 1500 }, () => {
  if (mtime() !== lastMtime) { loadItems(); send('items', items); }
});

// ── 위치 ──
function targetDisplay() {
  const ds = screen.getAllDisplays();
  return ds.find(d => d.id === S.display) || ds.reduce((a, b) => (b.bounds.x + b.bounds.width > a.bounds.x + a.bounds.width ? b : a));
}
function placeDefault() {
  const d = targetDisplay();
  win.setPosition(d.workArea.x + 12, d.workArea.y + 12);
  savePos();
}
function savePos() {
  const [x, y] = win.getPosition();
  S.x = x; S.y = y; saveS();
}
function setS(patch) {
  S = { ...S, ...patch };
  saveS();
  if (win) win.setOpacity(Math.max(0.2, Math.min(1, S.alpha)));
  send('settings', S);
}

function createWindow() {
  win = new BrowserWindow({
    width: S.width, height: 200, frame: false, transparent: true, resizable: false,
    alwaysOnTop: true, skipTaskbar: true, hasShadow: false, show: false,
    maximizable: false, minimizable: false, fullscreenable: false,
    backgroundColor: '#00000000',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true },
  });
  win.setAlwaysOnTop(true, 'floating');
  win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
  win.setOpacity(S.alpha);
  win.setMenu(null);
  const ok = S.x != null && screen.getAllDisplays().some(d => {
    const a = d.workArea; return S.x >= a.x - 20 && S.x < a.x + a.width - 20 && S.y >= a.y - 20 && S.y < a.y + a.height - 20;
  });
  if (ok) win.setPosition(S.x, S.y); else placeDefault();
  win.loadFile('index.html');
  win.once('ready-to-show', () => { if (!S.hidden) win.showInactive(); });
}

// ── 메뉴 (트레이 아이콘 · 위쪽 바 오른쪽 클릭) ──
const THEMES = [['basic', '기본'], ['ggd', '구스구스덕'], ['amongus', '어몽어스']];
function buildMenu() {
  const cur = screen.getDisplayMatching(win.getBounds()).id;
  return Menu.buildFromTemplate([
    ...undoMenuItems(),
    { label: '지운 항목 보기 (지운 항목.md)', click: () => shell.openPath(fs.existsSync(deletedFile) ? deletedFile : dataDir) },
    { type: 'separator' },
    // 디자인 › 기본 / 구스구스덕 ▸ (맵 색) / 어몽어스
    { label: '디자인', submenu: THEMES.map(([k, t]) => k === 'ggd'
      ? { label: (S.theme === 'ggd' ? '✓ ' : '') + t, submenu: [['brown', '갈색'], ['green', '초록'], ['purple', '보라'], ['gray', '회색']].map(([c, ct]) => ({ label: ct, type: 'radio', checked: S.theme === 'ggd' && (S.ggdSkin || 'brown') === c, click: () => setS({ ggdSkin: c, theme: 'ggd' }) })) }
      : { label: t, type: 'radio', checked: S.theme === k, click: () => setS({ theme: k }) }) },
    { label: '글꼴', submenu: [['system', '기본'], ['game', '게임']].map(([k, t]) => ({ label: t, type: 'radio', checked: S.fontMode === k, click: () => setS({ fontMode: k }) })) },
    { label: win.isVisible() ? '숨기기' : '보이기', click: toggleHidden },
    { label: '설정 (폭 · 글자 크기 · 투명도)…', click: openSettings },
    { type: 'separator' },
    { label: '완료한 항목 지우기', click: () => { changeItems(items.filter(i => !i.done), '완료한 항목 지우기', items.filter(i => i.done)); send('items', items); } },
    { type: 'separator' },
    { label: '모니터', submenu: screen.getAllDisplays().map((d, i) => ({
      label: `모니터 ${i + 1} (${d.size.width}×${d.size.height})`, type: 'radio', checked: d.id === cur,
      click: () => { S.display = d.id; placeDefault(); },
    })) },
    { label: '왼쪽 위로 되돌리기', click: placeDefault },
    { label: '컴퓨터 켤 때 자동 실행', type: 'checkbox', checked: app.getLoginItemSettings().openAtLogin,
      click: m => app.setLoginItemSettings({ openAtLogin: m.checked }) },
    { type: 'separator' },
    { label: '종료', click: () => app.quit() },
  ]);
}
function toggleHidden() {
  if (win.isVisible()) { win.hide(); setS({ hidden: true }); }
  else { win.showInactive(); setS({ hidden: false }); }
}
function openSettings() {
  if (setWin && !setWin.isDestroyed()) { setWin.show(); setWin.focus(); return; }
  const b = win.getBounds();
  setWin = new BrowserWindow({
    width: 420, height: 340, x: b.x + b.width + 12, y: b.y, resizable: false, minimizable: false, maximizable: false,
    alwaysOnTop: true, title: '할일목록 설정', autoHideMenuBar: true, show: false,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true },
  });
  setWin.setMenu(null);
  setWin.loadFile('settings.html');
  setWin.once('ready-to-show', () => setWin.show());
}

// ── 화면과 주고받기 ──
ipcMain.handle('init', () => ({ items, settings: S }));
ipcMain.on('set-items', (_e, list, name, gone) => changeItems(list, name, gone));
ipcMain.on('undo', undoLast);
ipcMain.on('redo', redoLast);
ipcMain.on('set-settings', (_e, patch) => setS(patch));
ipcMain.on('resize', (_e, w, h) => {
  if (!win) return;
  const [x, y] = win.getPosition();
  win.setBounds({ x, y, width: Math.max(80, Math.ceil(w)), height: Math.max(20, Math.ceil(h)) });
});
let moveTimer = null, moveOff = null;
ipcMain.on('move-start', () => {
  const c = screen.getCursorScreenPoint(), [x, y] = win.getPosition();
  moveOff = { x: c.x - x, y: c.y - y };
  clearInterval(moveTimer);
  moveTimer = setInterval(() => {
    const p = screen.getCursorScreenPoint();
    win.setPosition(p.x - moveOff.x, p.y - moveOff.y);
  }, 10);
  setTimeout(() => { if (moveTimer) { clearInterval(moveTimer); moveTimer = null; savePos(); } }, 60000);
});
ipcMain.on('move-end', () => { clearInterval(moveTimer); moveTimer = null; savePos(); });
ipcMain.on('menu', () => buildMenu().popup({ window: win }));
ipcMain.on('row-menu', (_e, i, done) => {
  const act = a => () => win.webContents.send('row-action', a, i);
  Menu.buildFromTemplate([
    { label: done ? '체크 해제' : '체크', click: act('toggle') },
    { label: '수정', click: act('edit') },
    { label: '위로', click: act('up') },
    { label: '아래로', click: act('down') },
    { type: 'separator' },
    { label: '삭제', click: act('delete') },
    { type: 'separator' },
    ...undoMenuItems(),
  ]).popup({ window: win });
});
ipcMain.on('focus-win', () => win.focus());
ipcMain.on('blur-win', () => win.blur());

app.on('second-instance', () => { if (win) { win.showInactive(); setS({ hidden: false }); } });
app.whenReady().then(() => {
  // Mac에서 미리 돌릴 때도 Mac판처럼 독에 보이고, 독 아이콘을 누르면 숨긴 목록이 다시 나옴
  if (process.platform === 'darwin' && app.dock) {
    const shared = path.join(__dirname, '..', 'icon.png');
    app.dock.setIcon(fs.existsSync(shared) ? nativeImage.createFromPath(shared) : nativeImage.createFromBuffer(makeIcon(256)));
  }
  app.on('activate', () => { if (win && !win.isVisible()) { win.showInactive(); setS({ hidden: false }); } });
  createWindow();
  tray = new Tray(nativeImage.createFromBuffer(makeIcon(32), { scaleFactor: 2 }));
  tray.setToolTip('할일목록');
  const pop = () => tray.popUpContextMenu(buildMenu());
  tray.on('click', pop);
  tray.on('right-click', pop);
  if (process.argv.includes('--settings')) openSettings();
});
app.on('window-all-closed', e => { /* 트레이에 남음 */ });
