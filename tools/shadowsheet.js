// Bestiary for the web reference: the rules of binding and the host, the eight kinds of shadows (Shadows.lua TYPES),
// shadow ranks (base, elite, veteran, named) and the unique shadows (Sir Kael, Oddo) as JSON with ru/en texts.
// node tools/shadowsheet.js [out.json|out.html]   (default: stdout; .html = page from tools/shadowsheet.html).
// Reads only sources: Shadows.lua, Ranks.lua, ShadowQuest.lua, Act1.lua, genstatus.js (statuses), Skill_*.txt, en.json,
// gengear.js (the Duskwalker binding bonus), src/Icons. Numbers come from the code; the texts around them are written here.
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..');
const DATA = path.join(ROOT, 'src', 'Public', 'Stats', 'Generated', 'Data');
const read = (...p) => fs.readFileSync(path.join(ROOT, ...p), 'utf8');
const LUA = (f) => read('src', 'Lua', 'Server', f);
const must = (src, re, what) => { const m = src.match(re); if (!m) throw new Error('not found: ' + what); return m; };
const num = (src, name) => +must(src, new RegExp('local ' + name + ' = (\\d+)'), name)[1];

const shadows = LUA('Shadows.lua'), ranks = LUA('Ranks.lua'), quest = LUA('ShadowQuest.lua'), act1 = LUA('Act1.lua');
const C = {
  roster: num(shadows, 'MAX_ROSTER'), fails: num(shadows, 'MAX_FAILS'), perLevel: num(shadows, 'FAIL_PER_LEVEL'),
  eliteLevels: num(shadows, 'ELITE_LEVELS'), native: num(shadows, 'NATIVE_MAX'), killsPerPower: num(shadows, 'KILLS_PER_POWER'),
  minChance: +must(shadows, /chance = math\.max\((\d+), 100 - diff \* FAIL_PER_LEVEL\)/, 'min chance')[1],
  armyMax: +must(shadows, /math\.min\(summoning \+ \(SM\.SetArmy[^)]*\) or 0\), (\d+)\)/, 'army max')[1],
};
{ const m = must(shadows, /local W_ELITE, W_BOSS = (\d+), (\d+)/, 'weights'); C.wElite = +m[1]; C.wBoss = +m[2]; }
{ const m = must(ranks, /SM\.RANK_KILLS = \{ (\d+), (\d+) \}/, 'RANK_KILLS'); C.vet = +m[1]; C.named = +m[2]; }
{ const m = must(shadows, /local RANK_POWER = \{ (\d+), (\d+) \}/, 'RANK_POWER'); C.pVet = +m[1]; C.pNamed = +m[2]; }
C.pElite = +must(shadows, /\(rec\.Elite and (\d+) or 0\)/, 'elite power')[1];
C.duskArise = +must(read('tools', 'gengear.js'), /key: 'DUSK'[\s\S]*?arise: (\d+)/, 'DUSK arise')[1];
C.oddoEvery = +must(ranks, /\(\(rec\.Kills or 0\) \+ 1\) % (\d+) == 0/, 'Oddo every Nth victory')[1];

