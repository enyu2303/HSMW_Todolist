// 앱·트레이 아이콘 (체크리스트 모양) — 외부 파일 없이 PNG를 직접 그림
const zlib = require('zlib');

function crc32(buf) {
  let crc = 0xffffffff;
  for (let n = 0; n < buf.length; n++) {
    let c = (crc ^ buf[n]) & 0xff;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function encode(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0)),
  ]);
}

function inRR(x, y, x0, y0, x1, y1, r) {
  if (x < x0 || x > x1 || y < y0 || y > y1) return false;
  const cx = Math.min(Math.max(x, x0 + r), x1 - r), cy = Math.min(Math.max(y, y0 + r), y1 - r);
  return Math.hypot(x - cx, y - cy) <= r;
}
function nearSeg(x, y, ax, ay, bx, by, t) {
  const dx = bx - ax, dy = by - ay;
  const u = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)));
  return Math.hypot(x - (ax + u * dx), y - (ay + u * dy)) <= t;
}
// 32칸 기준 좌표
function shape(x, y) {
  if (!inRR(x, y, 1, 1, 31, 31, 6.5)) return null;
  if (nearSeg(x, y, 6, 11, 9.2, 14.2, 1.5) || nearSeg(x, y, 9.2, 14.2, 14.5, 7.5, 1.5)) return [72, 214, 43];
  if (inRR(x, y, 17, 9, 26.5, 11.8, 1.3) || inRR(x, y, 17, 20.6, 26.5, 23.4, 1.3)) return [236, 236, 236];
  if (Math.abs(Math.hypot(x - 10, y - 22) - 3.4) < 0.95) return [236, 236, 236];
  return [40, 40, 40];
}

function makeIcon(size) {
  const px = Buffer.alloc(size * size * 4);
  const S = 4, k = 32 / size;
  for (let py = 0; py < size; py++) for (let qx = 0; qx < size; qx++) {
    let r = 0, g = 0, b = 0, n = 0;
    for (let sy = 0; sy < S; sy++) for (let sx = 0; sx < S; sx++) {
      const c = shape((qx + (sx + 0.5) / S) * k, (py + (sy + 0.5) / S) * k);
      if (c) { r += c[0]; g += c[1]; b += c[2]; n++; }
    }
    const o = (py * size + qx) * 4;
    if (n) { px[o] = r / n; px[o + 1] = g / n; px[o + 2] = b / n; px[o + 3] = Math.round(255 * n / (S * S)); }
  }
  return encode(size, size, px);
}

module.exports = { makeIcon };

// node icon.js → build/icon.png (설치 파일용)
// 상위 폴더에 icon.png(Mac판과 같은 그림, 256px 이상)가 있으면 그걸 복사하고, 없으면 체크리스트 모양을 256px로 그림
if (require.main === module) {
  const fs = require('fs'), path = require('path');
  fs.mkdirSync(path.join(__dirname, 'build'), { recursive: true });
  const shared = path.join(__dirname, '..', 'icon.png');
  const out = path.join(__dirname, 'build', 'icon.png');
  if (fs.existsSync(shared)) fs.copyFileSync(shared, out);
  else fs.writeFileSync(out, makeIcon(256));
  console.log('build/icon.png' + (fs.existsSync(shared) ? ' (../icon.png 사용)' : ''));
}
