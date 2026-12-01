// 목록 화면
const root = document.getElementById('root');
let S = { theme: 'ggd', width: 300, fontScale: 1, collapsed: false };
let items = [];           // {id, text, done}
let idSeq = 1;
let editing = -1;
let newText = '';
let addFocused = false;
let rowDrag = null;
let tapTimer = null, tapRow = -1;

const SVG = {
  sq: '<svg viewBox="0 0 16 16"><rect x="1.5" y="1.5" width="13" height="13" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.5"/></svg>',
  sqOn: '<svg viewBox="0 0 16 16"><rect x="1" y="1" width="14" height="14" rx="3" fill="#5cdb6b"/><path d="M4.2 8.3l2.5 2.5 5-5.4" fill="none" stroke="#fff" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/></svg>',
  scope: '<svg viewBox="0 0 16 16"><g fill="none" stroke="#000" stroke-opacity=".85" stroke-width="3.6"><circle cx="8" cy="8" r="5"/><path d="M8 .8v3.4M8 11.8v3.4M.8 8h3.4M11.8 8h3.4"/></g><g fill="none" stroke="#e3b345" stroke-width="1.8"><circle cx="8" cy="8" r="5"/><path d="M8 .8v3.4M8 11.8v3.4M.8 8h3.4M11.8 8h3.4"/></g><circle cx="8" cy="8" r="1.4" fill="#e3b345"/></svg>',
  ckOn: '<svg viewBox="0 0 16 16"><circle cx="8" cy="8" r="7.2" fill="#000" fill-opacity=".85"/><circle cx="8" cy="8" r="6.2" fill="#5cdb6b"/><path d="M4.8 8.2l2.2 2.2 4.2-4.6" fill="none" stroke="#fff" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/></svg>',
};
const esc = s => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

function withIds(list) {
  const old = items.slice();
  return list.map(it => {
    const j = old.findIndex(o => o.text === it.text);
    let id;
    if (j >= 0) { id = old[j].id; old.splice(j, 1); } else id = idSeq++;
    return { id, text: it.text, done: !!it.done };
  });
}
// name = 실행 취소 메뉴에 보일 이름, gone = 지운 항목 (지운 항목.md에 남김)
const plain = l => l.map(({ text, done }) => ({ text, done }));
const commit = (name, gone) => api.setItems(plain(items), name, gone ? plain(gone) : undefined);
const short = t => [...t].length > 14 ? [...t].slice(0, 14).join('') + '…' : t;
function removeAt(i) { const gone = items.splice(i, 1); commit(`'${short(gone[0].text)}' 삭제`, gone); render(); }
function moveRow(i, j) { swap(i, j); commit('순서 바꾸기'); render(); }

function icon(it) {
  if (S.theme === 'amongus') return '';
  if (S.theme === 'basic') return `<span class="ic">${it.done ? SVG.sqOn : SVG.sq}</span>`;
  return `<span class="ic">${it.done ? SVG.ckOn : SVG.scope}</span>`;
}
function rowsHTML() {
  return items.map((it, i) => `<div class="row ${it.done ? 'done' : ''}" data-i="${i}">${icon(it)}${
    editing === i ? `<input class="edit ol" value="${esc(it.text)}">` : `<span class="txt ol">${esc(it.text)}</span>`
  }<span class="del ol" title="삭제">✕</span></div>`).join('');
}
const addHTML = ph => `<div class="add ${addFocused || newText || !items.length ? 'show' : ''}"><span class="plus">+</span><input class="addin" placeholder="${ph}"></div>`;