// Statuses (genstatus.js table rows): ['ID', 'name', 'desc', 'icon', 'color', { boosts }, { extra }]
const genstatus = read('tools', 'genstatus.js');
const status = (id) => {
  const m = must(genstatus, new RegExp(`\\['${id}', '([^']*)', '((?:[^'\\\\]|\\\\.)*)', '[^']*', '\\w+',\\s*(\\{[^}]*\\}),\\s*(\\{[\\s\\S]*?\\})\\]`), 'status ' + id);
  const skills = (m[4].match(/Skills: '([^']+)'/) || [])[1];
  return { name: m[1], desc: m[2].replace(/\\'/g, "'"), boosts: Function('return ' + m[3])(), skills: skills ? skills.split(';') : [] };
};
const en = JSON.parse(read('src', 'i18n', 'en.json'));
const enOf = (id, k) => { const v = en[id + '_' + k]; if (!v) throw new Error('no en ' + id + '_' + k); return v; };

// Skills (own stats + vanilla parent for `using` is not needed: every field we read is set on our entries).
const own = {};
for (const f of fs.readdirSync(DATA).filter((n) => /^Skill_/.test(n)))
  for (const b of fs.readFileSync(path.join(DATA, f), 'utf8').split(/\r?\n(?=new entry )/)) {
    const name = (b.match(/^new entry "([^"]+)"/) || [])[1];
    if (!name) continue;
    const e = {};
    for (const m of b.matchAll(/^data "([^"]+)" "([^"\n]*)"\s*$/gm)) e[m[1]] = m[2];
    own[name] = e;
  }
const icon = (name) => {
  const p = path.join(ROOT, 'src', 'Icons', name + '.png');
  return fs.existsSync(p) ? 'data:image/png;base64,' + fs.readFileSync(p).toString('base64') : null;
};
const skill = (id) => {
  const e = own[id];
  if (!e) throw new Error('no skill ' + id);
  const mult = +e['Damage Multiplier'] || 100;
  const fill = (s, lang) => s.replace(/\[1\]/g, lang ? `${mult}% damage` : `${mult}% урона`);
  return { id, name: { ru: e.DisplayNameRef, en: enOf(id, 'DisplayName') },
    desc: { ru: fill(e.DescriptionRef, 0), en: fill(enOf(id, 'Description'), 1) },
    cooldown: e.Cooldown !== undefined ? +e.Cooldown : null, relative: /\[1\]/.test(e.DescriptionRef), icon: icon(id) };
};

const pct = (v) => (v > 0 ? '+' : '') + v + '%';
const BOOST = {
  DamageBoost: (v) => [`${pct(v)} урон`, `${pct(v)} damage`], VitalityBoost: (v) => [`${pct(v)} здоровье`, `${pct(v)} Vitality`],
  ArmorBoost: (v) => [`${pct(v)} физическая броня`, `${pct(v)} Physical Armour`], MagicArmorBoost: (v) => [`${pct(v)} магическая броня`, `${pct(v)} Magic Armour`],
  PoisonResistance: (v) => [`${pct(v)} сопротивление яду`, `${pct(v)} Poison Resistance`], AccuracyBoost: (v) => [`${pct(v)} меткость`, `${pct(v)} Accuracy`],
  LifeSteal: (v) => [`${pct(v)} вампиризм`, `${pct(v)} Lifesteal`], Movement: (v) => [`+${v / 100} м перемещения`, `+${v / 100}m movement`],
  Initiative: (v) => [`+${v} Инициатива`, `+${v} Initiative`],
};
const boosts = (b) => Object.entries(b).map(([k, v]) => {
  if (!BOOST[k]) throw new Error('no text for boost ' + k);
  const t = BOOST[k](v);
  return { ru: t[0], en: t[1] };
});

// Kinds: Shadows.lua TYPES order (first match wins), KNIGHT for everyone else.
const types = [...must(shadows, /local TYPES = \{([\s\S]*?)\n\}/, 'TYPES')[1].matchAll(/id = "(\w+)",\s*status = "(\w+)"/g)].map((m) => ({ id: m[1], status: m[2] }));
types.push({ id: 'KNIGHT', status: 'SMT_KNIGHT' });
const FROM = {  // who rises as this kind (TYPES tags / template names)
  SPAWN: ['порождения Пустоты', 'Voidwoken'], NECRO: ['нежить: скелеты, зомби, призраки', 'the undead: skeletons, zombies, ghosts'],
  BEAST: ['звери, дикие и домашние', 'animals, wild and tame'], HUNTER: ['эльфы', 'elves'], GUARDIAN: ['гномы', 'dwarves'],
  WARLOCK: ['ящеры', 'lizards'], WARRIOR: ['люди', 'humans'], KNIGHT: ['все остальные (кто не подошёл ни под один вид выше)', 'everyone else (whoever fits none of the kinds above)'],
};
const ROLE = {  // what the kind does at the start of its turn (ShadowAI.lua, as told by the guide «Приказы и тактика»)
  SPAWN: ['Пожирает врагов и пьёт их жизнь.', 'Devours foes and drinks their life.'],
  NECRO: ['Лечит раненых, Повелителя первым. Сильно раненые тени отходят к некроманту.', 'Heals the wounded, the Sovereign first. Badly wounded shadows fall back to a necromancer.'],
  BEAST: ['Бросается на магов и лекарей.', 'Leaps at mages and healers.'],
  HUNTER: ['Стреляет в самого ценного врага, отходит от клинков и ищет высоту.', 'Shoots the most valuable foe, steps away from blades and seeks high ground.'],
  GUARDIAN: ['Прикрывает Повелителя; когда союзники рядом, поднимает «Теневой оплот».', 'Covers the Sovereign and raises “Shadow Bulwark” when allies stand close.'],
  WARLOCK: ['Раскалывает броню самого крепкого врага.', 'Cracks the armour of the toughest foe.'],
  WARRIOR: ['Рубит достойного врага в пределах досягаемости.', 'Cuts down a worthy foe within reach.'],
  KNIGHT: ['Бьётся в первых рядах.', 'Fights in the front ranks.'],
};
const kinds = types.map(({ id, status: sid }) => {
  if (!FROM[id] || !ROLE[id]) throw new Error('no text for kind ' + id);
  const s = status(sid);
  return { id, name: { ru: s.name, en: enOf(sid, 'DisplayName') }, desc: { ru: s.desc, en: enOf(sid, 'Description') },
    from: { ru: FROM[id][0], en: FROM[id][1] }, role: { ru: ROLE[id][0], en: ROLE[id][1] },
    boosts: boosts(s.boosts), skills: s.skills.map(skill), icon: icon(id.toLowerCase()) };
});
const order = types.map((t) => t.id).join(',');
if (order !== 'SPAWN,NECRO,BEAST,HUNTER,GUARDIAN,WARLOCK,WARRIOR,KNIGHT') throw new Error('TYPES changed: ' + order + ' (update FROM/ROLE)');

// Ranks
const rankOf = (sid, key, ic, when) => { const s = status(sid);
  return { key, name: { ru: s.name, en: enOf(sid, 'DisplayName') }, desc: { ru: s.desc, en: enOf(sid, 'Description') },
    boosts: boosts(s.boosts), when: { ru: when[0], en: when[1] }, icon: icon(ic) }; };
const rankList = [
  rankOf('SM_SHADOW', 'base', 'shadow', ['Каждая тень войска.', 'Every shadow of the host.']),
  rankOf('SM_SHADOW_ELITE', 'elite', 'elite', [`Враг на ${C.eliteLevels} уровня выше Повелителя или босс. Сила в войске +${C.pElite}; при строгом Уставе весит ${C.wElite} места, тень босса – ${C.wBoss}.`,
    `A foe ${C.eliteLevels} levels above the Sovereign, or a boss. Power in the host +${C.pElite}; under the strict Code it weighs ${C.wElite} places, a boss's shadow ${C.wBoss}.`]),
  rankOf('SM_RANK_VETERAN', 'veteran', 'rank_veteran', [`${C.vet} побед. Сила в войске +${C.pVet}.`, `${C.vet} victories. Power in the host +${C.pVet}.`]),
  rankOf('SM_RANK_NAMED', 'named', 'rank_named', [`${C.named} побед: тень вспоминает имя из прошлой жизни. Сила в войске +${C.pNamed}.`,
    `${C.named} victories: the shadow remembers a name from its past life. Power in the host +${C.pNamed}.`]),
];

// Rules of the host (numbers from the code)
const nth = (n) => n + (n % 10 === 1 && n % 100 !== 11 ? 'st' : n % 10 === 2 && n % 100 !== 12 ? 'nd' : n % 10 === 3 && n % 100 !== 13 ? 'rd' : 'th');
const arise = [enOf('Target_SM_Arise', 'DisplayName'), own.Target_SM_Arise.DisplayNameRef];
const rules = [
  { key: 'bind', ru: `«${arise[1]}» бросают на труп. Враг не выше вас уровнем встаёт всегда; каждый уровень сверху – −${C.perLevel}% шанса, но не меньше ${C.minChance}%. Полный комплект «Сумеречный странник» даёт ещё +${C.duskArise}%.`,
    en: `“${arise[0]}” is cast on a corpse. A foe no higher in level than you always rises; every level above yours takes −${C.perLevel}% chance, never below ${C.minChance}%. The full Duskwalker set adds +${C.duskArise}%.` },
  { key: 'tries', ru: `На один труп – ${C.fails} попытки. После ${C.fails}-го провала тень рассеивается и труп потерян.`,
    en: `One corpse allows ${C.fails} tries. After the ${nth(C.fails)} failure the shadow scatters and the corpse is lost.` },
  { key: 'roster', ru: `В войске до ${C.roster} теней. Когда встаёт ${C.roster + 1}-я, уходит самая слабая (авангард – последним).`,
    en: `The host holds up to ${C.roster} shadows. When a ${nth(C.roster + 1)} rises, the weakest leaves (the vanguard last).` },
  { key: 'field', ru: `На поле: одна тень за очко Призывания плюс бонусы комплектов, не меньше 1 и не больше ${C.armyMax}. Павшая тень не умирает – она возвращается в резерв.`,
    en: `On the field: one shadow per point of Summoning plus set bonuses, at least 1 and at most ${C.armyMax}. A fallen shadow does not die – it goes back to the reserve.` },
  { key: 'skills', ru: `Тень хранит до ${C.native} боевых навыков своего врага (без призыва, воскрешения, телепорта и криков страха). Существа без своих навыков в шаблоне получают навыки своего рода (черви-буравчики, пауки, тролли и др.).`,
    en: `A shadow keeps up to ${C.native} combat skills of its foe (no summons, resurrection, teleports or fear cries). Creatures with no skills of their own get the skills of their kin (drillworms, spiders, trolls and more).` },
  { key: 'power', ru: `Сила тени = уровень врага, +${C.pElite} элите, +${C.pVet} ветерану, +${C.pNamed} именной, +1 за каждые ${C.killsPerPower} побед. Сильные встают первыми и уходят последними.`,
    en: `A shadow's power = the foe's level, +${C.pElite} for an elite, +${C.pVet} for a veteran, +${C.pNamed} for a named one, +1 per ${C.killsPerPower} victories. The strong rise first and leave last.` },
];

// Unique shadows
const kaelSkills = must(quest, /local STAGE_SKILLS = \{([^}]*)\}/, 'STAGE_SKILLS')[1].match(/"(\w+)"/g).map((s) => s.slice(1, -1));
const kaelStage = [1, 2, 3].map((n) => { const s = status('SM_KAEL_MEMORY_' + n); return { n, name: { ru: s.name, en: enOf('SM_KAEL_MEMORY_' + n, 'DisplayName') }, desc: { ru: s.desc, en: enOf('SM_KAEL_MEMORY_' + n, 'Description') }, skill: kaelSkills[n - 1] }; });
if (!/Unique = "KAEL"/.test(quest) || !/Unique = "ODDO"/.test(act1)) throw new Error('unique shadows changed');
const uniq = (sid, key, ic, type, how, extra) => { const s = status(sid);
  return { key, type, name: { ru: s.name, en: enOf(sid, 'DisplayName') }, desc: { ru: s.desc, en: enOf(sid, 'Description') },
    boosts: boosts(s.boosts), how: { ru: how[0], en: how[1] }, extra: extra.map((e) => ({ ru: e[0], en: e[1] })), icon: icon(ic) }; };
const common = ['Элитная тень без рангов; её нельзя изгнать, в «Смотре войска» её можно взять под своё управление.',
  'An elite shadow without ranks; it cannot be banished, and in “Muster the Army” you may take it under your own control.'];
const kael = uniq('SM_KAEL', 'kael', 'kael', 'KNIGHT',
  ['Акт 2: пленить Матку в Гнезде Пожирателя (берётся всегда) – из неё выпадает второй осколок памяти. Отдайте его теневому торговцу, и в войско придёт безымянный Алый рыцарь. Третий и четвёртый осколки возвращают ему имя и память.',
    "Act 2: bind the Brood Mother in the Devourer's Nest (she always rises) – she drops the second shard of memory. Give it to the shadow merchant and a nameless Crimson Knight joins the host. The third and fourth shards give him back his name and memory."],
  [common, ['Сражается мечом и щитом алого рыцаря; они исчезают вместе с ним и не становятся добычей.', "Fights with the Crimson Knight's sword and shield; they vanish with him and never become loot."],
    ['Когда память вернулась целиком, его можно отпустить по Уставу: Каэл уходит навсегда, а «Меч сира Каэла» остаётся у вас.', 'Once his memory is whole, you may set him free by the Code: Kael leaves for good and the Sword of Sir Kael stays with you.']]);
kael.skills = kaelSkills.map(skill);
kael.stages = kaelStage.map((s) => ({ ...s, skill: undefined, skillName: kael.skills[s.n - 1].name }));
const oddo = uniq('SM_ODDO', 'oddo', 'oddo', 'NECRO',
  ['Акт 1, «Фонарь дозора»: брат Корвин держит Оддо в своём фонаре. Расколите броню Корвина в бою – фонарь лопнет, и летописец придёт в войско.',
    "Act 1, “The Watch's Lantern”: brother Korvin keeps Oddo in his lantern. Break Korvin's armour in the fight – the lantern bursts and the chronicler joins the host."],
  [common, [`Пока Оддо на поле, каждая ${C.oddoEvery}-я победа другой тени засчитывается дважды.`, `While Oddo is on the field, every ${nth(C.oddoEvery)} victory of another shadow counts twice.`],
    ['Ведёт хронику войска и собирает вырванные страницы Устава.', "Keeps the host's chronicle and gathers the torn pages of the Code."],
    ['Его оружие – «Перо летописца»; оно не становится добычей.', 'His weapon is the Chronicler\'s Quill; it never becomes loot.']]);
oddo.skills = status('SM_ODDO').skills.map(skill);
const unique = [kael, oddo];

const out = { rules, kinds, ranks: rankList, unique };

// checks: 8 kinds, 4 ranks, 2 unique; both languages, no em dash, no tags/placeholders, no he/his/him about the Sovereign
const EM_DASH = String.fromCharCode(0x2014);  // the long dash, banned in every text
const errs = [];
if (kinds.length !== 8) errs.push(`${kinds.length} kinds, expected 8`);
if (rankList.length !== 4) errs.push(`${rankList.length} ranks, expected 4`);
if (unique.length !== 2) errs.push(`${unique.length} unique shadows, expected 2`);
const texts = [];
const walk = (id, o, npc) => {
  if (o && typeof o === 'object' && 'ru' in o && 'en' in o) { texts.push([id, o, npc]); return; }
  if (o && typeof o === 'object') for (const [k, v] of Object.entries(o)) if (k !== 'icon') walk(id, v, npc);
};
for (const r of rules) walk('rule ' + r.key, r);
for (const k of kinds) { walk(k.id, k); if (!k.icon) errs.push(`${k.id}: no icon`); if (!k.skills.length) errs.push(`${k.id}: no skill`); }
for (const r of rankList) walk('rank ' + r.key, r);
for (const u of unique) walk(u.key, u, true);  // about Kael and Oddo, men of the story: "he" is right there
for (const [id, t, npc] of texts) {
  for (const l of ['ru', 'en']) {
    if (!t[l]) { errs.push(`${id}: no ${l} text`); continue; }
    if (t[l].includes(EM_DASH)) errs.push(`${id}: em dash (${l})`);
    if (/\[\d\]|<|>/.test(t[l])) errs.push(`${id}: placeholder/tag left (${l}): ${t[l]}`);
  }
  if (!npc && /\b(he|his|him)\b/i.test(t.en || '')) errs.push(`${id}: he/his/him in en: ${t.en}`);
}
const json = JSON.stringify(out, null, 1);
const outFile = process.argv[2];
if (outFile && /\.html$/i.test(outFile)) {
  const tpl = fs.readFileSync(path.join(__dirname, 'shadowsheet.html'), 'utf8');
  fs.writeFileSync(outFile, tpl.replace('__DATA__', () => JSON.stringify(out).replace(/<\//g, '<\\/')), 'utf8');
} else if (outFile) fs.writeFileSync(outFile, json, 'utf8'); else process.stdout.write(json + '\n');
console.error(`rules: ${rules.length}, kinds: ${kinds.length}, ranks: ${rankList.length}, unique: ${unique.length}, skills: ${kinds.reduce((n, k) => n + k.skills.length, 0) + kael.skills.length + oddo.skills.length}, texts checked: ${texts.length}`);
if (errs.length) { console.error(errs.join('\n')); process.exit(1); }
