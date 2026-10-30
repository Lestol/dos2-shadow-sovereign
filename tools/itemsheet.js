// Item catalogue for the web reference: the class gear of tools/gengear.js (shop tiers, quest rewards), the four sets
// with their bonuses, the relic locks of Relics.lua and the books the shadow merchants sell (guides, lore by act) as JSON
// with ru/en texts. node tools/itemsheet.js [out.json|out.html]   (default: stdout; .html = page from tools/itemsheet.html).
// Reads only sources: gengear.js (run in a sandbox, it writes nothing), Relics.lua, build.js, Skill_*.txt, en.json, src/Lore.
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..');
const DATA = path.join(ROOT, 'src', 'Public', 'Stats', 'Generated', 'Data');
const read = (...p) => fs.readFileSync(path.join(ROOT, ...p), 'utf8');

// gengear.js writes the generated stats when required: run its source with a fs that never writes.
let G = null;
{
  const quietFs = new Proxy(fs, { get: (t, k) => (/^write|^mkdir|^copy|^unlink|^rm/.test(String(k)) ? () => {} : t[k]) });
  const req = (m) => (m === 'fs' ? quietFs : m === './weaponforge.js' ? { MODELS: {} } : require(m));
  const src = read('tools', 'gengear.js') + '\n;__out({ ITEMS, SETS, EN_ITEMS, EN_SETS, TIER_LEVEL, BONUS_TITLE });';
  new Function('require', 'module', '__dirname', '__out', 'console', src)(req, { exports: {} }, __dirname, (o) => { G = o; },
    { log() {}, error: console.error, warn: console.warn });
}
const { ITEMS, SETS, EN_ITEMS, EN_SETS, TIER_LEVEL } = G;
const TIERS = Object.keys(TIER_LEVEL).map(Number).sort((a, b) => a - b);

// Shop: build.js ST_SM_Shop_T<n> holds the gear of tier n and n-1, so tier t is sold from TIER_LEVEL[t] until tier t+2 opens.
const build = read('tools', 'build.js');
if (!/\[\.\.\.\(GEAR\[tier - 1\] \|\| \[\]\), \.\.\.GEAR\[tier\]\]/.test(build)) throw new Error('build.js: shop gear rule changed (tier and tier-1)');
const rarityCol = (build.match(/const gearRow = \(g\) => `new subtable "1,1"\\nobject category "I_\$\{g\}",1,([0-9,]+)\\n`/) || [])[1];
const ITEMTYPES = JSON.parse('[' + (build.match(/treasure itemtypes ((?:"\w+",?)+)/) || [])[1] + ']');
const RARITY = ITEMTYPES[(rarityCol || '').split(',').indexOf('1')];
const RARITY_TEXT = { Legendary: ['Легендарная', 'Legendary'], Divine: ['Божественная', 'Divine'], Epic: ['Эпическая', 'Epic'] };
if (!RARITY_TEXT[RARITY]) throw new Error('unknown gear rarity in build.js: ' + RARITY);

// Skills named by items (Skills field): Russian from the stats, English from en.json.
const skillName = {};
for (const f of fs.readdirSync(DATA).filter((n) => /^Skill_/.test(n)))
  for (const m of fs.readFileSync(path.join(DATA, f), 'utf8').matchAll(/new entry "([^"]+)"[\s\S]*?data "DisplayNameRef" "([^"]+)"/g)) skillName[m[1]] = m[2];
const en = JSON.parse(read('src', 'i18n', 'en.json'));

// Relic locks (Relics.lua LOCK, PAGES_NEEDED): what opens each set at the shadow merchant, step 1 and step 2.
const relics = read('src', 'Lua', 'Server', 'Relics.lua');
const LOCK = {};
for (const m of relics.match(/local LOCK = \{([\s\S]*?)\n\}/)[1].matchAll(/(\w+) = \{ "(\w+)", (\d) \}/g)) LOCK[m[1]] = { set: m[2], step: +m[3] };
const PAGES = {};
for (const m of relics.match(/local PAGES_NEEDED = \{([^}]*)\}/)[1].matchAll(/(\w+) = (\d+)/g)) PAGES[m[1]] = +m[2];
const FIRST_TEXT = {  // Relics.lua FIRST, said for players
  DUSK: ['завершено задание с фонарём брата Корвина (любой исход)', "brother Korvin's lantern quest is over (any ending)"],
  CRIMSON: ['сир Каэл пришёл в войско (второй осколок памяти отдан торговцу)', 'Sir Kael has joined the army (the second shard of memory handed to the merchant)'],
  SWARM: ['третий осколок памяти отдан торговцу', 'the third shard of memory handed to the merchant'],
  SOVEREIGN: ['четвёртый осколок памяти отдан торговцу', 'the fourth shard of memory handed to the merchant'],
};
const pagesText = (n) => [`и Оддо отданы ${n === 7 ? 'все 7 страниц' : n + (n < 5 ? ' страницы' : ' страниц')} Устава`,
  `and ${n === 7 ? 'all 7' : n} pages of the Code handed to Oddo`];const unlock = (key, step) => {
  const a = FIRST_TEXT[key], b = pagesText(PAGES[key]);
  return step === 1 ? { ru: a[0], en: a[1] } : { ru: a[0] + ' ' + b[0], en: a[1] + ' ' + b[1] };
};

