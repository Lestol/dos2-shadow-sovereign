// Shadow-styled icons: takes the vanilla icons our skills/statuses/items/books use, recolours each into the shadow
// palette (luminance gradient black -> violet -> pale lilac, darkened edges, violet rim) and packs them into one
// atlas of our own: Public/<mod>/Assets/Textures/Icons/SM_Icons.dds + Public/<mod>/GUI/SM_Icons.lsx (IconUVList).
//   require('./iconforge.js')(stageDir, modFolder, iconNames) -> { vanillaName: 'SMI_<vanillaName>' }   (build.js)
//   node tools/iconforge.js --preview shots/icons.png Icon_A Icon_B ...      (sheet: original | shadow style)
// Vanilla atlases (DXT5) and their UV lists are extracted once to C:/Users/Daniil/DOS2-ref/icons (not committed).
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const crypto = require('crypto');

const REF = 'C:/Users/Daniil/DOS2-ref/icons/Public/Shared';
const ATLASES = ['Icons_DOS2_Skills', 'Ability_Skill_Status_Icons', 'Icons_DOS2_Items', 'Items_Icons', 'Icons_DOS2_Books', 'Items_Books',
  'Generated_2bd9bdbe-22ae-4aa2-9c93-205880fc6564_Icons'];
const ICON = 64;
const ATLAS = 1024; // 16 x 16 icons

// ---------- DDS ----------
function decodeDXT5(buf) {
  const w = buf.readUInt32LE(16), h = buf.readUInt32LE(12);
  if (buf.toString('ascii', 84, 88) !== 'DXT5') throw new Error('not DXT5');
  const out = new Uint8Array(w * h * 4);
  let p = 128;
  const c565 = (c) => [((c >> 11) & 31) * 255 / 31, ((c >> 5) & 63) * 255 / 63, (c & 31) * 255 / 31];
  for (let by = 0; by < h; by += 4) {
    for (let bx = 0; bx < w; bx += 4) {
      const a0 = buf[p], a1 = buf[p + 1];
      const alphas = [a0, a1];
      if (a0 > a1) for (let i = 1; i < 7; i++) alphas.push(((7 - i) * a0 + i * a1) / 7);
      else { for (let i = 1; i < 5; i++) alphas.push(((5 - i) * a0 + i * a1) / 5); alphas.push(0, 255); }
      let abits = 0n;
      for (let i = 0; i < 6; i++) abits |= BigInt(buf[p + 2 + i]) << BigInt(8 * i);
      const c0 = buf.readUInt16LE(p + 8), c1 = buf.readUInt16LE(p + 10);
      const k0 = c565(c0), k1 = c565(c1);
      const cols = [k0, k1, k0.map((v, i) => (2 * v + k1[i]) / 3), k0.map((v, i) => (v + 2 * k1[i]) / 3)];
      const cbits = buf.readUInt32LE(p + 12);
      for (let i = 0; i < 16; i++) {
        const x = bx + (i & 3), y = by + (i >> 2);
        const o = (y * w + x) * 4;
        const c = cols[(cbits >> (2 * i)) & 3];
        out[o] = c[0]; out[o + 1] = c[1]; out[o + 2] = c[2];
        out[o + 3] = alphas[Number((abits >> BigInt(3 * i)) & 7n)];
      }
      p += 16;
    }
  }
  return { w, h, px: out };
}

// Uncompressed 32-bit BGRA DDS (the engine loads it like the vanilla DXT5 atlases).
function encodeDDS(w, h, rgba) {
  const head = Buffer.alloc(128);
  head.write('DDS ', 0, 'ascii');
  head.writeUInt32LE(124, 4);
  head.writeUInt32LE(0x1 | 0x2 | 0x4 | 0x8 | 0x1000, 8); // caps, height, width, pitch, pixelformat
  head.writeUInt32LE(h, 12); head.writeUInt32LE(w, 16); head.writeUInt32LE(w * 4, 20);
  head.writeUInt32LE(32, 76); head.writeUInt32LE(0x41, 80); head.writeUInt32LE(32, 88); // RGB | ALPHAPIXELS
  head.writeUInt32LE(0x00ff0000, 92); head.writeUInt32LE(0x0000ff00, 96); head.writeUInt32LE(0x000000ff, 100); head.writeUInt32LE(0xff000000, 104);
  head.writeUInt32LE(0x1000, 108); // texture
  const body = Buffer.alloc(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    body[i * 4] = rgba[i * 4 + 2]; body[i * 4 + 1] = rgba[i * 4 + 1]; body[i * 4 + 2] = rgba[i * 4]; body[i * 4 + 3] = rgba[i * 4 + 3];
  }
  return Buffer.concat([head, body]);
}

