// List vanilla statuses that apply a material overlay: node matquery.js
const fs = require('fs');
const path = require('path');
const out = new Map();
(function walk(d) {
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name);
    if (e.isDirectory()) walk(p);
    else if (/Status_.*\.txt$/.test(e.name) && !/Odin/.test(p)) {
      for (const b of fs.readFileSync(p, 'utf8').split(/\r?\n(?=new entry )/)) {
        const m = b.match(/data "Material" "([^"]+)"/);
        if (!m) continue;
        const get = (k) => (b.match(new RegExp(`data "${k}" "([^"]+)"`)) || [])[1] || '';
        out.set(b.match(/new entry "([^"]+)"/)[1], [m[1], get('MaterialType'), get('StatusType'), get('DisplayNameRef')].join(' | '));
      }
    }
  }
})('C:/Users/Daniil/DOS2-ref');
for (const [k, v] of out) console.log(`${k} : ${v}`);