// Quest rewards (gengear tier 'Q'): where each comes from (Act1.lua Outcome, Act2.lua Outcome, ShadowQuest.lua, Shadows.lua).
const QUEST_SOURCE = {
  ARM_SM_WatchLantern: ['Акт 1, «Фонарь дозора»: пощадить брата Корвина.', "Act 1, “The Watch's Lantern”: spare brother Korvin."],
  WPN_SM_KorvinStaff: ['Акт 1, «Фонарь дозора»: казнить брата Корвина.', "Act 1, “The Watch's Lantern”: execute brother Korvin."],
  ARM_SM_ChitinCrown: ['Акт 2, Гнездо Пожирателя: выбрать венец после боя с Маткой.', "Act 2, the Devourer's Nest: choose the crown after the Brood Mother."],
  WPN_SM_KaelSword: ['Отпустить сира Каэла по Уставу (его разговор, когда память вернулась целиком): меч остаётся у наследника, Каэл уходит навсегда.',
    "Set Sir Kael free by the Code (in the talk with Kael once all memory is back): the sword stays with the heir, Kael leaves for good."],
  WPN_SM_OddoQuill: ['Оружие тени Оддо: появляется у него в руках и не становится добычей.', "Oddo's own weapon as a shadow: it appears in Oddo's hands and never becomes loot."],
};

// Base entries → slot, kind and armour class.
const BASE = {
  _MageHelmet: ['head', 'mage'], _HeavyHelmet: ['head', 'heavy'], _LightHelmet: ['head', 'light'],
  _MageUpperBody: ['chest', 'mage'], _HeavyUpperBody: ['chest', 'heavy'], _LightUpperBody: ['chest', 'light'],
  _MageGloves: ['hands', 'mage'], _HeavyGloves: ['hands', 'heavy'], _LightGloves: ['hands', 'light'],
  _MageLowerBody: ['legs', 'mage'], _HeavyLowerBody: ['legs', 'heavy'], _LightLowerBody: ['legs', 'light'],
  _MageBoots: ['feet', 'mage'], _HeavyBoots: ['feet', 'heavy'], _LightBoots: ['feet', 'light'],
  _Rings: ['ring'], _Amulets: ['amulet'], _Belts: ['belt'], _Shields: ['shield'],
  _Staffs: ['weapon', 'staff'], _Daggers: ['weapon', 'dagger'], _Swords: ['weapon', 'sword'], _TwoHandedSwords: ['weapon', 'greatsword'],
};
const KIND_TEXT = {
  mage: ['мантия', 'robe'], heavy: ['латы', 'plate'], light: ['кожа', 'leather'],
  staff: ['посох, двуручный', 'staff, two-handed'], dagger: ['кинжал', 'dagger'], sword: ['меч, одноручный', 'sword, one-handed'],
  greatsword: ['меч, двуручный', 'greatsword, two-handed'],
};

// Item fields → short player text [ru, en]. Unknown field = error (keeps the page honest when gengear grows).
const pct = (v) => (v > 0 ? '+' : '') + v + '%';
const pts = (v) => (v > 0 ? '+' : '') + v;
const DMG_TYPE = { Physical: ['физический', 'physical'], Poison: ['яд', 'poison'], Fire: ['огонь', 'fire'], Water: ['вода', 'water'],
  Earth: ['земля', 'earth'], Air: ['воздух', 'air'], Shadow: ['тень', 'shadow'] };