function encodePNG(w, h, rgba) {
  const crcTable = [];
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcTable[n] = c >>> 0; }
  const crc = (b) => { let c = 0xffffffff; for (const x of b) c = crcTable[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const c = Buffer.alloc(4); c.writeUInt32BE(crc(td));
    return Buffer.concat([len, td, c]);
  };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; Buffer.from(rgba.buffer, rgba.byteOffset + y * w * 4, w * 4).copy(raw, y * (w * 4 + 1) + 1); }
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

// Our own 8-bit RGBA PNGs (src/Icons, written by encodePNG or an editor): inflate + undo the row filters.
function decodePNG(buf) {
  let p = 8, w = 0, h = 0; const idat = [];
  while (p < buf.length) {
    const len = buf.readUInt32BE(p), type = buf.toString('ascii', p + 4, p + 8), data = buf.subarray(p + 8, p + 8 + len);
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); if (data[8] !== 8 || data[9] !== 6) throw new Error('PNG must be 8-bit RGBA'); }
    if (type === 'IDAT') idat.push(data);
    p += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)), out = new Uint8Array(w * h * 4), st = w * 4;
  for (let y = 0; y < h; y++) {
    const f = raw[y * (st + 1)];
    for (let x = 0; x < st; x++) {
      const v = raw[y * (st + 1) + 1 + x], a = x >= 4 ? out[y * st + x - 4] : 0, b = y ? out[(y - 1) * st + x] : 0, c = x >= 4 && y ? out[(y - 1) * st + x - 4] : 0;
      let pr = 0;
      if (f === 1) pr = a; else if (f === 2) pr = b; else if (f === 3) pr = (a + b) >> 1;
      else if (f === 4) { const q = a + b - c, pa = Math.abs(q - a), pb = Math.abs(q - b), pc = Math.abs(q - c); pr = pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      out[y * st + x] = (v + pr) & 255;
    }
  }
  return { w, h, rgba: out };
}

// ---------- vanilla icon index ----------
let index = null;
const textures = {};
function loadIndex() {
  if (index) return index;
  index = {};
  for (const a of ATLASES) {
    const lsx = path.join(REF, 'GUI', a + '.lsx');
    if (!fs.existsSync(lsx)) continue;
    const x = fs.readFileSync(lsx, 'utf8');
    for (const m of x.matchAll(/<node id="IconUV">([\s\S]*?)<\/node>/g)) {
      const g = (k) => (m[1].match(new RegExp(`id="${k}" value="([^"]+)"`)) || [])[1];
      const key = g('MapKey');
      if (key && !index[key]) index[key] = { atlas: a, u1: +g('U1'), v1: +g('V1'), u2: +g('U2'), v2: +g('V2') };
    }
  }
  return index;
}
function texture(a) {
  if (!textures[a]) textures[a] = decodeDXT5(fs.readFileSync(path.join(REF, 'Assets', 'Textures', 'Icons', a + '.dds')));
  return textures[a];
}
// 64x64 RGBA of a vanilla icon (nearest sampling of its UV rectangle).
function vanillaIcon(name) {
  const e = loadIndex()[name];
  if (!e) throw new Error('vanilla icon not found: ' + name);
  const t = texture(e.atlas);
  const out = new Uint8Array(ICON * ICON * 4);
  const x0 = e.u1 * t.w, y0 = e.v1 * t.h, sw = (e.u2 - e.u1) * t.w, sh = (e.v2 - e.v1) * t.h;
  for (let y = 0; y < ICON; y++) {
    for (let x = 0; x < ICON; x++) {
      const sx = Math.min(t.w - 1, Math.floor(x0 + (x + 0.5) * sw / ICON)), sy = Math.min(t.h - 1, Math.floor(y0 + (y + 0.5) * sh / ICON));
      const s = (sy * t.w + sx) * 4, o = (y * ICON + x) * 4;
      out[o] = t.px[s]; out[o + 1] = t.px[s + 1]; out[o + 2] = t.px[s + 2]; out[o + 3] = t.px[s + 3];
    }
  }
  return out;
}