function render() {
  const n = items.length, d = items.filter(i => i.done).length;
  const p = n ? (d / n) * 100 : 0;
  root.className = S.theme + ' skin-' + (S.ggdSkin || 'brown') + (S.fontMode === 'system' ? '' : ' fgame');
  root.style.setProperty('--w', S.width + 'px');
  root.style.setProperty('--f', S.fontScale);
  let h = '';
  if (S.theme === 'basic') {
    h = `<div class="box">
      <div class="head drag"><span class="title">할 일</span><span class="cnt ${n && d === n ? 'all' : ''}">${d} / ${n}</span><span class="btn col">${S.collapsed ? '▸' : '▾'}</span></div>
      <div class="pbar drag"><div class="fill" style="width:${p}%"></div></div>
      ${S.collapsed ? '' : `<div class="rows">${rowsHTML()}</div>${addHTML('할 일 추가')}`}
    </div>`;
  } else if (S.theme === 'ggd') {
    // 테두리 반짝 줄 (게임 캡처 실측 자리, 상자 폭 비율 %)
    const sh = (top, bot) => top.map(([a, z]) => `<i class="sh t" style="left:${a}%;width:${z - a}%"></i>`).join('') + bot.map(([a, z]) => `<i class="sh b" style="left:${a}%;width:${z - a}%"></i>`).join('');
    h = `<div class="pbar drag"><div class="fill" style="width:${p}%"></div>${sh([[8.5, 31]], [])}</div>
      <div class="head drag">${sh([[21.5, 33.5], [68.5, 71.5]], [[6, 8.5], [18, 42]])}<span class="title">업무</span><span class="btn col"><i class="tri ${S.collapsed ? 'dn' : ''}"></i></span></div>
      ${S.collapsed ? '' : `<div class="list"><div class="rows">${rowsHTML()}</div>${addHTML('업무 추가')}</div>`}`;
  } else {
    let ticks = '';
    for (let i = 1; i < Math.max(n, 1); i++) ticks += `<i class="tick" style="left:${(i / n) * 100}%"></i>`;
    h = `<div class="pbar drag"><div class="track"><div class="tin"><div class="fill" style="width:${p}%"></div>${ticks}</div></div><span class="lbl ol">TOTAL TASKS COMPLETED</span></div>
      ${S.collapsed ? `<div class="tab solo btn col ol">일과</div>`
        : `<div class="list"><div class="items"><div class="rows">${rowsHTML()}</div>${addHTML('일과 추가')}</div><div class="tab btn col ol">일과</div></div>`}`;
  }
  root.innerHTML = h;

  const addin = root.querySelector('.addin');
  if (addin) {
    addin.value = newText;
    addin.addEventListener('input', () => { newText = addin.value; });
    addin.addEventListener('focus', () => { addFocused = true; addin.parentElement.classList.add('show'); api.focusWin(); });
    addin.addEventListener('blur', () => { addFocused = false; if (!newText) addin.parentElement.classList.remove('show'); });
    addin.addEventListener('keydown', e => {
      if (e.key === 'Enter' && !e.isComposing) {
        const t = newText.trim();
        if (t) { items.push({ id: idSeq++, text: t, done: false }); commit(`'${short(t)}' 추가`); }
        newText = ''; addFocused = true; render();
      } else if (e.key === 'Escape') { newText = ''; addin.value = ''; addin.blur(); api.blurWin(); }
    });
    if (addFocused) { addin.focus(); }
  }
  const ed = root.querySelector('.edit');
  if (ed) {
    ed.focus(); ed.select();
    let done = false;
    const fin = save => {
      if (done) return; done = true;
      const i = editing; editing = -1;
      if (save && items[i]) {
        const t = ed.value.trim();
        if (!t) { const gone = items.splice(i, 1); commit(`'${short(gone[0].text)}' 삭제`, gone); }
        else if (t !== items[i].text) { items[i].text = t; commit(`'${short(t)}' 수정`); }
      }
      render();
    };
    ed.addEventListener('keydown', e => { if (e.key === 'Enter' && !e.isComposing) fin(true); else if (e.key === 'Escape') fin(false); });
    ed.addEventListener('blur', () => fin(true));
  }
}

function toggle(i) {
  if (!items[i]) return;
  items[i].done = !items[i].done;
  commit(`'${short(items[i].text)}' ${items[i].done ? '체크' : '체크 해제'}`); render();
}
function startEdit(i) { editing = i; api.focusWin(); render(); }