const FIELD = {
  'Damage Type': (v) => [`Урон: ${DMG_TYPE[v][0]}`, `Damage: ${DMG_TYPE[v][1]}`],
  Summoning: (v) => [`${pts(v)} Призывание`, `${pts(v)} Summoning`],
  Leadership: (v) => [`${pts(v)} Лидерство`, `${pts(v)} Leadership`],
  MemoryBoost: (v) => [`${pts(v)} Память`, `${pts(v)} Memory`],
  ConstitutionBoost: (v) => [`${pts(v)} Телосложение`, `${pts(v)} Constitution`],
  Initiative: (v) => [`${pts(v)} Инициатива`, `${pts(v)} Initiative`],
  Movement: (v) => [`${pts(v / 100)} м перемещения`, `${pts(v / 100)}m movement`],
  CriticalChance: (v) => [`${pct(v)} шанс крит. удара`, `${pct(v)} Critical Chance`],
  AccuracyBoost: (v) => [`${pct(v)} меткость`, `${pct(v)} Accuracy`],
  DodgeBoost: (v) => [`${pct(v)} уклонение`, `${pct(v)} Dodging`],
  Blocking: (v) => [`${pct(v)} шанс блока`, `${pct(v)} Block chance`],
  DamageBoost: (v) => [`${pct(v)} урон`, `${pct(v)} damage`],
  VitalityBoost: (v) => [`${pct(v)} здоровье`, `${pct(v)} Vitality`],
  ArmorBoost: (v) => [`${pct(v)} физическая броня`, `${pct(v)} Physical Armour`],
  MagicArmorBoost: (v) => [`${pct(v)} магическая броня`, `${pct(v)} Magic Armour`],
  PoisonResistance: (v) => [`${pct(v)} сопротивление яду`, `${pct(v)} Poison Resistance`],
  RuneSlots: (v) => [`Гнёзд для рун: ${v}`, `Rune slots: ${v}`],
  Skills: (v) => {
    if (!skillName[v] || !en[v + '_DisplayName']) throw new Error('no skill name for ' + v);
    return [`Навык «${skillName[v]}»`, `Skill “${en[v + '_DisplayName']}”`];
  },
};

const SET_OF = {};
for (const s of SETS) for (const p of s.pieces) SET_OF[p] = s.key;
const icon = (name) => {
  const p = path.join(ROOT, 'src', 'Icons', name + '.png');
  return fs.existsSync(p) ? 'data:image/png;base64,' + fs.readFileSync(p).toString('base64') : null;
};

const items = [];
ITEMS.forEach(([id, type, base, , tier, , , , name, desc, boosts], order) => {
  const b = BASE[base];
  if (!b) throw new Error(`${id}: unknown base ${base}`);
  const quest = tier === 'Q';
  const from = quest ? null : TIER_LEVEL[tier];
  const until = quest || !TIER_LEVEL[tier + 2] ? null : TIER_LEVEL[tier + 2] - 1;
  const bonus = Object.entries(boosts).map(([k, v]) => {
    if (!FIELD[k]) throw new Error(`${id}: no text for field ${k}`);
    const t = FIELD[k](v);
    return { ru: t[0], en: t[1] };
  });
  const lock = LOCK[id];
  items.push({
    id, order, slot: b[0], kind: b[1] || null, type,
    name: { ru: name, en: EN_ITEMS[id][0] }, flavour: { ru: desc, en: EN_ITEMS[id][1] },
    tier: quest ? 'Q' : tier, from, until, rarity: quest ? null : RARITY, bonus, set: SET_OF[id] || null,
    relic: lock ? { set: lock.set, step: lock.step, ...unlock(lock.set, lock.step) } : null,
    source: quest ? { ru: QUEST_SOURCE[id][0], en: QUEST_SOURCE[id][1] } : null,
    icon: icon(id),
  });
});

const sets = SETS.map((s) => {
  const es = EN_SETS[s.key];
  const bonus = Object.keys(s.bonus).map(Number).sort((a, b) => a - b).map((n) => ({ n, ru: s.bonus[n].text, en: es.bonus[n] }));
  const auraSrc = Object.values(s.bonus).find((b) => b.aura);
  return {
    key: s.key, name: { ru: s.name, en: es.name }, pieces: s.pieces, bonus, icon: icon('set_' + s.key.toLowerCase()),
    aura: auraSrc ? { radius: auraSrc.aura.radius, name: { ru: auraSrc.aura.name, en: es.aura[0] }, text: { ru: auraSrc.aura.text, en: es.aura[1] } } : null,
    open1: unlock(s.key, 1), open2: unlock(s.key, 2),
    tier: ITEMS.find((i) => i[0] === s.pieces[0])[4],
  };
});