// ---------- shadow style ----------
const STOPS = [[0, [10, 2, 20]], [0.45, [92, 40, 170]], [0.8, [176, 128, 255]], [1, [240, 226, 255]]];
function ramp(t) {
  for (let i = 1; i < STOPS.length; i++) {
    if (t <= STOPS[i][0]) {
      const [t0, c0] = STOPS[i - 1], [t1, c1] = STOPS[i];
      const k = (t - t0) / (t1 - t0);
      return c0.map((v, j) => v + (c1[j] - v) * k);
    }
  }
  return STOPS[STOPS.length - 1][1];
}
// soft (gear): more of the item's own colour, lighter edges, thin rim — items stay told apart by colour.
function stylize(src, soft = false) {
  const keep = soft ? 0.72 : 0.15, edgeDark = soft ? 0.3 : 0.55, rim = soft ? [0.45] : [0.7, 0.35];
  const out = new Uint8Array(src.length);
  for (let y = 0; y < ICON; y++) {
    for (let x = 0; x < ICON; x++) {
      const o = (y * ICON + x) * 4;
      const r = src[o], g = src[o + 1], b = src[o + 2];
      const lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255;
      const c = ramp(Math.min(1, Math.pow(lum, 0.85) * 1.08));
      // Keep a little of the original colour so the drawing stays readable.
      let rr = c[0] * (1 - keep) + r * keep, gg = c[1] * (1 - keep) + g * keep, bb = c[2] * (1 - keep) + b * keep;
      // Darker towards the edges.
      const dx = (x + 0.5) / ICON - 0.5, dy = (y + 0.5) / ICON - 0.5;
      const d = Math.sqrt(dx * dx + dy * dy) / 0.7071;
      const v = 1 - edgeDark * Math.max(0, Math.min(1, (d - 0.5) / 0.5)) ** 1.5;
      rr *= v; gg *= v; bb *= v;
      // Violet rim (2 px).
      const edge = Math.min(x, y, ICON - 1 - x, ICON - 1 - y);
      if (edge < rim.length) {
        const k = rim[edge];
        rr = rr * (1 - k) + 150 * k; gg = gg * (1 - k) + 70 * k; bb = bb * (1 - k) + 255 * k;
      }
      out[o] = Math.round(Math.min(255, rr)); out[o + 1] = Math.round(Math.min(255, gg)); out[o + 2] = Math.round(Math.min(255, bb));
      out[o + 3] = src[o + 3];
    }
  }
  return out;
}

const newName = (v, soft) => (soft ? 'SMIS_' : 'SMI_') + v;

