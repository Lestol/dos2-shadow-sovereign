// Free: turns the fal pictures of tools/icongen.js (downloads/icons/<key>_<1|2>.jpg) into 64 px game icons.
//   skills/statuses: central 90% crop, alpha = the rough-square mask of the vanilla icon they replace;
//   items: the flat background is flood-filled away from the edges, the object is fitted into the icon like vanilla.
// Writes src/Icons/<key>.png for the variant chosen in src/Icons/choice.json (default 1) and review sheets
// downloads/icons/sheet_<kind>_<n>.png (rows: key | variant 1 | variant 2, 2x).   node tools/iconcut.js
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { vanillaIcon, encodePNG, decodePNG } = require('./iconforge.js');
const { ALL, SKILLS } = require('./iconprompts.js');

const ROOT = path.resolve(__dirname, '..');
const IN = path.join(ROOT, 'downloads', 'icons');
const CACHE = path.join(IN, 'cache');
const OUT = path.join(ROOT, 'src', 'Icons');
const DATA = path.join(ROOT, 'src', 'Public', 'Stats', 'Generated', 'Data');
const SRC = 192;  // the jpg is first scaled to this, then cut
const ICON = 64;
const DEFAULT_MASK = 'Skill_Summoning_PlanarGateway';

// jpg -> SRC x SRC RGBA, through System.Drawing once (cached as raw BGRA).
function decodeAll(files) {
  fs.mkdirSync(CACHE, { recursive: true });
  const todo = files.filter((f) => !fs.existsSync(path.join(CACHE, path.basename(f) + '.raw')));
  if (todo.length) {
    const list = path.join(CACHE, '_todo.txt');
    fs.writeFileSync(list, todo.join('\n'));
    execFileSync('powershell', ['-NoProfile', '-Command',
      `Add-Type -AssemblyName System.Drawing; foreach ($f in Get-Content '${list}') { ` +
      `$s=[Drawing.Image]::FromFile($f); $b=New-Object Drawing.Bitmap ${SRC},${SRC},([Drawing.Imaging.PixelFormat]::Format32bppArgb); ` +
      `$g=[Drawing.Graphics]::FromImage($b); $g.InterpolationMode='HighQualityBicubic'; $g.DrawImage($s,0,0,${SRC},${SRC}); $g.Dispose(); $s.Dispose(); ` +
      `$d=$b.LockBits((New-Object Drawing.Rectangle 0,0,${SRC},${SRC}),'ReadOnly','Format32bppArgb'); ` +
      `$a=New-Object byte[] ($d.Stride*${SRC}); [Runtime.InteropServices.Marshal]::Copy($d.Scan0,$a,0,$a.Length); $b.UnlockBits($d); $b.Dispose(); ` +
      `[IO.File]::WriteAllBytes('${CACHE}\\' + [IO.Path]::GetFileName($f) + '.raw',$a) }`], { stdio: 'pipe' });
    fs.rmSync(list);
  }
}
function load(file) {
  const bgra = fs.readFileSync(path.join(CACHE, path.basename(file) + '.raw'));
  const px = new Float64Array(SRC * SRC * 4);
  for (let i = 0; i < bgra.length; i += 4) { px[i] = bgra[i + 2]; px[i + 1] = bgra[i + 1]; px[i + 2] = bgra[i]; px[i + 3] = 255; }
  return px;
}