// Books at the shadow merchant (Traders.lua): the four guides always, lore books by the furthest act (ST_SM_Lore_A<act>).
const { GUIDES } = require(path.join(ROOT, 'src', 'Lore', 'guide.js'));
const LORE = require(path.join(ROOT, 'src', 'Lore', 'lore.js'));
const traders = read('src', 'Lua', 'Server', 'Traders.lua');
if (!/ST_SM_Guides/.test(traders) || !/ST_SM_Lore_A/.test(traders)) throw new Error('Traders.lua no longer sells guides/lore books');
const books = [
  ...GUIDES.map((g) => ({ id: g.id, kind: 'guide', name: { ru: g.title[0], en: g.title[1] }, act: null })),
  ...LORE.BOOKS.map((b) => ({ id: 'lore_' + b.id, kind: 'lore', name: { ru: b.title[0], en: b.title[1] }, act: b.tier })),
];

const out = { tiers: TIERS.map((t) => ({ tier: t, from: TIER_LEVEL[t] })), rarity: { key: RARITY, ru: RARITY_TEXT[RARITY][0], en: RARITY_TEXT[RARITY][1] },
  items, sets, books };

// checks: counts, both languages, no em dash, no tags, no he/his/him in en
const EM_DASH = String.fromCharCode(0x2014);  // the long dash, banned in every text
const errs = [];
const shop = items.filter((i) => i.tier !== 'Q');
if (items.length !== ITEMS.length || shop.length < 50) errs.push(`${items.length} items (${shop.length} sold), expected all ${ITEMS.length} and 50+ sold`);
if (sets.length !== 4) errs.push(`${sets.length} sets, expected 4`);
if (books.length !== 11) errs.push(`${books.length} books, expected 11 (4 guides + 7 lore)`);
for (const q of items.filter((i) => i.tier === 'Q')) if (!QUEST_SOURCE[q.id]) errs.push(`${q.id}: no quest source`);
for (const id of Object.keys(LOCK)) if (!items.some((i) => i.id === id)) errs.push(`Relics.lua: ${id} is not an item`);
const texts = [];
for (const i of items) texts.push([i.id, i.name], [i.id, i.flavour, 'game'], ...i.bonus.map((b) => [i.id, b]), ...(i.relic ? [[i.id, i.relic]] : []), ...(i.source ? [[i.id, i.source]] : []));
for (const s of sets) texts.push([s.key, s.name], ...s.bonus.map((b) => [s.key, b]), [s.key, s.open1], [s.key, s.open2], ...(s.aura ? [[s.key, s.aura.name], [s.key, s.aura.text]] : []));
for (const b of books) texts.push([b.id, b.name]);
for (const [id, t, game] of texts) {
  for (const l of ['ru', 'en']) {
    if (!t[l]) errs.push(`${id}: no ${l} text`);
    else {
      if (t[l].includes(EM_DASH)) errs.push(`${id}: em dash (${l})`);
      if (/\[\d\]|<|>/.test(t[l])) errs.push(`${id}: placeholder/tag left (${l}): ${t[l]}`);
    }
  }
  // the in-game flavour texts speak of Daeron, Kael, Korvin as "he"; texts written for this page never do
  if (!game && /\b(he|his|him)\b/i.test(t.en || '')) errs.push(`${id}: he/his/him in en`);
}
const json = JSON.stringify(out, null, 1);
const outFile = process.argv[2];
if (outFile && /\.html$/i.test(outFile)) {
  const tpl = fs.readFileSync(path.join(__dirname, 'itemsheet.html'), 'utf8');
  fs.writeFileSync(outFile, tpl.replace('__DATA__', () => JSON.stringify(out).replace(/<\//g, '<\\/')), 'utf8');
} else if (outFile) fs.writeFileSync(outFile, json, 'utf8'); else process.stdout.write(json + '\n');
console.error(`items: ${items.length} (sold ${shop.length}, quest ${items.length - shop.length}), sets: ${sets.length}, books: ${books.length}, relics: ${Object.keys(LOCK).length}, item icons: ${items.filter((i) => i.icon).length}, rarity: ${RARITY}`);
if (errs.length) { console.error(errs.join('\n')); process.exit(1); }
