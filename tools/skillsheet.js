// Skill sheet for the web reference: every Sovereign skill (order of the Skills section of the Nexus
// description) as JSON with ru/en names, final descriptions, costs and the painted 64x64 icon as a data URL.
// node tools/skillsheet.js [out.json|out.html]   (default: stdout; .html = page from tools/skillsheet.html, published as the
// Artifact https://claude.ai/artifact/KjvnjBTTKy5PQedKsZ9r9A linked from the Nexus description). Reads only sources: stats, en.json, BOOK_LIST, src/Icons.
// [1] (Damage) is filled with the expected damage at the level the book opens (vanilla AverageLevelDamge formula).
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..');
const DATA = path.join(ROOT, 'src', 'Public', 'Stats', 'Generated', 'Data');
const REF = 'C:/Users/Daniil/DOS2-ref';

const ORDER = {
  sovereign: ['Target_SM_Arise', 'Shout_SM_ShadowArmy', 'Shout_SM_Recall', 'Shout_SM_Dismiss', 'Target_SM_ShadowExchange',
    'Shout_SM_Command', 'Target_SM_Sacrifice', 'Shout_SM_DarkRestoration', 'Shout_SM_MonarchDomain', 'Shout_SM_Awakening',
    'Shout_SM_Order', 'Shout_SM_ArmyMenu'],
  crusher: ['Target_SM_CrushingGrip', 'Target_SM_RulersAuthority', 'Target_SM_Repulse', 'Rush_SM_ShadowRush', 'Target_SM_ShadowClaws',
    'Target_SM_ArmorBreak', 'Shout_SM_ShadowBurst', 'Shout_SM_KillingIntent', 'Target_SM_Execute', 'Target_SM_ShadowCollapse'],
  darklord: ['Target_SM_MarkOfMonarch', 'Shout_SM_Stealth', 'Shout_SM_ShadowArmor', 'Shout_SM_Devotion', 'Shout_SM_DarkVeil', 'Shout_SM_Eclipse'],
  utility: ['Shout_SM_CallMerchant'],
};
const ULTIMATE = new Set(['Shout_SM_Awakening', 'Target_SM_ShadowCollapse', 'Shout_SM_Eclipse']);