// ── 마우스 ──
let moving = false;
root.addEventListener('pointerdown', e => {
  if (e.button !== 0) return;
  if (e.target.closest('input')) return;
  const btn = e.target.closest('.btn');
  if (btn) { api.setSettings({ collapsed: !S.collapsed }); return; }
  const del = e.target.closest('.del');
  if (del) { removeAt(+del.parentElement.dataset.i); api.focusWin(); return; }   // 바로 Ctrl+Z로 되돌릴 수 있게 창이 키보드를 받음
  if (e.target.closest('.drag')) { moving = true; api.moveStart(); e.preventDefault(); return; }
  const row = e.target.closest('.row');
  if (row && editing < 0) {
    row.setPointerCapture(e.pointerId);
    const r = row.getBoundingClientRect();
    rowDrag = { row, i: +row.dataset.i, startY: e.clientY, grab: e.clientY - r.top, active: false, onIcon: !!e.target.closest('.ic') };
    e.preventDefault();
  }
});
window.addEventListener('pointermove', e => {
  if (!rowDrag) return;
  const d = rowDrag;
  if (!d.active && Math.abs(e.clientY - d.startY) > 5) { d.active = true; d.row.classList.add('dragging'); }
  if (!d.active) return;
  d.row.style.transform = 'none';
  let r = d.row.getBoundingClientRect();
  const want = e.clientY - d.grab;           // 끄는 줄 윗변이 있어야 할 자리
  const mid = want + r.height / 2;
  const prev = d.row.previousElementSibling, next = d.row.nextElementSibling;
  if (prev && prev.classList.contains('row')) {
    const pr = prev.getBoundingClientRect();
    if (mid < pr.top + pr.height / 2) { d.row.parentNode.insertBefore(d.row, prev); swap(d.i, d.i - 1); d.i--; }
  }
  if (next && next.classList.contains('row')) {
    const nr = next.getBoundingClientRect();
    if (mid > nr.top + nr.height / 2) { d.row.parentNode.insertBefore(next, d.row); swap(d.i, d.i + 1); d.i++; }
  }
  r = d.row.getBoundingClientRect();
  d.row.style.transform = `translateY(${want - r.top}px)`;
});
function swap(a, b) { const t = items[a]; items[a] = items[b]; items[b] = t; }
window.addEventListener('pointerup', e => {
  if (moving) { moving = false; api.moveEnd(); return; }
  if (!rowDrag) return;
  const d = rowDrag; rowDrag = null;
  if (d.active) { commit('순서 바꾸기'); render(); return; }
  // 그냥 누름: 아이콘 = 바로 체크 / 글자 = 체크 (두 번 누르면 수정)
  if (d.onIcon) { toggle(d.i); return; }
  if (tapTimer && tapRow === d.i) { clearTimeout(tapTimer); tapTimer = null; startEdit(d.i); return; }
  clearTimeout(tapTimer); tapRow = d.i;
  tapTimer = setTimeout(() => { tapTimer = null; toggle(d.i); }, 230);
});
root.addEventListener('contextmenu', e => {
  e.preventDefault();
  const row = e.target.closest('.row');
  if (row) api.rowMenu(+row.dataset.i, items[+row.dataset.i]?.done);
  else api.menu();
});

api.on('row-action', (a, i) => {
  if (!items[i]) return;
  if (a === 'toggle') toggle(i);
  else if (a === 'edit') startEdit(i);
  else if (a === 'delete') { removeAt(i); api.focusWin(); }
  else if (a === 'up' && i > 0) moveRow(i, i - 1);
  else if (a === 'down' && i < items.length - 1) moveRow(i, i + 1);
});

// 실행 취소: Ctrl+Z / 다시 실행: Ctrl+Y · Ctrl+Shift+Z (Mac에서 돌릴 땐 ⌘). 한글 입력 중이어도 되게 글자 대신 키 자리(code)로 봄
// 입력칸에 글자가 있으면 그 칸 안의 글자 되돌리기(기본 동작)로 둠
window.addEventListener('keydown', e => {
  if (!(e.ctrlKey || e.metaKey) || e.altKey || e.isComposing) return;
  const z = e.code === 'KeyZ', y = e.code === 'KeyY';
  if (!z && !y) return;
  const t = document.activeElement;
  if (t && t.tagName === 'INPUT' && t.value) return;
  e.preventDefault();
  if (y || e.shiftKey) api.redo(); else api.undo();
});
// 추가 칸에 치는 중이면 다시 그리지 않음 (칸이 새로 만들어지면 조합 중인 한글이 날아감) — Enter 칠 때 같이 반영됨
api.on('items', list => { items = withIds(list); if (!rowDrag && editing < 0 && !(addFocused && newText)) render(); });
api.on('settings', s => { S = s; if (!rowDrag) render(); });

new ResizeObserver(() => {
  const r = root.getBoundingClientRect();
  api.resize(r.width, r.height);
}).observe(root);

api.init().then(({ items: list, settings }) => { S = settings; items = withIds(list); render(); });
