// Print vanilla stats entries: node statquery.js <regex on entry name> [max]
// Searches every Stats/Generated/Data/*.txt under C:/Users/Daniil/DOS2-ref (Shared, Origins, patches).
const fs = require('fs');
const path = require('path');
const root = 'C:/Users/Daniil/DOS2-ref';
const re = new RegExp(process.argv[2]);
const max = +(process.argv[3] || 10);
const files = [];
(function walk(d) {
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name);
    if (e.isDirectory()) walk(p);
    else if (/Stats[\\/]Generated[\\/]Data[\\/].*\.txt$/.test(p) && !/Odin/.test(p)) files.push(p);
  }
})(root);
let n = 0;
for (const f of files) {
  const blocks = fs.readFileSync(f, 'utf8').split(/\r?\n(?=new entry )/);
  for (const b of blocks) {
    const m = b.match(/^new entry "([^"]+)"/);
    if (m && re.test(m[1]) && n < max) {
      console.log(`# ${path.relative(root, f)}\n${b.trim()}\n`);
      n++;
    }
  }
}
