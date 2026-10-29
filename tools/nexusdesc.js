// Fills the media placeholders of the Nexus description: nexus/description_media.bbcode has {{b_features}},
// {{gif_bind}}, ... (the names of the files in downloads/nexus/description without the extension); nexus/media_urls.json
// maps each name to its URL (filled in by hand after the upload to the mod's Images on Nexus).
//   node tools/nexusdesc.js [in.bbcode] [urls.json] [out.bbcode]
// Writes nexus/description_media_filled.bbcode. A placeholder without a URL: a warning, and its line is left out (an
// [img] with an empty address would show a broken picture). Exit code 1 if the input files are missing.
'use strict';
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const IN = process.argv[2] || path.join(ROOT, 'nexus', 'description_media.bbcode');
const URLS = process.argv[3] || path.join(ROOT, 'nexus', 'media_urls.json');
const OUT = process.argv[4] || path.join(ROOT, 'nexus', 'description_media_filled.bbcode');

for (const f of [IN, URLS]) {
  if (!fs.existsSync(f)) { console.error('missing ' + path.relative(ROOT, f)); process.exit(1); }
}
const text = fs.readFileSync(IN, 'utf8');
const urls = JSON.parse(fs.readFileSync(URLS, 'utf8'));

const PH = /\{\{\s*([A-Za-z0-9_]+)\s*\}\}/g;
const used = new Set();
const warned = new Set();
const out = [];
let dropped = 0;
text.split(/\r?\n/).forEach((line, i) => {
  let missing = null;
  const filled = line.replace(PH, (m, name) => {
    used.add(name);
    const url = typeof urls[name] === 'string' ? urls[name].trim() : '';
    if (!url) { missing = missing || name; return m; }
    return url;
  });
  if (missing) {
    if (!warned.has(missing)) {
      warned.add(missing);
      console.warn(`warning: no URL for {{${missing}}}` + (missing in urls ? '' : ' (not in media_urls.json)'));
    }
    if (/\[img/i.test(line) || line.trim() === `{{${missing}}}`) { dropped++; return; }  // the picture's line goes
    out.push(filled.replace(PH, ''));  // a placeholder inside other text: just the address goes
    return;
  }
  out.push(filled);
});
fs.writeFileSync(OUT, out.join('\n'), 'utf8');
const unused = Object.keys(urls).filter((k) => urls[k] && !used.has(k));
if (unused.length) console.warn('note: URLs not used in the text: ' + unused.join(', '));
console.log(`${path.relative(ROOT, OUT)}: ${used.size - warned.size} of ${used.size} media filled, ${dropped} line(s) left out`);