// Box-filtered resample of the (x0,y0,w,h) area of a SRC-wide image into tw x th, premultiplied alpha.
function resample(px, x0, y0, w, h, tw, th) {
  const out = new Float64Array(tw * th * 4);
  for (let ty = 0; ty < th; ty++) for (let tx = 0; tx < tw; tx++) {
    const sx0 = x0 + tx * w / tw, sx1 = x0 + (tx + 1) * w / tw, sy0 = y0 + ty * h / th, sy1 = y0 + (ty + 1) * h / th;
    let r = 0, g = 0, b = 0, a = 0, n = 0;
    for (let sy = Math.floor(sy0); sy < Math.ceil(sy1); sy++) for (let sx = Math.floor(sx0); sx < Math.ceil(sx1); sx++) {
      if (sx < 0 || sy < 0 || sx >= SRC || sy >= SRC) { n++; continue; }
      const wgt = (Math.min(sx + 1, sx1) - Math.max(sx, sx0)) * (Math.min(sy + 1, sy1) - Math.max(sy, sy0));
      const o = (sy * SRC + sx) * 4, al = px[o + 3] / 255 * wgt;
      r += px[o] * al; g += px[o + 1] * al; b += px[o + 2] * al; a += al; n += wgt;
    }
    const o = (ty * tw + tx) * 4;
    if (a > 0) { out[o] = r / a; out[o + 1] = g / a; out[o + 2] = b / a; }
    out[o + 3] = n > 0 ? 255 * a / n : 0;
  }
  return out;
}
const toBytes = (f) => Uint8Array.from(f, (v) => Math.max(0, Math.min(255, Math.round(v))));

const masks = {};
function skillIcon(px, maskName) {
  const c = SRC * 0.05;
  const out = resample(px, c, c, SRC - 2 * c, SRC - 2 * c, ICON, ICON);
  const m = masks[maskName] || (masks[maskName] = vanillaIcon(maskName));
  for (let i = 0; i < ICON * ICON; i++) out[i * 4 + 3] = m[i * 4 + 3];
  return toBytes(out);
}

function itemIcon(px) {
  // Background colour: median of the border pixels.
  const border = [];
  for (let i = 0; i < SRC; i++) for (const [x, y] of [[i, 0], [i, SRC - 1], [0, i], [SRC - 1, i]]) border.push((y * SRC + x) * 4);
  const bg = [0, 1, 2].map((c) => border.map((o) => px[o + c]).sort((a, b) => a - b)[border.length >> 1]);
  const T = 46, SOFT = 80;
  const dist = new Float64Array(SRC * SRC);
  const greenBg = bg[1] > Math.max(bg[0], bg[2]) + 6;
  // Distance to the background: by how green the pixel is when the background is green, else to its median colour (flux paints the "flat green" as a
  // gradient with a vignette, the median alone misses its lighter parts; our objects have no green).
  for (let i = 0; i < SRC * SRC; i++) {
    const r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2];
    dist[i] = greenBg ? T + (4 - (g - Math.max(r, b))) * 6 : Math.hypot(r - bg[0], g - bg[1], b - bg[2]);
  }
  // Flood fill from the edges through background-like pixels (inner holes of the same colour stay: they are rare).

  const isBg = new Uint8Array(SRC * SRC);
  const stack = [];
  for (const o of border) { const i = o / 4; if (dist[i] < T && !isBg[i]) { isBg[i] = 1; stack.push(i); } }
  while (stack.length) {
    const i = stack.pop(), x = i % SRC, y = (i / SRC) | 0;
    for (const [nx, ny] of [[x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]]) {
      if (nx < 0 || ny < 0 || nx >= SRC || ny >= SRC) continue;
      const j = ny * SRC + nx;
      if (!isBg[j] && dist[j] < T) { isBg[j] = 1; stack.push(j); }
    }
  }
  // Green/teal left inside the object's outline (a darker green "shadow" under it, cut off from the edges) – our objects
  // have no green, so any clearly green pixel is background too (green blobs on the 1.5.5 quill, sword, pages).
  for (let i = 0; i < SRC * SRC; i++) {  // always: the border median may read dark (vignette), not green
    const r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2];
    if (g > r + 18 && g > b - 8) isBg[i] = 1;
  }
  let minX = SRC, minY = SRC, maxX = -1, maxY = -1;
  for (let i = 0; i < SRC * SRC; i++) {
    const x = i % SRC, y = (i / SRC) | 0;
    let a = 255;
    if (isBg[i]) a = 0;
    else {
      // Soft edge for pixels touching the background, plus a little despill toward the object's colours.
      const nearBg = (x > 0 && isBg[i - 1]) || (x < SRC - 1 && isBg[i + 1]) || (y > 0 && isBg[i - SRC]) || (y < SRC - 1 && isBg[i + SRC]);
      if (nearBg) {
        a = Math.max(0, Math.min(255, 255 * (dist[i] - T) / (SOFT - T)));
        for (let c = 0; c < 3; c++) px[i * 4 + c] = Math.min(px[i * 4 + c], Math.max(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]) * 0.85 + 20);
      }
    }
    px[i * 4 + 3] = a;
  }
  // Keep only the biggest opaque piece: stray specks of background left near the edges would widen the box and push
  // the object off centre in the slot.
  const comp = new Int32Array(SRC * SRC).fill(-1);
  let best = -1, bestSize = 0;
  for (let s = 0, id = 0; s < SRC * SRC; s++) {
    if (comp[s] >= 0 || px[s * 4 + 3] <= 40) continue;
    let size = 0; const st = [s]; comp[s] = id;
    while (st.length) {
      const i = st.pop(), x = i % SRC, y = (i / SRC) | 0; size++;
      for (const [nx, ny] of [[x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]]) {
        if (nx < 0 || ny < 0 || nx >= SRC || ny >= SRC) continue;
        const j = ny * SRC + nx;
        if (comp[j] < 0 && px[j * 4 + 3] > 40) { comp[j] = id; st.push(j); }
      }
    }
    if (size > bestSize) { bestSize = size; best = id; }
    id++;
  }
  if (best < 0) return null;
  for (let i = 0; i < SRC * SRC; i++) {
    if (comp[i] !== best) { if (comp[i] >= 0) px[i * 4 + 3] = 0; continue; }
    const x = i % SRC, y = (i / SRC) | 0;
    minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y);
  }
  // Fit the object into 58 px, centred in the 64 px icon.
  const w = maxX - minX + 1, h = maxY - minY + 1, s = 58 / Math.max(w, h);
  const tw = Math.max(1, Math.round(w * s)), th = Math.max(1, Math.round(h * s));
  const obj = resample(px, minX, minY, w, h, tw, th);
  const out = new Float64Array(ICON * ICON * 4);
  const ox = (ICON - tw) >> 1, oy = (ICON - th) >> 1;
  for (let y = 0; y < th; y++) for (let x = 0; x < tw; x++) for (let c = 0; c < 4; c++) out[((oy + y) * ICON + ox + x) * 4 + c] = obj[(y * tw + x) * 4 + c];
  return toBytes(out);
}