// names: vanilla icons in the full shadow style; softNames: gear icons in the soft one; own: { atlasKey: 64x64 RGBA }
// painted icons (src/Icons) packed as they are. Returns { strong, soft } maps.
function forge(stage, modFolder, names, softNames = [], own = {}) {
  const list = [...new Set(names)].map((n) => [n, false]).concat([...new Set(softNames)].map((n) => [n, true]))
    .concat(Object.keys(own).map((k) => [k, 'own']));
  if (list.length > (ATLAS / ICON) ** 2) throw new Error('too many icons for one atlas: ' + list.length);
  const atlas = new Uint8Array(ATLAS * ATLAS * 4);
  const per = ATLAS / ICON;
  const uv = [];
  list.forEach(([name, soft], i) => {
    const img = soft === 'own' ? own[name] : stylize(vanillaIcon(name), soft);
    const ax = (i % per) * ICON, ay = Math.floor(i / per) * ICON;
    for (let y = 0; y < ICON; y++) Buffer.from(img.buffer, y * ICON * 4, ICON * 4).copy(Buffer.from(atlas.buffer), ((ay + y) * ATLAS + ax) * 4);
    // Half-texel inset, like the vanilla UVs.
    const e = 0.5 / ATLAS;
    uv.push({ key: soft === 'own' ? name : newName(name, soft), u1: ax / ATLAS + e, v1: ay / ATLAS + e, u2: (ax + ICON) / ATLAS - e, v2: (ay + ICON) / ATLAS - e });
  });
  const ddsRel = `Public/${modFolder}/Assets/Textures/Icons/SM_Icons.dds`;
  fs.mkdirSync(path.join(stage, path.dirname(ddsRel)), { recursive: true });
  fs.writeFileSync(path.join(stage, ddsRel), encodeDDS(ATLAS, ATLAS, atlas));
  const h = crypto.createHash('md5').update('SMIcons').digest('hex');
  const id = `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`;
  const nodes = uv.map((u) => `                <node id="IconUV">
                    <attribute id="MapKey" value="${u.key}" type="22" />
                    <attribute id="U1" value="${u.u1.toFixed(6)}" type="6" />
                    <attribute id="U2" value="${u.u2.toFixed(6)}" type="6" />
                    <attribute id="V1" value="${u.v1.toFixed(6)}" type="6" />
                    <attribute id="V2" value="${u.v2.toFixed(6)}" type="6" />
                </node>`).join('\n');
  const lsx = `<?xml version="1.0" encoding="UTF-8" ?>
<save>
    <header version="2" time="0" />
    <version major="3" minor="1" revision="2" build="7" />
    <region id="IconUVList">
        <node id="root">
            <children>
${nodes}
            </children>
        </node>
    </region>
    <region id="TextureAtlasInfo">
        <node id="root">
            <children>
                <node id="TextureAtlasIconSize">
                    <attribute id="Height" value="${ICON}" type="4" />
                    <attribute id="Width" value="${ICON}" type="4" />
                </node>
                <node id="TextureAtlasPath">
                    <attribute id="Path" value="${ddsRel}" type="29" />
                    <attribute id="UUID" value="${id}" type="22" />
                </node>
                <node id="TextureAtlasTextureSize">
                    <attribute id="Height" value="${ATLAS}" type="4" />
                    <attribute id="Width" value="${ATLAS}" type="4" />
                </node>
            </children>
        </node>
    </region>
</save>
`;
  fs.mkdirSync(path.join(stage, 'Public', modFolder, 'GUI'), { recursive: true });
  fs.writeFileSync(path.join(stage, 'Public', modFolder, 'GUI', 'SM_Icons.lsx'), lsx, 'utf8');
  // The atlas UUID names a TextureBank resource (like vanilla Content/UI/[PAK]_UI); without it the icons are white.
  const bank = `<?xml version="1.0" encoding="utf-8"?>
<save>
	<version major="3" minor="5" revision="0" build="9" lslib_meta="v1,bswap_guids" />
	<region id="TextureBank">
		<node id="TextureBank">
			<children>
				<node id="Resource">
					<attribute id="ID" type="22" value="${id}" />
					<attribute id="Localized" type="19" value="False" />
					<attribute id="Name" type="23" value="SM_Icons" />
					<attribute id="SRGB" type="19" value="True" />
					<attribute id="SourceFile" type="30" value="${ddsRel}" />
					<attribute id="Streaming" type="19" value="True" />
					<attribute id="Template" type="22" value="SM_Icons" />
					<attribute id="Type" type="4" value="0" />
				</node>
			</children>
		</node>
	</region>
</save>
`;
  const resDir = path.join(stage, 'Public', modFolder, 'Content', 'UI', '[PAK]_SM_Icons');
  fs.mkdirSync(resDir, { recursive: true });
  const tmp = path.join(stage, '_iconbank.lsx');
  fs.writeFileSync(tmp, bank, 'utf8');
  const { execFileSync } = require('child_process');
  execFileSync(path.resolve(__dirname, 'lslib', 'Packed', 'Tools', 'Divine.exe'),
    ['-g', 'dos2de', '-a', 'convert-resource', '-s', tmp, '-d', path.join(resDir, id + '.lsf')], { stdio: 'pipe' });
  fs.rmSync(tmp);
  const pick = (soft) => Object.fromEntries(list.filter((e) => e[1] === soft).map(([n]) => [n, newName(n, soft)]));
  return { strong: pick(false), soft: pick(true) };
}

module.exports = forge;
module.exports.vanillaIcon = vanillaIcon;
module.exports.stylize = stylize;
module.exports.index = loadIndex;
module.exports.encodeDDS = encodeDDS;
module.exports.encodePNG = encodePNG;
module.exports.decodePNG = decodePNG;

// Preview: original and styled side by side, 2x scale, one pair per row group.
if (require.main === module && process.argv[2] === '--preview') {
  const out = process.argv[3];
  const names = process.argv.slice(4);
  const cols = 8, S = 2, cell = ICON * S, pair = cell * 2 + 8;
  const rows = Math.ceil(names.length / cols);
  const W = cols * (pair + 16), H = rows * (cell + 16);
  const img = new Uint8Array(W * H * 4).fill(30);
  for (let i = 3; i < img.length; i += 4) img[i] = 255;
  names.forEach((n, i) => {
    const soft = n.startsWith('soft:'); if (soft) n = n.slice(5);
    const a = vanillaIcon(n), b = stylize(a, soft);
    const ox = (i % cols) * (pair + 16) + 8, oy = Math.floor(i / cols) * (cell + 16) + 8;
    [a, b].forEach((src, k) => {
      for (let y = 0; y < cell; y++) for (let x = 0; x < cell; x++) {
        const s = (Math.floor(y / S) * ICON + Math.floor(x / S)) * 4, o = ((oy + y) * W + ox + k * (cell + 8) + x) * 4;
        const al = src[s + 3] / 255;
        for (let c = 0; c < 3; c++) img[o + c] = Math.round(src[s + c] * al + img[o + c] * (1 - al));
      }
    });
  });
  fs.writeFileSync(out, encodePNG(W, H, img));
  console.log('preview', out, names.length);
}
