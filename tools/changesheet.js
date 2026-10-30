// Version history for the web pages: player-facing ru/en texts from tools/changelog.json, dates from CHANGELOG.md,
// the next release ("1.6.0, N of 5 changes ready") from tools/changelog.json "next" + CLAUDE_HANDOFF.md.
// node tools/changesheet.js [out.json|out.html]   (default: stdout; .html = page from tools/changesheet.html).
// Between releases: every task counted in the HANDOFF score adds one player item to next.items (ru + en, k, nothing
//   internal). The check fails while next.v differs from the HANDOFF version or next.items.length from the score.
// On a release: CHANGELOG.md gets "## [X.Y.Z]" = next.v -> the check fails until next.items move to the top of
//   versions as {"v": "X.Y.Z", "items": [...]} and next becomes {"v": <following version>, "items": []}.
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..');
const read = (f) => fs.readFileSync(path.join(ROOT, f), 'utf8');
const errs = [];

// CHANGELOG.md: "## [1.5.9] – 2026-10-29" or "## 0.3.0 – 2026-10-14"
const dates = {};
for (const m of read('CHANGELOG.md').matchAll(/^## \[?(\d+\.\d+\.\d+)\]? – (\d{4}-\d\d-\d\d)/gm)) dates[m[1]] = m[2];
const data = JSON.parse(read('tools/changelog.json'));
const KINDS = ['new', 'change', 'balance', 'fix'];
const versions = data.versions.map((v) => {
  if (!dates[v.v]) errs.push(`${v.v}: not in CHANGELOG.md`);
  if (!v.items || !v.items.length) errs.push(`${v.v}: no items`);
  for (const it of v.items || []) if (!KINDS.includes(it.k)) errs.push(`${v.v}: kind "${it.k}"`);
  return { v: v.v, date: dates[v.v] || '', items: v.items };
});
for (const v of Object.keys(dates)) if (!versions.some((x) => x.v === v) && v !== (data.next || {}).v) errs.push(`${v}: in CHANGELOG.md but not in tools/changelog.json`);
const order = versions.map((v) => v.v).join();
const sorted = versions.map((v) => v.v).sort((a, b) => b.localeCompare(a, 'en', { numeric: true })).join();
if (order !== sorted) errs.push('tools/changelog.json: versions are not newest first');

// next release from the handoff: "Следующий релиз – 1.6.0 ..., счёт 0 из 5"
const hm = read('CLAUDE_HANDOFF.md').match(/Следующий релиз – (\d+\.\d+\.\d+)[^\n]*?сч[её]т (\d+) из (\d+)/);
if (!hm) errs.push('CLAUDE_HANDOFF.md: no "Следующий релиз – X.Y.Z ... счёт N из M"');
const next = hm ? { v: hm[1], done: +hm[2], of: +hm[3] } : null;
if (next && versions[0] && next.v.localeCompare(versions[0].v, 'en', { numeric: true }) <= 0) errs.push(`next release ${next.v} is not newer than ${versions[0].v}`);
const nx = data.next || { v: '', items: [] };
if (!data.next) errs.push('tools/changelog.json: no "next": {"v": "X.Y.Z", "items": []}');
const nitems = nx.items || [];
for (const it of nitems) if (!KINDS.includes(it.k)) errs.push(`next ${nx.v}: kind "${it.k}"`);
if (dates[nx.v] && !versions.some((x) => x.v === nx.v)) errs.push(`${nx.v} is released (CHANGELOG.md): move next.items in tools/changelog.json to the top of versions as {"v": "${nx.v}", "items": [...]} and set next to {"v": <following version>, "items": []}`);
else if (next) {
  if (nx.v !== next.v) errs.push(`tools/changelog.json next.v "${nx.v}" != CLAUDE_HANDOFF.md next release ${next.v}: fix one of them`);
  if (nitems.length !== next.done) errs.push(`next ${next.v}: ${nitems.length} item(s) in tools/changelog.json next.items, but CLAUDE_HANDOFF.md score is ${next.done} of ${next.of}: add the player item to next.items (ru + en, k) or fix the score`);
}
if (next) { next.items = nitems; next.done = nitems.length; }
const out = { next, versions };

// checks: both languages, no em dash, no tags, no he/his/him about the Sovereign, nothing internal
const EM_DASH = String.fromCharCode(0x2014);
let n = 0;
for (const v of [...versions, { v: 'next ' + nx.v, items: nitems }]) for (const it of v.items) {
  n++;
  for (const l of ['ru', 'en']) {
    const t = it[l];
    if (!t) { errs.push(`${v.v}: no ${l} text`); continue; }
    if (t.includes(EM_DASH)) errs.push(`${v.v}: em dash (${l})`);
    if (/[<>]/.test(t)) errs.push(`${v.v}: tag (${l}): ${t.slice(0, 60)}`);
    if (/\bSM_|\.lua\b|\btests?\b|tests\/|tools\/|Monarch|Монарх/i.test(t)) errs.push(`${v.v}: internal detail (${l}): ${t.slice(0, 80)}`);
  }
  if (/\b(he|his|him)\b/i.test(it.en || '')) errs.push(`${v.v}: he/his/him in en: ${it.en}`);
}
const json = JSON.stringify(out, null, 1);
const outFile = process.argv[2];
if (outFile && /\.html$/i.test(outFile)) {
  const tpl = fs.readFileSync(path.join(__dirname, 'changesheet.html'), 'utf8');
  if (!tpl.includes('__DATA__')) errs.push('changesheet.html: no __DATA__');
  fs.writeFileSync(outFile, tpl.replace('__DATA__', () => JSON.stringify(out).replace(/<\//g, '<\\/')), 'utf8');
} else if (outFile) fs.writeFileSync(outFile, json, 'utf8'); else process.stdout.write(json + '\n');
console.error(`versions: ${versions.length}, items: ${n}, next: ${next ? `${next.v} (${next.done} of ${next.of})` : '?'}`);
if (errs.length) { console.error(errs.join('\n')); process.exit(1); }