// stats entries: ours + vanilla parents for `using`
const parse = (file, out) => {
  if (!fs.existsSync(file)) return out;
  for (const b of fs.readFileSync(file, 'utf8').split(/\r?\n(?=new entry )/)) {
    const name = (b.match(/^new entry "([^"]+)"/) || [])[1];
    if (!name) continue;
    const e = { using: (b.match(/^using "([^"]+)"/m) || [])[1], f: {} };
    for (const m of b.matchAll(/^data "([^"]+)" "((?:[^"\n]|"(?!\s*$))*)"\s*$/gm)) e.f[m[1]] = m[2];
    out[name] = e;
  }
  return out;
};
const own = {};
for (const f of fs.readdirSync(DATA).filter((n) => /^Skill_/.test(n))) parse(path.join(DATA, f), own);
const vanilla = {};
for (const dir of ['Shared/Public/Shared', 'Origins/Public/DivinityOrigins_1301db3d-1f54-4e98-9be5-5094030916e4'])
  for (const t of ['Rush', 'Shout', 'Target']) parse(path.join(REF, dir, 'Stats/Generated/Data/Skill_' + t + '.txt'), vanilla);
const field = (name, k) => {
  for (let e = own[name] || vanilla[name], n = 0; e && n < 10; e = own[e.using] || vanilla[e.using], n++) if (k in e.f) return e.f[k];
  return undefined;
};

// BOOK_LIST from build.js (book tier -> level via gengear TIER_LEVEL)
const build = fs.readFileSync(path.join(__dirname, 'build.js'), 'utf8');
const BOOK_TIER = {};
for (const m of build.match(/const BOOK_LIST = \[([\s\S]*?)\n\];/)[1].matchAll(/\['([^']+)', '[^']*', '[^']*', (\d)\]/g)) BOOK_TIER[m[1]] = +m[2];
const TIER_LEVEL = { 1: 1, 2: 4, 3: 9, 4: 13 };  // tools/gengear.js
const GIVEN_WITH = { Shout_SM_Order: 'Target_SM_Arise', Shout_SM_ArmyMenu: 'Target_SM_Arise' };  // Shadows.lua UTILITY, no book

const en = JSON.parse(fs.readFileSync(path.join(ROOT, 'src', 'i18n', 'en.json'), 'utf8'));

// vanilla expected damage (ExtraData of Shared Data.txt; the SE Game.Math formula)
const X = {};
for (const m of fs.readFileSync(path.join(REF, 'Shared/Public/Shared/Stats/Generated/Data/Data.txt'), 'utf8').matchAll(/key "([^"]+)","([^"]+)"/g)) X[m[1]] = +m[2];
const vitality = (lv) => {
  let g = X.VitalityExponentialGrowth ** (lv - 1);
  for (const k of ['First', 'Second', 'Third', 'Fourth']) if (lv >= X[k + 'VitalityLeapLevel']) g = g * X[k + 'VitalityLeapGrowth'] / X.VitalityExponentialGrowth;
  return Math.round((lv * X.VitalityLinearGrowth + X.VitalityStartingAmount * g) / 5) * 5;
};
const avgDamage = (lv) => vitality(lv) / ((lv - 1) * X.VitalityToDamageRatioGrowth + X.VitalityToDamageRatio)
  * (lv * X.ExpectedDamageBoostFromAttributePerLevel + 1) * (lv * X.ExpectedDamageBoostFromSkillAbilityPerLevel + 1);
const DMG = { Physical: ['физического урона', 'physical damage'], Shadow: ['урона тенью', 'shadow damage'] };
const damageText = (id, lv, lang) => {
  const base = avgDamage(lv) * (+field(id, 'Damage Multiplier') || 100) / 100;
  const half = base * (+field(id, 'Damage Range') || 0) / 200;
  const lo = Math.max(1, Math.round(base - half)), hi = Math.max(1, Math.round(base + half));
  const type = DMG[field(id, 'DamageType')] || DMG.Physical;
  return `${lo === hi ? lo : lo + '–' + hi} ${type[lang]}`;
};

const clean = (s) => s.replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]+>/g, '').replace(/[ \t]+\n/g, '\n').trim();
const icon = (id) => {
  const p = path.join(ROOT, 'src', 'Icons', id + '.png');
  return fs.existsSync(p) ? 'data:image/png;base64,' + fs.readFileSync(p).toString('base64') : null;
};
const cooldown = (cd) => (cd === undefined ? null : +cd < 0 ? 'once per combat' : +cd);

const out = [];
for (const [branch, ids] of Object.entries(ORDER)) for (const id of ids) {
  if (!own[id]) throw new Error('no stats entry ' + id);
  const tier = BOOK_TIER[id] || BOOK_TIER[GIVEN_WITH[id]];
  const level = TIER_LEVEL[tier] || null;
  const text = (lang) => {
    const ru = lang === 0;
    let d = ru ? field(id, 'DescriptionRef') : en[id + '_Description'];
    let s = ru ? field(id, 'StatsDescriptionRef') : en[id + '_StatsDescription'];
    if (d && /\[1\]/.test(d)) {
      const params = (field(id, 'StatsDescriptionParams') || '').split(';');
      d = d.replace(/\[(\d)\]/g, (m, n) => (params[n - 1] === 'Damage' ? damageText(id, level || 1, lang) : m));
    }
    return clean([d, s].filter(Boolean).join('\n\n'));
  };
  const num = (k) => { const v = field(id, k); return v === undefined || v === '' ? null : +v; };
  out.push({
    id, branch, ultimate: ULTIMATE.has(id),
    name: { ru: field(id, 'DisplayNameRef'), en: en[id + '_DisplayName'] },
    desc: { ru: text(0), en: text(1) },
    ap: num('ActionPoints'), sp: num('Magic Cost') || 0, cooldown: cooldown(field(id, 'Cooldown')),
    memory: num('Memory Cost'), range: num('TargetRadius'), area: num('AreaRadius'),
    level, damageAt: /\[1\]/.test(field(id, 'DescriptionRef') || '') ? (level || 1) : null,  // [1] filled at this level
    icon: icon(id),
  });
}

// checks: 29 skills, both languages, no em dash, no he/his in en, no placeholders left
const errs = [];
if (out.length !== 29) errs.push(`${out.length} skills, expected 29`);
for (const s of out) {
  for (const l of ['ru', 'en']) {
    if (!s.name[l] || !s.desc[l]) errs.push(`${s.id}: no ${l} text`);
    if ((s.name[l] + s.desc[l]).includes(String.fromCharCode(0x2014))) errs.push(`${s.id}: em dash (${l})`);
    if (/\[\d\]|<|>/.test(s.desc[l])) errs.push(`${s.id}: placeholder/tag left (${l})`);
  }
  if (/\b(he|his|him)\b/i.test(s.name.en + ' ' + s.desc.en)) errs.push(`${s.id}: he/his/him in en`);
  if (!s.level) errs.push(`${s.id}: no book level`);
}
const json = JSON.stringify(out, null, 1);
const outFile = process.argv[2];
if (outFile && /\.html$/i.test(outFile)) {
  const tpl = fs.readFileSync(path.join(__dirname, 'skillsheet.html'), 'utf8');
  fs.writeFileSync(outFile, tpl.replace('__DATA__', () => JSON.stringify(out).replace(/<\//g, '<\\/')), 'utf8');
} else if (outFile) fs.writeFileSync(outFile, json, 'utf8'); else process.stdout.write(json + '\n');
console.error(`skills: ${out.length}, icons: ${out.filter((s) => s.icon).length}, missing icons: ${out.filter((s) => !s.icon).map((s) => s.id).join(', ') || 'none'}`);
if (errs.length) { console.error(errs.join('\n')); process.exit(1); }
