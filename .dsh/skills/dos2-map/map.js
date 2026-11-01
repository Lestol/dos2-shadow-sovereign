// Code map of the mod in one call: where a function, Osiris listener, stats entry, status, item, string or tool lives.
//   node .claude/skills/dos2-map/map.js <word> [word...]   matches are case-insensitive, any word
//   node .claude/skills/dos2-map/map.js --list lua|stats|tools|listeners|tests|modlog
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..', '..', '..');
const rel = (f) => path.relative(ROOT, f).replace(/\\/g, '/');
const walk = (d) => fs.existsSync(d) ? fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]) : [];

const rows = []; // [kind, name, file:line, hint]
const add = (kind, name, file, line, hint = '') => rows.push([kind, name, `${rel(file)}:${line}`, hint]);

for (const f of walk(path.join(ROOT, 'src', 'Lua')).filter((f) => f.endsWith('.lua'))) {
  fs.readFileSync(f, 'utf8').split('\n').forEach((l, i) => {
    let m;
    if ((m = l.match(/^\s*(?:local\s+)?function\s+([\w.:]+)\s*\(([^)]*)\)/))) add('lua', m[1], f, i + 1, `(${m[2]})`);
    else if ((m = l.match(/^\s*(?:local\s+)?([\w.]+)\s*=\s*function\s*\(([^)]*)\)/))) add('lua', m[1], f, i + 1, `(${m[2]})`);
    if ((m = l.match(/RegisterOsirisListener\("(\w+)",\s*(\d+),\s*"(\w+)"/))) add('listener', m[1], f, i + 1, `${m[2]} ${m[3]}`);
    if ((m = l.match(/Ext\.RegisterListener\("(\w+)"/))) add('listener', m[1], f, i + 1, 'Ext');
    if ((m = l.match(/T\.Add\("([\w ]+)"/))) add('test', m[1], f, i + 1, 'sh tools/intest.sh ' + m[1]);
    // Uses of statuses/skills by name in Lua ("SM_SHATTERED", "Target_SM_Arise"...).
    const re = /"((?:SM|SMT|SMSET|Target_SMS?|Shout_SMS?|Rush_SMS?)_\w+)"/g; const seen = new Set();
    while ((m = re.exec(l))) if (!seen.has(m[1])) { seen.add(m[1]); add('use', m[1], f, i + 1, l.trim().slice(0, 70)); }
  });
}
for (const f of walk(path.join(ROOT, 'src', 'Public')).filter((f) => f.endsWith('.txt'))) {
  fs.readFileSync(f, 'utf8').split('\n').forEach((l, i) => {
    const m = l.match(/^new entry "([^"]+)"/); if (m) add('stats', m[1], f, i + 1, path.basename(f, '.txt'));
  });
}
// Generated stats come from scripts: index their keys so "SM_SHATTERED" or "WPN_SM_DuskBlade" points at the source.
for (const g of ['genstatus.js', 'gengear.js', 'build.js', 'iconprompts.js']) {
  const f = path.join(ROOT, 'tools', g); if (!fs.existsSync(f)) continue;
  fs.readFileSync(f, 'utf8').split('\n').forEach((l, i) => {
    const re = /['"]((?:SM|SMT|SMSET|SMS|WPN_SM|ARM_SM|Target_SM|Shout_SM|Rush_SM|Target_SMS|Shout_SMS|Rush_SMS)_?\w+)['"]/g; let m;
    const seen = new Set();
    while ((m = re.exec(l))) if (!seen.has(m[1])) { seen.add(m[1]); add('gen', m[1], f, i + 1, g); }
  });
}
const en = path.join(ROOT, 'src', 'i18n', 'en.json');
if (fs.existsSync(en)) fs.readFileSync(en, 'utf8').split('\n').forEach((l, i) => {
  const m = l.match(/^\s*"([^"]+)":\s*"(.{0,70})/); if (m) add('en', m[1], en, i + 1, m[2]);
});
for (const f of walk(path.join(ROOT, 'tools')).filter((f) => /\.(js|sh|ps1)$/.test(f) && !f.includes('lslib') && !f.includes('se-updater'))) {
  const first = fs.readFileSync(f, 'utf8').split('\n').slice(0, 4).map((l) => l.replace(/^(#!.*|\s*(\/\/|#)\s?)/, '')).join(' ').trim();
  add('tool', path.basename(f), f, 1, first.slice(0, 110));
}
const ml = path.join(ROOT, 'MODLOG.md');
if (fs.existsSync(ml)) fs.readFileSync(ml, 'utf8').split('\n').forEach((l, i) => { if (/^##+ /.test(l)) add('modlog', l.replace(/^#+ /, ''), ml, i + 1); });

const args = process.argv.slice(2);
if (!args.length) { console.log('usage: map.js <word...> | --list lua|stats|gen|tools|listeners|tests|modlog|en'); process.exit(0); }
let out;
if (args[0] === '--list') {
  const k = { tools: 'tool', listeners: 'listener', tests: 'test' }[args[1]] || args[1];
  out = rows.filter((r) => r[0] === k);
} else {
  const words = args.map((a) => a.toLowerCase());
  out = rows.filter((r) => words.some((w) => (r[1] + ' ' + r[3]).toLowerCase().includes(w)));
}
for (const r of out.slice(0, 60)) console.log(`${r[0].padEnd(8)} ${r[2].padEnd(42)} ${r[1]} ${r[3]}`.trimEnd());
if (out.length > 60) console.log(`… ${out.length - 60} more – narrow the word`);
if (!out.length) console.log('nothing – try another word, or grep src/ tools/');