// Which vanilla icon each skill replaces (its rough square becomes our mask).
function skillMasks() {
  const m = {};
  for (const f of fs.readdirSync(DATA).filter((n) => /^Skill_/.test(n))) {
    for (const b of fs.readFileSync(path.join(DATA, f), 'utf8').split('new entry ').slice(1)) {
      const name = b.split('\n')[0].replace(/"/g, '').trim(), icon = (b.match(/data "Icon" "([^"]+)"/) || [])[1];
      if (icon) m[name] = icon;
    }
  }
  return m;
}

function make(key, variant, maskOf) {
  const file = path.join(IN, `${key}_${variant}.jpg`);
  if (!fs.existsSync(file)) return null;
  const px = load(file);
  return ALL[key].kind !== 'skill' ? itemIcon(px) : skillIcon(px, maskOf[key] || DEFAULT_MASK);
}

function sheet(rows, file) {
  const S = 2, cell = ICON * S, W = 3 * (cell + 12) + 12, H = rows.length * (cell + 12) + 12;
  const img = new Uint8Array(W * H * 4);
  for (let i = 0; i < W * H; i++) img.set([46, 42, 50, 255], i * 4);
  rows.forEach(([key, icons], r) => {
    icons.forEach((src, k) => {
      if (!src) return;
      const ox = 12 + (k + 1) * (cell + 12), oy = 12 + r * (cell + 12);
      for (let y = 0; y < cell; y++) for (let x = 0; x < cell; x++) {
        const s = (Math.floor(y / S) * ICON + Math.floor(x / S)) * 4, o = ((oy + y) * W + ox + x) * 4, al = src[s + 3] / 255;
        for (let c = 0; c < 3; c++) img[o + c] = Math.round(src[s + c] * al + img[o + c] * (1 - al));
      }
    });
    // Row number in the first column as a bar code-ish tally (sheets are read next to the printed key list).
    const oy = 12 + r * (cell + 12);
    for (let y = 0; y < 8; y++) for (let x = 0; x < (r + 1) * 6 && x < cell; x++) img.set([200, 170, 255, 255], ((oy + y + ((x / cell) | 0) * 10) * W + 12 + x % cell) * 4);
  });
  fs.writeFileSync(file, encodePNG(W, H, img));
}

// Items wait for their own 3D models (user, 2026-10-15): pass --items to cut them anyway.
const keys = Object.keys(ALL).filter((k) => fs.existsSync(path.join(IN, `${k}_1.jpg`)) && (ALL[k].kind !== 'item' || process.argv.includes('--items')));
decodeAll(keys.flatMap((k) => [1, 2].map((v) => path.join(IN, `${k}_${v}.jpg`)).filter((f) => fs.existsSync(f))));
const maskOf = skillMasks();
const choiceFile = path.join(OUT, 'choice.json');
const choice = fs.existsSync(choiceFile) ? JSON.parse(fs.readFileSync(choiceFile, 'utf8')) : {};
fs.mkdirSync(OUT, { recursive: true });
const byKind = {};
for (const k of keys) {
  const icons = [make(k, 1, maskOf), make(k, 2, maskOf)];
  const pick = icons[(choice[k] || 1) - 1] || icons[0];
  if (pick) fs.writeFileSync(path.join(OUT, k + '.png'), encodePNG(ICON, ICON, pick));
  (byKind[ALL[k].kind] = byKind[ALL[k].kind] || []).push([k, icons]);
}
// Skillbooks: each player skill's finished icon painted into the empty frame on the tome's cover (book_base, variant
// from choice.json), then cut out like an item -> book_<skill>.png.
const COVER = { x: 0.358, y: 0.341, size: 0.293 };  // frame of book_base_1 as a fraction of the picture
const bookFile = path.join(IN, `book_base_${choice.book_base || 1}.jpg`);
if (fs.existsSync(bookFile)) {
  const books = [];
  for (const skill of Object.keys(SKILLS)) {
    const iconFile = path.join(OUT, skill + '.png');
    if (!fs.existsSync(iconFile)) continue;
    const icon = decodePNG(fs.readFileSync(iconFile)).rgba;
    const px = load(bookFile);
    const n = Math.round(COVER.size * SRC), x0 = Math.round(COVER.x * SRC), y0 = Math.round(COVER.y * SRC);
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
      // Bilinear sample of the 64 px icon.
      const fx = Math.min(ICON - 1.001, Math.max(0, (x + 0.5) * ICON / n - 0.5)), fy = Math.min(ICON - 1.001, Math.max(0, (y + 0.5) * ICON / n - 0.5));
      const ix = Math.floor(fx), iy = Math.floor(fy), ax = fx - ix, ay = fy - iy;
      const at = (xx, yy, c) => icon[(yy * ICON + xx) * 4 + c];
      const s = (c) => at(ix, iy, c) * (1 - ax) * (1 - ay) + at(ix + 1, iy, c) * ax * (1 - ay) + at(ix, iy + 1, c) * (1 - ax) * ay + at(ix + 1, iy + 1, c) * ax * ay;
      const al = s(3) / 255, o = ((y0 + y) * SRC + x0 + x) * 4;
      for (let c = 0; c < 3; c++) px[o + c] = s(c) * al + px[o + c] * (1 - al);
    }
    const out = itemIcon(px);
    fs.writeFileSync(path.join(OUT, `book_${skill}.png`), encodePNG(ICON, ICON, out));
    books.push([skill, [out, null]]);
  }
  for (let i = 0; i < books.length; i += 15) sheet(books.slice(i, i + 15), path.join(IN, `sheet_books_${i / 15 + 1}.png`));
  console.log(`books: ${books.length}`);
}
for (const [kind, rows] of Object.entries(byKind)) {
  for (let i = 0; i < rows.length; i += 15) {
    const n = i / 15 + 1, part = rows.slice(i, i + 15);
    sheet(part, path.join(IN, `sheet_${kind}_${n}.png`));
    console.log(`sheet_${kind}_${n}.png: ` + part.map(([k], j) => `${j + 1}=${k}`).join(' '));
  }
}
console.log(`icons: ${keys.length} -> src/Icons`);
