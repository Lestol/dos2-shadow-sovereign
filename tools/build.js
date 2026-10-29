// Builds the Shadow Sovereign mod: src/ -> build/stage -> ShadowSovereign.pak in the game's Mods folder.
//   node tools/build.js            build + install
//   node tools/build.js --no-install
// Needs: LSLib (tools/lslib), vanilla root templates converted to XML in C:/Users/Daniil/DOS2-ref/RT.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { execFileSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const SRC = path.join(ROOT, 'src');
const STAGE = path.join(ROOT, 'build', 'stage');
const OUT_PAK = path.join(ROOT, 'build', 'ShadowSovereign.pak');
const DIVINE = path.join(ROOT, 'tools', 'lslib', 'Packed', 'Tools', 'Divine.exe');
const VANILLA_RT = 'C:/Users/Daniil/DOS2-ref/RT/shared_merged.lsx';
const GAME_MODS = path.join(process.env.USERPROFILE, 'Documents', 'Larian Studios', 'Divinity Original Sin 2 Definitive Edition', 'Mods');

// Mod version: bump here for a release (also the git tag v<VERSION> and the CHANGELOG heading).
const VERSION = '1.5.9';
const packVersion = (v) => { const [a, b, c, d = 0] = v.split('.').map(Number); return a * 268435456 + b * 16777216 + c * 65536 + d; };

const MOD = {
  name: 'ShadowSovereign',
  title: 'Повелитель Теней (Shadow Sovereign)',
  uuid: '320052ae-10fa-432a-8ac5-c8fd97c20fe8',
  author: 'Daniil',
  version: packVersion(VERSION), // Larian's packed major.minor.revision.build
  description: 'Shadow Sovereign: a summoner class. Bind the shadows of fallen enemies into an army of up to 10 that fights on its own; 25 skills, 4 armour sets with bonuses, shadow merchants. Requires Script Extender. / Повелитель Теней: класс-призыватель. Пленяйте тени павших врагов, собирайте войско до 10 бойцов, которое сражается само; 25 навыков, 4 комплекта брони с бонусами, теневые торговцы. Требует Script Extender.',
};
MOD.folder = `${MOD.name}_${MOD.uuid}`;
// PublishVersion is the editor build the mod was published with; anything below 3.6 is rejected as a Classic mod.
const PUBLISH_VERSION = 909321303; // 3.6.51.9303, same as current Odinblade DE mods

// Vanilla skillbook templates whose look we reuse.
const BOOK_BASE = {
  Summoning: { template: '0984bcde-b2cf-43d6-a599-68665c1dfd8a', icon: 'Item_BOOK_Spellbook_Summoning_A', combo: 'SkillbookSummoning' },
  Rogue: { template: '2361e63f-dc80-4c63-892a-e8e658c4d832', icon: 'Item_BOOK_Spellbook_Rogue_A', combo: 'SkillbookRogue' },
};

// Class skillbooks; `act` = sales tier (opens at TIER_LEVEL[tier] of the Monarch, see section 4).
// [skill, book name, memorization requirement, act]
const BOOK_LIST = [
  // Повелитель
  ['Target_SM_Arise', 'Пленение тени', 'Summoning 1', 1],
  ['Shout_SM_ShadowArmy', 'Теневое войско', 'Summoning 1', 1],
  ['Shout_SM_Recall', 'Возвращение', 'Summoning 1', 1],
  ['Shout_SM_Dismiss', 'Вернуться в тень', 'Summoning 1', 1],
  ['Target_SM_ShadowExchange', 'Теневой перенос', 'Summoning 1', 2],
  ['Shout_SM_Command', 'Приказ: «В атаку!»', 'Summoning 2', 2],
  ['Target_SM_Sacrifice', 'Жертва тени', 'Summoning 2', 2],
  ['Shout_SM_DarkRestoration', 'Теневое восстановление', 'Summoning 2', 2],
  ['Shout_SM_MonarchDomain', 'Царство теней', 'Summoning 3', 3],
  ['Shout_SM_Awakening', 'Пробуждение войска', 'Summoning 4', 4],
  // Сокрушитель (физический урон, ломание брони)
  ['Target_SM_CrushingGrip', 'Сокрушающая длань', 'Summoning 1', 1],
  ['Target_SM_RulersAuthority', 'Незримая длань', 'Summoning 1', 1],
  ['Target_SM_Repulse', 'Отбрасывание', 'Summoning 1', 1],
  ['Rush_SM_ShadowRush', 'Теневой рывок', 'Summoning 1', 1],
  ['Target_SM_ShadowClaws', 'Теневые когти', 'Summoning 1', 1],
  ['Target_SM_ArmorBreak', 'Раскол брони', 'Summoning 2', 2],
  ['Shout_SM_ShadowBurst', 'Теневой взрыв', 'Summoning 2', 2],
  ['Shout_SM_KillingIntent', 'Жажда убийства', 'Summoning 2', 2],
  ['Target_SM_Execute', 'Казнь Повелителя', 'Summoning 3', 3],
  ['Target_SM_ShadowCollapse', 'Теневой обвал', 'Summoning 4', 4],
  // Владыка тьмы (поддержка)
  ['Target_SM_MarkOfMonarch', 'Метка Повелителя', 'Summoning 1', 1],
  ['Shout_SM_Stealth', 'Покров тени', 'Summoning 1', 1],
  ['Shout_SM_ShadowArmor', 'Теневая броня', 'Summoning 1', 1],
  ['Shout_SM_Devotion', 'Вечная преданность', 'Summoning 3', 3],
  ['Shout_SM_DarkVeil', 'Теневая завеса', 'Summoning 3', 3],
  ['Shout_SM_Eclipse', 'Затмение', 'Summoning 4', 4],
  // Утилита
  ['Shout_SM_CallMerchant', 'Зов теневого торговца', 'Summoning 2', 2],
];
const BOOK_VALUE = { 1: 120, 2: 350, 3: 750, 4: 2500 };  // like vanilla skillbooks of the same tier (2026-10-18; was 150/600/1500/3000)
const BOOKS = BOOK_LIST.map(([skill, name, req, act]) => ({ skill, name, school: 'Summoning', req, act, value: BOOK_VALUE[act] }));

// Class gear per act comes from tools/gengear.js (writes the stats files too).
const GEAR = require('./gengear.js');

// ---------- lint: every referenced skill/status/icon must exist (ours or vanilla) ----------
function lintStats() {
  const readEntries = (dir) => {
    const out = {};
    if (!fs.existsSync(dir)) return out;
    (function walk(d) {
      for (const e of fs.readdirSync(d, { withFileTypes: true })) {
        const p = path.join(d, e.name);
        if (e.isDirectory()) walk(p);
        else if (e.name.endsWith('.txt')) {
          for (const b of fs.readFileSync(p, 'utf8').split(/\r?\n(?=new entry )/)) {
            const m = b.match(/^new entry "([^"]+)"/);
            if (m) out[m[1]] = b;
          }
        }
      }
    })(dir);
    return out;
  };
  const ours = readEntries(path.join(SRC, 'Public', 'Stats', 'Generated', 'Data'));
  const vanilla = readEntries('C:/Users/Daniil/DOS2-ref/Shared/Public/Shared/Stats/Generated/Data');
  Object.assign(vanilla, readEntries('C:/Users/Daniil/DOS2-ref/Patch8/Public/Shared/Stats/Generated/Data'));
  const has = (n) => ours[n] || vanilla[n];
  const icons = new Set();
  for (const b of Object.values(vanilla)) { const m = b.match(/data "Icon" "([^"]+)"/); if (m) icons.add(m[1]); }
  // Any icon of the vanilla atlases counts too (some are used by no vanilla stats entry); iconforge restyles them.
  for (const k of Object.keys(require('./iconforge.js').index())) icons.add(k);
  const errors = [];
  const special = new Set(['SwapPlaces', 'Force', 'CanBackstab', 'HEAL', 'EXPLODE', 'CreateSurface']);
  for (const [name, b] of Object.entries(ours)) {
    const props = (b.match(/data "SkillProperties" "([^"]*)"/) || [])[1];
    if (props) for (const part of props.split(';')) {
      const st = part.split(',')[0].replace(/^(SELF|TARGET):/, '').trim();
      if (st && !special.has(st) && !/^IF\(/.test(st) && !has(st)) errors.push(`${name}: unknown status ${st}`);
    }
    const skills = (b.match(/data "Skills" "([^"]*)"/) || [])[1];
    if (skills) for (const s of skills.split(';')) if (s && !has(s)) errors.push(`${name}: unknown skill ${s}`);
    const using = (b.match(/^using "([^"]+)"/m) || [])[1];
    if (using && !has(using)) errors.push(`${name}: unknown base ${using}`);
    const stId = (b.match(/data "StatsId" "([^"]+)"/) || [])[1];
    if (stId && !has(stId)) errors.push(`${name}: unknown StatsId ${stId}`);
    const icon = (b.match(/data "Icon" "([^"]+)"/) || [])[1];
    if (icon && !icons.has(icon)) errors.push(`${name}: unknown icon ${icon}`);
  }
  for (const b of BOOKS) if (!ours[b.skill]) errors.push(`book: unknown skill ${b.skill}`);
  for (const line of fs.readFileSync(path.join(SRC, 'Public', 'Stats', 'Generated', 'SkillSet.txt'), 'utf8').split(/\r?\n/)) {
    const m = line.match(/add skill "([^"]+)"/);
    if (m && !has(m[1])) errors.push(`skillset: unknown skill ${m[1]}`);
  }
  for (const list of Object.values(GEAR)) for (const g of list) if (!ours[g]) errors.push(`gear: unknown item ${g}`);
  if (errors.length) { console.error('LINT FAILED:\n  ' + errors.join('\n  ')); process.exit(1); }
  console.log(`lint ok: ${Object.keys(ours).length} entries`);
}

// ---------- helpers ----------
const md5 = (s) => crypto.createHash('md5').update(s).digest('hex');
const uuidFrom = (s) => { const h = md5('SM:' + s); return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`; };
const handleFrom = (s) => 'h' + uuidFrom('handle:' + s).replace(/-/g, 'g');
// Data-described dialogs (makeDialog): handles of lines Lua rewrites, and their English (merged into en later).
const DLG_DYNAMIC = {}, DLG_EN = {};
const xmlEsc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const write = (rel, text) => { const p = path.join(STAGE, rel); fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, text, 'utf8'); return p; };
const divine = (...args) => execFileSync(DIVINE, ['-g', 'dos2de', ...args], { stdio: 'pipe' }).toString();
const bookStat = (b) => 'SKILLBOOK_SM_' + b.skill.replace(/^[A-Za-z]+_SM_/, '');
const PUB = `Public/${MOD.folder}`;
const MODS = `Mods/${MOD.folder}`;

const strings = []; // { handle, text } for the localization XML

// ---------- start ----------
// One build at a time: build/ is wiped below, so a second build running meanwhile (an intest BUILD=1 next to a manual
// build) lost its stage and Divine.exe convert-resource failed on the effects (SM_FX_Cast_Root.lsx, SM_FX_Domain.res.lsx).
const LOCK = path.join(ROOT, '.build.lock');
(() => {
  try {
    const pid = Number(fs.readFileSync(LOCK, 'utf8'));
    if (pid && pid !== process.pid) {
      let alive = false;
      try { process.kill(pid, 0); alive = true; } catch (e) { alive = e.code === 'EPERM'; }
      if (alive) { console.error(`build: another build is running (pid ${pid}); wait for it or delete ${LOCK}`); process.exit(2); }
    }
  } catch (e) { /* no lock */ }
  fs.writeFileSync(LOCK, String(process.pid));
  process.on('exit', () => { try { if (fs.readFileSync(LOCK, 'utf8') === String(process.pid)) fs.rmSync(LOCK); } catch (e) { /* gone */ } });
})();
execFileSync(process.execPath, [path.join(__dirname, 'genstatus.js')], { stdio: 'inherit' });
lintStats();
execFileSync(process.execPath, [path.join(ROOT, 'tests', 'run.js')], { stdio: 'inherit' });
fs.rmSync(path.join(ROOT, 'build'), { recursive: true, force: true });
fs.mkdirSync(STAGE, { recursive: true });

// 1. Copy hand-written stats.
const statsSrc = path.join(SRC, 'Public', 'Stats', 'Generated');
(function copy(dir, rel) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) copy(p, path.join(rel, e.name));
    else write(path.join(PUB, 'Stats', 'Generated', rel, e.name), fs.readFileSync(p, 'utf8'));
  }
})(statsSrc, '');

// 1b. Shadow Sovereign effects: recoloured copies of vanilla effects; swap their names into our stats.
const forge = require('./fxforge.js');
forge(STAGE, MOD.folder);
require('./matforge.js')(STAGE, MOD.folder);
{
  const dataDirFx = path.join(STAGE, PUB, 'Stats', 'Generated', 'Data');
  const swaps = forge.EFFECTS.map(([name, src]) => [new RegExp(`\\b${src}\\b`, 'g'), name]);
  for (const f of fs.readdirSync(dataDirFx).filter((f) => /^(Skill|Status)_/.test(f))) {
    const p = path.join(dataDirFx, f);
    let t = fs.readFileSync(p, 'utf8');
    for (const [re, name] of swaps) t = t.replace(re, name);
    fs.writeFileSync(p, t, 'utf8');
  }
  console.log(`effects: ${forge.EFFECTS.length} shadow effects`);
}

// 1c. Shadow-styled icons (tools/iconforge.js): every vanilla icon our skills, statuses, item visuals and books use
//     is restyled into our own atlas SM_Icons; the references are swapped to SMI_<vanilla name>.
const BOOK_ICONS = {};  // skill -> SMA_book_<skill> (cover painted by tools/iconcut.js)
const LORE_ICONS = {};  // quest items: lore_page / lore_letter / lore_shard -> SMA_<key> when painted
const ICON_MAP = (() => {
  const dir = path.join(STAGE, PUB, 'Stats', 'Generated', 'Data');
  const statFiles = fs.readdirSync(dir).filter((f) => /^(Skill|Status)_/.test(f));
  const visuals = path.join(dir, 'ItemProgressionVisuals.txt');
  // Painted icons first (src/Icons/<key>.png, tools/icongen.js + iconcut.js): skills by entry name, statuses by
  // iconprompts.statusKey, gear by item id. They go into the atlas as SMA_<key>; the rest keeps the restyled vanilla.
  const ownDir = path.join(__dirname, '..', 'src', 'Icons');
  const ownPng = {};
  if (fs.existsSync(ownDir)) for (const f of fs.readdirSync(ownDir).filter((n) => n.endsWith('.png'))) ownPng[f.slice(0, -4)] = path.join(ownDir, f);
  const own = {};
  const ownIcon = (key) => {
    if (!key || !ownPng[key]) return null;
    if (!own['SMA_' + key]) own['SMA_' + key] = require('./iconforge.js').decodePNG(fs.readFileSync(ownPng[key])).rgba;
    return 'SMA_' + key;
  };
  const { statusKey, skillKey } = require('./iconprompts.js');
  for (const b of BOOKS) BOOK_ICONS[b.skill] = ownIcon('book_' + b.skill);
  for (const k of ['lore_page', 'lore_letter', 'lore_shard']) LORE_ICONS[k] = ownIcon(k);  // quest items (LORE_READ)
  for (const f of statFiles) {
    const p = path.join(dir, f);
    const t = fs.readFileSync(p, 'utf8').split(/(?=^new entry )/m).map((b) => {
      const name = (b.match(/^new entry "([^"]+)"/) || [])[1];
      const icon = name && ownIcon(/^Status_/.test(f) ? statusKey(name) : skillKey(name));
      return icon ? b.replace(/data "Icon" "[^"]+"/, `data "Icon" "${icon}"`) : b;
    }).join('');
    fs.writeFileSync(p, t, 'utf8');
  }
  fs.writeFileSync(visuals, fs.readFileSync(visuals, 'utf8').replace(/(add namegroup "([^"]+)","",")([^"]+)(")/g,
    (m, a, id, i, b) => a + (ownIcon(id) || i) + b), 'utf8');
  const used = new Set(BOOKS.filter((b) => !BOOK_ICONS[b.skill]).map((b) => BOOK_BASE[b.school].icon));
  for (const f of statFiles) for (const m of fs.readFileSync(path.join(dir, f), 'utf8').matchAll(/data "Icon" "([^"]+)"/g)) if (!m[1].startsWith('SMA_')) used.add(m[1]);
  // Gear keeps more of its own colour (soft style): otherwise every item turns the same violet.
  const gear = new Set();
  for (const m of fs.readFileSync(visuals, 'utf8').matchAll(/add namegroup "[^"]+","","([^"]+)"/g)) if (!m[1].startsWith('SMA_')) gear.add(m[1]);
  const maps = require('./iconforge.js')(STAGE, MOD.folder, [...used], [...gear], own);
  const map = maps.strong;
  for (const f of statFiles) {
    const p = path.join(dir, f);
    fs.writeFileSync(p, fs.readFileSync(p, 'utf8').replace(/data "Icon" "([^"]+)"/g, (m, i) => `data "Icon" "${map[i] || i}"`), 'utf8');
  }
  fs.writeFileSync(visuals, fs.readFileSync(visuals, 'utf8').replace(/(add namegroup "[^"]+","",")([^"]+)(")/g, (m, a, i, b) => a + (maps.soft[i] || i) + b), 'utf8');
  console.log(`icons: ${Object.keys(own).length} painted, ${Object.keys(map).length} shadow-styled, ${Object.keys(maps.soft).length} gear (soft)`);
  return map;
})();

// 2. Skillbook stats entries.
let objectTxt = '';
for (const b of BOOKS) {
  const base = BOOK_BASE[b.school];
  objectTxt += `new entry "${bookStat(b)}"\ntype "Object"\nusing "_Skillbooks"\n` +
    `data "RootTemplate" "${uuidFrom('book:' + b.skill)}"\ndata "Act part" "${b.act === 1 ? 1 : b.act * 5}"\n` +
    `data "Value" "${b.value}"\ndata "ComboCategory" "${base.combo}"\ndata "Requirements" "${b.req}"\n` +
    `data "ObjectCategory" "SM_Skillbook"\ndata "MinAmount" "1"\ndata "MaxAmount" "1"\ndata "Priority" "1"\ndata "MinLevel" "1"\n\n`;
}
// Lore books (src/Lore/lore.js, canon in docs/LORE.md): readable books sold by the shadow merchants.
const LORE = require(path.join(ROOT, 'src', 'Lore', 'lore.js'));
// Player guides (src/Lore/guide.js): readable books given once to every Sovereign (Guides.lua) and always sold by the
// shadow merchants (ST_SM_Guides, Traders.lua). One vanilla journal icon for all four; the cheapest price.
// The book window pages long text by itself (no scroll, no page marker needed): guides_read shoots every spread.
const GUIDES = require(path.join(ROOT, 'src', 'Lore', 'guide.js')).GUIDES.map((g) => ({ ...g, icon: 'Item_BOOK_Journal_A', value: 1 }));
// Everything readable: the lore books (sold) and the quest's memory shards (dropped by elite shadows, ShadowQuest.lua).
// Painted icons of the quest items when there are any (src/Icons/lore_*.png), else vanilla.
const LORE_READ = [...LORE.BOOKS, ...GUIDES, ...LORE.SHARDS.map((x) => ({ id: 'Shard' + x.n, title: x.title, text: x.text, icon: LORE_ICONS.lore_shard || 'Item_LOOT_Source_Orb_White', value: 0 })),
  ...LORE.ACT1.PAGES.map((p) => ({ id: 'Page' + p.n, title: p.title, text: p.text, icon: p.n === 7 ? (LORE_ICONS.lore_letter || 'Item_BOOK_Letter_A') : (LORE_ICONS.lore_page || 'Item_BOOK_Parchment_ABC'), value: 0 })),
  // act 1 loot (act1.js LOOT): Korvin's book, the Order's report, echoes of a past life
  ...[LORE.ACT1.LOOT.korvinBook, LORE.ACT1.LOOT.orderReport].map((b) => ({ id: b.id, title: b.title, text: b.text, icon: b.icon, value: 40 })),
  ...LORE.ACT1.LOOT.echoes.map((e, i) => ({ id: 'Echo' + (i + 1), title: LORE.ACT1.LOOT.echoTitle, text: e, icon: 'Item_LOOT_Gems_Diamond_B_Black', value: 25 }))];
const loreStat = (b) => 'LORE_SM_' + b.id;
for (const b of LORE_READ) {
  objectTxt += `new entry "${loreStat(b)}"\ntype "Object"\nusing "Gen_Book"\ndata "RootTemplate" "${uuidFrom('lore:' + b.id)}"\n` +
    `data "Act part" "1"\ndata "Value" "${b.value}"\ndata "MinAmount" "1"\ndata "MaxAmount" "1"\ndata "Priority" "1"\ndata "MinLevel" "1"\n\n`;
}
write(path.join(PUB, 'Stats', 'Generated', 'Data', 'Object.txt'), objectTxt);

// 3. Skillbook root templates, cloned from the vanilla books.
const vanillaRT = fs.readFileSync(VANILLA_RT, 'utf8');
function vanillaNode(mapKey) {
  const parts = vanillaRT.split('<node id="GameObjects">');
  const p = parts.find((x) => x.includes(`value="${mapKey}"`));
  if (!p) throw new Error('vanilla template not found: ' + mapKey);
  // The node ends where the next sibling would begin; trim the closing tags of the parent.
  const body = p.slice(0, p.lastIndexOf('</node>') + '</node>'.length);
  return '<node id="GameObjects">' + body;
}
const setAttr = (node, id, value) => node.replace(new RegExp(`(<attribute id="${id}" type="\\d+"(?: handle="[^"]*")?) value="[^"]*"`), `$1 value="${xmlEsc(value)}"`);
const setText = (node, id, handle, value) => node.replace(new RegExp(`<attribute id="${id}" type="28" handle="[^"]*" value="[^"]*"`), `<attribute id="${id}" type="28" handle="${handle}" value="${xmlEsc(value)}"`);

// Cut everything after the first (GameObjects) node.
const cutNode = (n) => { let d = 0; const re = /<node\b[^>]*?(\/?)>|<\/node>/g; let m; while ((m = re.exec(n))) { if (m[0] === '</node>') d--; else if (!m[1]) d++; if (d === 0) return n.slice(0, re.lastIndex); } return n; };

let templates = '';
for (const b of BOOKS) {
  const base = BOOK_BASE[b.school];
  let n = cutNode(vanillaNode(base.template));
  const nameH = handleFrom('bookname:' + b.skill), descH = handleFrom('bookdesc:' + b.skill);
  const title = `Книга навыков: ${b.name}`;
  const desc = 'Книга из арсенала Повелителя Теней. Прочтите, чтобы выучить навык.';
  strings.push({ handle: nameH, text: title, key: 'book:' + b.skill }, { handle: descH, text: desc, key: 'bookdesc' });
  n = setAttr(n, 'MapKey', uuidFrom('book:' + b.skill));
  n = setAttr(n, 'Name', bookStat(b).replace('SKILLBOOK_', 'BOOK_Skill_'));
  n = setAttr(n, 'Stats', bookStat(b));
  n = setAttr(n, 'Icon', BOOK_ICONS[b.skill] || ICON_MAP[base.icon] || base.icon);
  n = setAttr(n, 'SkillID', b.skill);
  n = setText(n, 'Description', descH, desc);
  // Vanilla books carry no DisplayName (the item would show its stats id), so add one.
  if (/<attribute id="DisplayName"/.test(n)) n = setText(n, 'DisplayName', nameH, title);
  else n = n.replace(/(<attribute id="Description" type="28"[^>]*\/>)/, `$1\n\t\t\t\t\t<attribute id="DisplayName" type="28" handle="${nameH}" value="${xmlEsc(title)}" />`);
  if (!n.includes(nameH)) throw new Error('DisplayName not set for ' + b.skill);
  if (!n.includes(`"${b.skill}"`)) throw new Error('SkillID not set for ' + b.skill);
  templates += n + '\n';
}
// Lore book items: the vanilla readable book (BOOK_GEN_MilitaryEssaysOneSwordsman) with our BookId, name and icon.
// The text is a TranslatedStringKey with UUID = BookId (Mods/<mod>/Localization/SM_Books.lsb, written below).
const LORE_BOOK_BASE = '023c4408-db24-46de-b91f-a944eedb1c44';
const loreKeys = [];
for (const b of LORE_READ) {
  let n = cutNode(vanillaNode(LORE_BOOK_BASE));
  const nameH = handleFrom('lorename:' + b.id), descH = handleFrom('loredesc:' + b.id), textH = handleFrom('lorebook:' + b.id);
  strings.push({ handle: nameH, text: b.title[0], key: 'lorename:' + b.id }, { handle: descH, text: 'Прочтите, чтобы узнать больше.', key: 'loredesc' },
    { handle: textH, text: b.text[0], key: 'lorebook:' + b.id });
  loreKeys.push({ key: 'SM_Lore_' + b.id, handle: textH, text: b.text[0] });
  n = setAttr(n, 'MapKey', uuidFrom('lore:' + b.id));
  n = setAttr(n, 'Name', 'BOOK_SM_Lore_' + b.id);
  n = setAttr(n, 'Stats', loreStat(b));
  n = setAttr(n, 'Icon', b.icon);
  n = setAttr(n, 'BookId', 'SM_Lore_' + b.id);
  n = setText(n, 'DisplayName', nameH, b.title[0]);
  n = setText(n, 'Description', descH, 'Прочтите, чтобы узнать больше.');
  for (const must of [nameH, descH, `"SM_Lore_${b.id}"`, `"${loreStat(b)}"`]) if (!n.includes(must)) throw new Error(`lore book ${b.id}: ${must} not set`);
  templates += n + '\n';
}

// 3b. Shadow merchants: one template per act (hooded Black Ring wizard; Merchants.lua spawns them and applies the
//     shadow skin). Talking opens our dialog; its "trade" answer sets the StartTrade flag the vanilla story listens to.
const MERCHANT_BASE = 'f063b117-d217-4ea1-b8d3-1e4d2609d6d5'; // Humans_Male_Blackring_Wizard_A
const MERCHANT_DIALOG = 'SM_ShadowMerchant';
const ARMY_DIALOG = 'SM_ArmyMenu';
const ARMY_SLOTS = 18;  // the army holds up to 16 shadows, + «army size» and «Устав» (ArmyMenu.lua reuses the lines for submenus)
const merchantNameH = handleFrom('merchant:name');
strings.push({ handle: merchantNameH, text: 'Теневой торговец', key: 'merchant:name' });

// Texts the Lua shows (overhead text, notifications, shadow names). They go through the localization like the rest;
// Generated.lua gets SM.Texts[key] = { handle, Russian fallback } and SM.T(key, ...) formats them (Common.lua).
const LUA_TEXT = {
  notInCombat: 'Не в бою', notInScene: 'Не во время сцены', shadow: 'Тень', elite: 'Элита: %s', resist: 'Тень сопротивляется (%d/%d)', lost: 'Тень рассеялась...',
  rise: 'Поднимись!', riseAll: 'Поднимитесь!', joins: '%s вступает в войско', armyEmpty: 'Войско пусто', allHere: 'Все тени уже здесь',
  army_field: ', на поле', level_short: 'ур. %d', armyFull: 'Войско полно', armyNone: 'Войско пусто – пленяйте тени павших',
  army_size: '*Войско на поле: %s из %s* (изменить)', army_vanguard: ', авангард',
  act_summon: '*Призвать.*', act_return: '*Вернуть в тень.*', act_vanguard_on: '*В авангард – призывать первой.*',
  act_vanguard_off: '*Убрать из авангарда.*', act_banish: '*Изгнать из войска навсегда.*', act_back: '*Назад.*',
  banish_yes: '*Да, изгнать навсегда: %s.*', banish_no: '*Нет, оставить.*', banished: '%s покидает войско навсегда',
  army_limit: 'Войско на поле: не больше %d',
  // «Устав» (ArmyMenu.lua, Shadows.lua SetUstav): the difficulty code
  army_size_w: '*Мест занято: %s из %s* (изменить)', army_places: ', %d места',
  // a shadow's line in the menu: {name} {power} {kills} {vanguard} {places} {field} (ArmyMenu.lua EntryText)
  army_entry: '{name} – {power}, {kills}{vanguard}{places}{field}', army_entry_story: '{name} – {power}{vanguard}{places}{field}',
  code_menu: '*Устав рати: %s* (переписать)', code_free: 'Вольный', code_strict: 'Строгий',
  // the window shown when the code is switched (ArmyMenu.lua SM.CodeInfo): the title + 4 lines at most, the box does
  // not scroll (and a long text crashed the game on «Accept»)
  code_title_strict: 'Строгий устав', code_title_free: 'Вольный устав',
  code_info_strict: 'Элита – 2 места, тень босса – 3, лишние – в запас.<br>Вражеские боссы идут прямо к Повелителю.<br>Сильные приёмы – лишь по цели, отмеченной в этом раунде Меткой Повелителя или Расколом брони.',
  code_info_free: 'Каждая тень занимает одно место, как бы ни была тяжела её былая воля.<br>Боссы выбирают цели сами, как любой враг.<br>Тени бьют чем хотят и когда хотят – без Метки.',
  code_set_free: 'Вольный устав: рать воюет, как умеет',
  code_set_strict: 'Строгий устав: элита весит больше, боссы идут к вам, сильные приёмы – по Метке',
  code_overflow: 'Войско тяжелее воли Повелителя – лишние тени ушли в запас',
  code_in_combat: 'Устав не переписывают посреди боя',
  // the menu's greeting (dialog node army_menu, rewritten by ArmyMenu.lua): the plain text and a note on the code
  army_greet: '*Безмолвная рать стоит в строю и ждёт слова.* Кого призвать, кого вернуть в тень?',
  // %s – the code's word, painted gold by the Lua
  code_word_strict: 'строг', code_word_free: 'волен',
  code_note_strict: '*Устав %s, великие тяжелы: элита – 2 места, босс – 3; боссы идут к вам; сильный удар – по Метке или Расколу брони.*',
  code_note_free: '*Устав %s: тень есть тень – одно место, и бьёт она чем хочет.*',
  act_manual_on: '*Управлять самому.*', act_manual_off: '*Вернуть под управление войска.*',
  manual_on: '%s – под вашим управлением', manual_off: '%s снова сражается сам',
  shardFound: 'Из тени выпал осколок памяти Первого Повелителя', kael: 'Сир Каэл Орвен', kael_nameless: 'Алый рыцарь',
  kael_joins: 'В войско встал Алый рыцарь – уникальная тень. Говорите с ним: каждый новый осколок вернёт ему часть памяти',
  kael_stage2: 'Алый рыцарь вспомнил своё имя – сир Каэл Орвен. Новый навык: «Знамя Иссара»',
  kael_stage3: 'Каэл вспомнил Раскол и последний приказ. Новый навык: «Ни шагу назад»',
  kael_hello: '...ты... его наследник?', kael_nobanish: '*Алый рыцарь не уйдёт: его клятва не исполнена.*',
  kael_free: 'Сир Каэл Орвен ушёл на покой. Его меч остался у вас',
  order_ATTACK: 'Войско: атака', order_DEFEND: 'Войско: защита', order_HOLD: 'Войско: держать позицию',
  dismiss: 'Вернитесь в мою тень', noShadowsNear: 'Рядом нет теней – навык не потрачен', noEnemiesNear: 'Рядом нет врагов – навык не потрачен', alreadyHidden: 'Войско уже в тени', absorbed: 'Тень поглощена',
  type_SPAWN: 'Теневое отродье', type_NECRO: 'Теневой некромант', type_BEAST: 'Теневой зверь', type_HUNTER: 'Теневой охотник',
  type_GUARDIAN: 'Теневой страж', type_WARLOCK: 'Теневой чернокнижник', type_WARRIOR: 'Теневой воин', type_KNIGHT: 'Теневой рыцарь',
};
// Act 1 (act1.js): barks and names for Lua (English via the en block below).
for (const [k, t] of Object.entries(LORE.ACT1.BARKS)) LUA_TEXT[k] = t[0];
LUA_TEXT.oddo = LORE.ACT1.ODDO.name[0];
Object.assign(LUA_TEXT, {
  lantern_note: 'Теневой торговец прислушивается: «Слышите? Скрип пера. У форта, на берегу, бродит магистр с фонарём. В фонаре – один из наших»',
  unique_nobanish: '*%s не уйдёт: его история не окончена.*',
  chron_empty: 'Хроника войска, том первый. Пока пусто. Сноска: войско, которое ничего не совершило, – это просто толпа.',
  chron_head: 'Хроника войска. *Оддо листает страницы.* Записано:', chron_line: '%s – побед: %d',
  chron_foot_few: 'Сноска: мало. Но почерк уже узнаваемый.', chron_foot_many: 'Сноска: если так пойдёт дальше, мне понадобится второй том.',
});
LUA_TEXT.korvin = LORE.ACT1.KORVIN.name[0];
LUA_TEXT.korvin_helper = 'Магистр';  // his two helpers (their template has no name of its own)
// Act 2 (act2.js): barks, names, the merchant's hint (English via the en block below).
for (const [k, t] of Object.entries(LORE.ACT2.BARKS)) LUA_TEXT[k] = t[0];
LUA_TEXT.nest_queen = LORE.ACT2.NAMES.queen[0]; LUA_TEXT.nest_larva = LORE.ACT2.NAMES.larva[0];
LUA_TEXT.nest_note = 'Теневой торговец морщится: «Чуете? Здесь пропадают трупы. Ксар-Вохт ел мёртвых – и кто-то доедает за ним. Ищите на южной оконечности берега, у самого моря»';
// Relics of the host (relics.js → Relics.lua): rel_intro, rel_done, rel_<KEY>_hint<n>, rel_<KEY>_open<n>.
LUA_TEXT.rel_intro = LORE.RELICS.TALK.intro[0];
LUA_TEXT.rel_done = LORE.RELICS.TALK.done[0];
LUA_TEXT.rel_pages_now = LORE.RELICS.TALK.pagesNow[0];
for (const s of LORE.RELICS.SETS) for (const k of ['hint1', 'hint2', 'open1', 'open2', 'rest']) LUA_TEXT['rel_' + s.key + '_' + k] = s[k][0];
// Ranks of shadows (Ranks.lua): fixed texts + the name pools from lore.js (rn_m_<i>, rn_f_<i>, rn_c_<i>, re_m_<i>, re_f_<i>).
Object.assign(LUA_TEXT, {
  rank_vet: '%s-ветеран', rank_named: '%s, %s', rank_vet_up: '%s – теперь ветеран войска',
  rank_named_up: 'Тень вспомнила имя из прошлой жизни: %s', army_kills: 'побед: %d', army_power: 'сила %d', legacy_head: 'Собрано из наследия Даэрона:',
});
{
  const R = LORE.RANKS;
  R.male.forEach(([ru], i) => { LUA_TEXT['rn_m_' + (i + 1)] = ru; });
  R.female.forEach(([ru], i) => { LUA_TEXT['rn_f_' + (i + 1)] = ru; });
  R.creature.forEach(([ru], i) => { LUA_TEXT['rn_c_' + (i + 1)] = ru; });
  R.epithet.forEach(([m, f], i) => { LUA_TEXT['re_m_' + (i + 1)] = m; LUA_TEXT['re_f_' + (i + 1)] = f; });
}
for (const [k, text] of Object.entries(LUA_TEXT)) strings.push({ handle: handleFrom('lua:' + k), text, key: 'lua:' + k });

// Class preset: name and description get their own handles so they are translated too.
let presetLsx = fs.readFileSync(path.join(SRC, 'ClassPresets', 'ShadowSovereign.lsx'), 'utf8');
for (const [attr, key] of [['ClassName', 'class:name'], ['ClassDescription', 'class:desc']]) {
  const re = new RegExp(`(<attribute id="${attr}" value=")([^"]*)(" handle=")[^"]*(")`);
  const m = presetLsx.match(re);
  if (!m) throw new Error('class preset: no ' + attr);
  strings.push({ handle: handleFrom(key), text: m[2], key });
  presetLsx = presetLsx.replace(re, `$1$2$3${handleFrom(key)}$4`);
}
for (let act = 1; act <= 4; act++) {
  let n = cutNode(vanillaNode(MERCHANT_BASE));
  n = setAttr(n, 'MapKey', uuidFrom('merchant:act' + act));
  n = setAttr(n, 'Name', 'SM_ShadowMerchant_Act' + act);
  n = setText(n, 'DisplayName', merchantNameH, 'Теневой торговец');
  n = n.replace(/(<attribute id="DisplayName" type="28"[^>]*\/>)/, `$1\n\t\t\t\t\t<attribute id="DefaultDialog" type="22" value="${MERCHANT_DIALOG}" />`);
  n = n.replace(/<node id="Treasures">[\s\S]*?<\/node>/, `<node id="Treasures">\n\t\t\t\t\t\t\t<attribute id="TreasureItem" type="22" value="Empty" />\n\t\t\t\t\t\t</node>\n` +
    `\t\t\t\t\t\t<node id="TradeTreasures">\n\t\t\t\t\t\t\t<attribute id="TreasureItem" type="22" value="ST_SM_Shop_T1" />\n\t\t\t\t\t\t</node>`);
  for (const must of [merchantNameH, MERCHANT_DIALOG, `ST_SM_Shop_T1`]) if (!n.includes(must)) throw new Error(`merchant act ${act}: ${must} not set`);
  templates += n + '\n';
}
// Sir Kael Orven: his own template (a human knight) with a dialog – summoned like any shadow (ShadowQuest.lua).
const KAEL_BASE = 'b44070d0-3f9b-42cb-a0a2-2d12d7180499';  // Humans_Male_Armor_Paladin_A
const KAEL_DIALOG = 'SM_Kael';
const KAEL_TEMPLATE = uuidFrom('kael:template');
{
  const nameH = handleFrom('kael:name');
  strings.push({ handle: nameH, text: 'Сир Каэл Орвен', key: 'kael:name' });
  let n = cutNode(vanillaNode(KAEL_BASE));
  n = setAttr(n, 'MapKey', KAEL_TEMPLATE);
  n = setAttr(n, 'Name', 'SM_Kael');
  if (/<attribute id="DisplayName"/.test(n)) n = setText(n, 'DisplayName', nameH, 'Сир Каэл Орвен');
  else n = n.replace(/(<attribute id="MapKey"[^>]*\/>)/, `$1\n\t\t\t\t\t<attribute id="DisplayName" type="28" handle="${nameH}" value="Сир Каэл Орвен" />`);
  n = n.replace(/<attribute id="DefaultDialog" type="22" value="[^"]*" \/>\n?/, '');
  n = n.replace(/(<attribute id="DisplayName" type="28"[^>]*\/>)/, `$1\n\t\t\t\t\t<attribute id="DefaultDialog" type="22" value="${KAEL_DIALOG}" />`);
  for (const must of [nameH, KAEL_DIALOG, KAEL_TEMPLATE]) if (!n.includes(must)) throw new Error(`Kael template: ${must} not set`);
  templates += n + '\n';
}

// Act 1 NPCs with a dialog of their own (same recipe as Kael): brother Korvin and Oddo the Chronicler.
// The vanilla Voidwoken egg (NAT_Voideggs_Big_A) runs GEN_Voidegg.charScript: in a fight it hatches a vanilla voidling
// (faction RC_Voidwoken) on its 2nd turn or when hit, and joins any fight a player starts within 12 m. Our eggs must not:
// a voidling hatched after the Brood Mother's death started a new fight after the burn (2026-10-22, test nest_egg_script).
const VOIDEGG_SCRIPT = 'd965e612-5ae9-4637-81e7-5e0f89b7b1a1';
const dropScript = (n, uuid) => {
  const at = n.indexOf(`value="${uuid}"`);
  if (at < 0) throw new Error('script not in the template: ' + uuid);
  const start = n.lastIndexOf('<node id="Script">', at);
  return n.slice(0, start) + n.slice(start + cutNode(n.slice(start)).length);
};
const npcTemplate = (key, base, nameRu, dialog, icon, edit) => {
  const tpl = uuidFrom(key + ':template');
  const nameH = handleFrom(key + ':name');
  strings.push({ handle: nameH, text: nameRu, key: key + ':name' });
  let n = cutNode(vanillaNode(base));
  n = setAttr(n, 'MapKey', tpl);
  n = setAttr(n, 'Name', 'SM_' + key);
  if (/<attribute id="DisplayName"/.test(n)) n = setText(n, 'DisplayName', nameH, nameRu);
  else n = n.replace(/(<attribute id="MapKey"[^>]*\/>)/, `$1\n\t\t\t\t\t<attribute id="DisplayName" type="28" handle="${nameH}" value="${nameRu}" />`);
  n = n.replace(/<attribute id="DefaultDialog" type="22" value="[^"]*" \/>\n?/, '');
  n = n.replace(/(<attribute id="DisplayName" type="28"[^>]*\/>)/, `$1\n\t\t\t\t\t<attribute id="DefaultDialog" type="22" value="${dialog}" />`);
  if (icon) n = setAttr(n, 'Icon', icon);  // the portrait in the dialog window
  if (edit) n = edit(n);
  for (const must of [nameH, dialog, tpl, icon || '']) if (!n.includes(must)) throw new Error(`${key} template: ${must} not set`);
  templates += n + '\n';
  return tpl;
};
const KORVIN_TEMPLATE = npcTemplate('korvin', '7212fd4c-a5ec-42ef-b637-9b1d72da5656', LORE.ACT1.KORVIN.name[0], 'SM_Korvin');
const ODDO_TEMPLATE = npcTemplate('oddo', MERCHANT_BASE, LORE.ACT1.ODDO.name[0], 'SM_Oddo');
// Act 2: the voices of the eaten speak from the last egg of the dead nest (Act2.lua spawns it after the fight) – a man
// model, even shadow-skinned, did not read as «voices from the chitin» (user 2026-10-21).
const NEST_VOICE_TEMPLATE = npcTemplate('nestvoice', '67507ec5-97ee-4c90-a629-a751a8238bfb', LORE.ACT2.VOICES.name[0], 'SM_NestVoices', 'Portrait_Env_Egg_Spider_A', (n) => dropScript(n, VOIDEGG_SCRIPT));
// The nest's eggs (Act2.lua): the vanilla egg without its hatching script – only the Brood Mother's turn hatches them.
const NEST_EGG_TEMPLATE = (() => {
  const tpl = uuidFrom('nestegg:template');
  let n = cutNode(vanillaNode('67507ec5-97ee-4c90-a629-a751a8238bfb'));
  n = setAttr(n, 'MapKey', tpl);
  n = setAttr(n, 'Name', 'SM_nestegg');
  n = dropScript(n, VOIDEGG_SCRIPT);
  if (!n.includes(tpl) || n.includes(VOIDEGG_SCRIPT)) throw new Error('nest egg template not made');
  templates += n + '\n';
  return tpl;
})();

// Own 3D weapon models (tools/weaponforge.js): textures, material and visual banks, and an item root template per
// model – a clone of the vanilla weapon template with our visual. gengear.js points the item at it.
// Off while no model is enabled (3D models come after the Nexus release, user 2026-10-15): nothing of them in the pak.
if (Object.values(require('./weaponforge.js').MODELS).some((m) => m.enabled)) {
  const models = require('./weaponforge.js')(STAGE, MOD.folder);
  for (const [name, m] of Object.entries(models)) {
    let n = cutNode(vanillaNode(m.template));
    n = setAttr(n, 'MapKey', m.ourTemplate);
    n = setAttr(n, 'Name', name);
    n = setAttr(n, 'VisualTemplate', m.visualId);
    if (!n.includes(m.visualId)) throw new Error('visual not set for ' + name);
    templates += n + '\n';
  }
  console.log(`models: ${Object.keys(models).length} own weapon model(s)`);
}

// Merchant dialog (.lsj). Speaker 0 = the merchant, 1 = the player.
{
  const T = (type, value) => ({ type, value });
  const line = (key, text) => { const handle = handleFrom('dlg:' + key); strings.push({ handle, text, key: 'dlg:' + key }); return { type: 28, value: text, handle }; };
  // flags: { check: [[type, name, value]], set: [[type, name, value]] } – type 'Global' or 'Character'.
  const flagGroups = (list) => list && list.length
    ? { flaggroup: [...new Set(list.map((f) => f[0]))].map((type) => ({ type: T(22, type), flag: list.filter((f) => f[0] === type).map(([, name, value]) => (type === 'Character' ? { name: T(22, name), paramval: T(4, 1), value: T(19, value) } : { name: T(22, name), value: T(19, value) })) })) }
    : {};
  const node = (key, ctor, speaker, text, children = [], end = false, startTrade = false, flags = {}) => ({
    ShowOnce: T(19, false), UUID: T(22, uuidFrom('dlgnode:' + key)), addressedspeaker: T(4, -1), constructor: T(22, ctor),
    endnode: T(19, end), exclusive: T(19, false), optional: T(19, false), speaker: T(4, speaker), stub: T(19, true),
    transitionmode: T(1, 0), waittime: T(6, -1),
    GameData: [{ CameraTarget: T(4, -1), CustomMovie: T(23, ''), Emotion: T(23, 'Default'), ExtraWaitTime: T(4, 0), SoundEvent: T(23, ''), AiPersonalities: [{}], MusicInstrumentSounds: [{}], OriginSound: [{}] }],
    TaggedTexts: [{ TaggedText: [{ HasTagRule: T(19, true), RuleGroup: [{ TagCombineOp: T(1, 0), Rules: [{}] }], TagTexts: [{ TagText: [{ TagText: line(key, text), stub: T(19, true) }] }] }] }],
    Tags: [{}], checkflags: [flagGroups(flags.check)],
    children: [children.length ? { child: children.map((c) => ({ UUID: T(22, uuidFrom('dlgnode:' + c)) })) } : {}],
    editorData: [{}],
    setflags: [flagGroups((startTrade ? [['Character', 'StartTrade', true]] : []).concat(flags.set || []))],
  });
  const hub = ['ask', 'lq_relics', ...LORE.SHARDS.map((x) => 'lq_shard_' + x.n), ...LORE.TALK.map((t) => 'lq_' + t.key), 'leave'];
  const dialog = {
    save: {
      header: { time: 0, version: '2.0.8.2' },
      regions: {
        dialog: {
          UUID: T(22, uuidFrom('dialog:' + MERCHANT_DIALOG)), automated: T(19, false), category: T(23, 'Generic NPC Dialog'),
          nodes: [{
            // Lore by act (src/Lore/lore.js): the latest greeting whose act is reached opens the talk (root nodes are
            // tried in order); questions of an act show from that act on (Global SM_LoreAct_<n>, Merchants.lua).
            RootNodes: [...LORE.GREETINGS].reverse().map((g) => ({ RootNodes: T(22, uuidFrom('dlgnode:greet_' + g.act)) })),
            node: [
              ...[...LORE.GREETINGS].reverse().map((g) => node('greet_' + g.act, 'TagGreeting', 0, g.ru, hub, false, false,
                g.act > 1 ? { check: [['Global', 'SM_LoreAct_' + g.act, true]] } : {})),
              node('ask', 'TagQuestion', 1, 'Покажи, что у тебя есть.', ['trade']),
              node('trade', 'TagAnswer', 0, 'Выбирайте, мой Повелитель.', [], true, true),
              ...LORE.TALK.map((t) => node('lq_' + t.key, 'TagQuestion', 1, t.q[0], ['la_' + t.key], false, false,
                t.act > 1 ? { check: [['Global', 'SM_LoreAct_' + t.act, true]] } : {})),
              // The 'shards' answer opens the quest in the journal (Global SM_QuestHint_Shards → ShadowQuest.lua).
              ...LORE.TALK.map((t) => node('la_' + t.key, 'TagAnswer', 0, t.a[0], hub, false, false, t.key === 'shards' ? { set: [['Global', 'SM_QuestHint_Shards', true]] } : {})),
              // Quest: a found shard (Global SM_ShardHave_<n>, ShadowQuest.lua) is handed over; the answer sets SM_ShardGive_<n>.
              ...LORE.SHARDS.map((x) => node('lq_shard_' + x.n, 'TagQuestion', 1, 'Вот осколок памяти: «' + x.title[0].replace(/^[^:]+: /, '') + '».', ['la_shard_' + x.n], false, false,
                { check: [['Global', 'SM_ShardHave_' + x.n, true], ['Global', 'SM_ShardDone_' + x.n, false]] })),
              ...LORE.SHARDS.map((x) => node('la_shard_' + x.n, 'TagAnswer', 0, x.reply[0] + (x.kael ? ' ' + x.kael[0] : ''), hub, false, false, { set: [['Global', 'SM_ShardGive_' + x.n, true]] })),
              // Relics of the host (Relics.lua): the answer is rewritten by Lua with what the next closed set waits for.
              node('lq_relics', 'TagQuestion', 1, LORE.RELICS.TALK.q[0], ['la_relics']),
              node('la_relics', 'TagAnswer', 0, LORE.RELICS.TALK.intro[0], hub, false, false, { set: [['Global', 'SM_QuestHint_Relics', true]] }),
              node('leave', 'TagQuestion', 1, '*Уйти.*', [], true),
            ],
          }],
          speakerlist: [{ speaker: [{ index: T(22, '0'), list: T(23, uuidFrom('merchant:act1')) }, { index: T(22, '1'), list: T(23, 'e0d1ff71-04a8-4340-ae64-9684d846eb83') }] }],
        },
      },
    },
  };
  DLG_DYNAMIC.la_relics = handleFrom('dlg:la_relics');
  write(`${MODS}/Story/Dialogs/${MERCHANT_DIALOG}.lsj`, JSON.stringify(dialog, null, '\t'));

  // «Смотр войска»: one-speaker dialog of the Monarch with his army. ARMY_SLOTS lines, one per shadow of the army;
  // Lua (ArmyMenu.lua) rewrites each line's text before opening and shows only filled slots (Global SM_ArmySlot_<i>).
  // Picking a line sets SM_ArmyPick_<i>: Lua summons or dismisses that shadow and opens the menu again.
  const slots = [];
  for (let i = 1; i <= ARMY_SLOTS; i++) {
    slots.push(node('army_slot_' + i, 'TagQuestion', 0, '–', [], true, false,
      { check: [['Global', 'SM_ArmySlot_' + i, true]], set: [['Global', 'SM_ArmyPick_' + i, true]] }));
  }
  const army = {
    save: {
      header: { time: 0, version: '2.0.8.2' },
      regions: {
        dialog: {
          UUID: T(22, uuidFrom('dialog:' + ARMY_DIALOG)), automated: T(19, false), category: T(23, 'Generic NPC Dialog'),
          nodes: [{
            RootNodes: [{ RootNodes: T(22, uuidFrom('dlgnode:army_menu')) }],
            node: [
              node('army_menu', 'TagGreeting', 0, '*Безмолвная рать стоит в строю и ждёт слова.* Кого призвать, кого вернуть в тень?',
                slots.map((_, i) => 'army_slot_' + (i + 1)).concat(['army_all', 'army_none', 'army_close'])),
              ...slots,
              node('army_all', 'TagQuestion', 0, '*Призвать войско: авангард и сильнейших, сколько вместит.*', [], true, false, { check: [['Global', 'SM_ArmyMain', true]], set: [['Global', 'SM_ArmyPick_All', true]] }),
              node('army_none', 'TagQuestion', 0, '*Отпустить всех в тень.*', [], true, false, { check: [['Global', 'SM_ArmyMain', true]], set: [['Global', 'SM_ArmyPick_None', true]] }),
              node('army_close', 'TagQuestion', 0, '*Закрыть.*', [], true),
            ],
          }],
          speakerlist: [{ speaker: [{ index: T(22, '0'), list: T(23, 'e0d1ff71-04a8-4340-ae64-9684d846eb83') }] }],
        },
      },
    },
  };
  write(`${MODS}/Story/Dialogs/${ARMY_DIALOG}.lsj`, JSON.stringify(army, null, '\t'));

  // Sir Kael Orven (quest reward): the only shadow you can talk to. Speaker 0 = Kael, 1 = the heir. He gets himself
  // back shard by shard (lore.js KAEL): stage 1 nameless (shard 2), stage 2 his name (Global SM_ShardDone_3),
  // stage 3 everything (SM_ShardDone_4). The latest stage's greeting wins (root nodes tried in order); topics show
  // by stage. The first greeting of each stage is shown once (SM_KaelMet / SM_KaelMet2 / SM_KaelMet3).
  const K = LORE.KAEL, KN = K.NAMELESS;
  const S2 = ['Global', 'SM_ShardDone_3', true], S3 = ['Global', 'SM_ShardDone_4', true], NOT2 = ['Global', 'SM_ShardDone_3', false];
  const khub = [...KN.TALK.map((t) => 'k_q_' + t.key), ...K.TALK.map((t) => 'k_q_' + t.key), 'k_q_free', 'k_leave1', 'k_leave'];
  const kael = {
    save: {
      header: { time: 0, version: '2.0.8.2' },
      regions: {
        dialog: {
          UUID: T(22, uuidFrom('dialog:' + KAEL_DIALOG)), automated: T(19, false), category: T(23, 'Generic NPC Dialog'),
          nodes: [{
            RootNodes: ['k_greet_first', 'k_greet', 'k_greet2_first', 'k_greet2', 'k_greet1_first', 'k_greet1']
              .map((k) => ({ RootNodes: T(22, uuidFrom('dlgnode:' + k)) })),
            node: [
              node('k_greet_first', 'TagGreeting', 0, K.GREET_FIRST[0], khub, false, false,
                { check: [S3, ['Global', 'SM_KaelMet3', false]], set: [['Global', 'SM_KaelMet3', true]] }),
              node('k_greet', 'TagGreeting', 0, K.GREET[0], khub, false, false, { check: [S3] }),
              node('k_greet2_first', 'TagGreeting', 0, K.NAME_FIRST[0], khub, false, false,
                { check: [S2, ['Global', 'SM_KaelMet2', false]], set: [['Global', 'SM_KaelMet2', true]] }),
              node('k_greet2', 'TagGreeting', 0, K.GREET[0], khub, false, false, { check: [S2] }),
              node('k_greet1_first', 'TagGreeting', 0, KN.GREET_FIRST[0], khub, false, false,
                { check: [['Global', 'SM_KaelMet', false]], set: [['Global', 'SM_KaelMet', true]] }),
              node('k_greet1', 'TagGreeting', 0, KN.GREET[0], khub),
              ...KN.TALK.map((t) => node('k_q_' + t.key, 'TagQuestion', 1, t.q[0], ['k_a_' + t.key], false, false, { check: [NOT2] })),
              ...KN.TALK.map((t) => node('k_a_' + t.key, 'TagAnswer', 0, t.a[0], khub)),
              ...K.TALK.map((t) => node('k_q_' + t.key, 'TagQuestion', 1, t.q[0], ['k_a_' + t.key], false, false, { check: [t.stage >= 3 ? S3 : S2] })),
              ...K.TALK.map((t) => node('k_a_' + t.key, 'TagAnswer', 0, t.a[0], khub)),
              // Release by the Code: Kael asks whether it is an order; "a gift" sets SM_KaelRelease (ShadowQuest.lua).
              node('k_q_free', 'TagQuestion', 1, K.FREE.q[0], ['k_a_free'], false, false, { check: [S3] }),
              node('k_a_free', 'TagAnswer', 0, K.FREE.a[0], ['k_q_free_yes', 'k_q_free_no']),
              node('k_q_free_yes', 'TagQuestion', 1, K.FREE.yes[0], ['k_a_free_yes']),
              node('k_a_free_yes', 'TagAnswer', 0, K.FREE.yesA[0], [], true, false, { set: [['Global', 'SM_KaelRelease', true]] }),
              node('k_q_free_no', 'TagQuestion', 1, K.FREE.no[0], ['k_a_free_no']),
              node('k_a_free_no', 'TagAnswer', 0, K.FREE.noA[0], khub),
              node('k_leave1', 'TagQuestion', 1, KN.LEAVE[0], [], true, false, { check: [NOT2] }),
              node('k_leave', 'TagQuestion', 1, K.LEAVE[0], [], true, false, { check: [S2] }),
            ],
          }],
          speakerlist: [{ speaker: [{ index: T(22, '0'), list: T(23, KAEL_TEMPLATE) }, { index: T(22, '1'), list: T(23, 'e0d1ff71-04a8-4340-ae64-9684d846eb83') }] }],
        },
      },
    },
  };
  write(`${MODS}/Story/Dialogs/${KAEL_DIALOG}.lsj`, JSON.stringify(kael, null, '\t'));

  // Dialogs described as data (src/Lore/act1.js…): nodes { key: { s, t: [ru, en], next: [keys] | 'HUB', end, check, set,
  // dynamic } }; 'HUB' = every heir line (s: 1) of the dialog. Flags are Global. A dynamic line's handle goes to
  // Generated.lua (SM.DlgHandles) – Lua rewrites its text before the dialog opens.
  const makeDialog = (name, npcTpl, def) => {
    const keys = Object.keys(def.nodes);
    const hubKeys = keys.filter((k) => def.nodes[k].s === 1);
    const flags = (list) => (list || []).map(([f, v]) => ['Global', f, v]);
    const nodes = keys.map((k) => {
      const d = def.nodes[k];
      const ctor = d.s === 1 ? 'TagQuestion' : (def.roots.includes(k) ? 'TagGreeting' : 'TagAnswer');
      const next = d.next === 'HUB' ? hubKeys : (d.next || []);
      if (d.dynamic) DLG_DYNAMIC[k] = handleFrom('dlg:' + k);
      DLG_EN['dlg:' + k] = d.t[1];
      return node(k, ctor, d.s, d.t[0], next, !!d.end, false, { check: flags(d.check), set: flags(d.set) });
    });
    const dlg = { save: { header: { time: 0, version: '2.0.8.2' }, regions: { dialog: {
      UUID: T(22, uuidFrom('dialog:' + name)), automated: T(19, false), category: T(23, 'Generic NPC Dialog'),
      nodes: [{ RootNodes: def.roots.map((k) => ({ RootNodes: T(22, uuidFrom('dlgnode:' + k)) })), node: nodes }],
      speakerlist: [{ speaker: [{ index: T(22, '0'), list: T(23, npcTpl) }, { index: T(22, '1'), list: T(23, 'e0d1ff71-04a8-4340-ae64-9684d846eb83') }] }],
    } } } };
    write(`${MODS}/Story/Dialogs/${name}.lsj`, JSON.stringify(dlg, null, '\t'));
  };
  makeDialog('SM_Korvin', KORVIN_TEMPLATE, LORE.ACT1.KORVIN.dialog);
  makeDialog('SM_KorvinYield', KORVIN_TEMPLATE, LORE.ACT1.KORVIN.yield);
  makeDialog('SM_Oddo', ODDO_TEMPLATE, LORE.ACT1.ODDO.dialog);
  makeDialog('SM_NestVoices', NEST_VOICE_TEMPLATE, LORE.ACT2.VOICES.dialog);
  // Page hand-in lines in Oddo's dialog are added the same way (one question + Oddo's reply per page).
}

// The game's quest journal (like the official ArmorSets mod: Story/Journal/*.lsx in the mod). Texts: lore.js JOURNAL.
// Lua adds and advances quests with Osi.QuestAdd / Osi.QuestUpdate (Journal.lua, SM.Quest).
{
  const J = LORE.JOURNAL;
  const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&apos;');
  const tstr = (key, text) => { const handle = handleFrom('jrn:' + key); strings.push({ handle, text, key: 'jrn:' + key }); return `value="${esc(text)}" handle="${handle}" type="28"`; };
  const lsx = (region, body) => `<?xml version="1.0" encoding="UTF-8" ?>\n<save>\n    <header version="2" />\n    <version major="3" minor="6" revision="7" build="0" />\n    <region id="${region}">\n        <node id="root">\n            <children>\n${body}            </children>\n        </node>\n    </region>\n</save>\n`;
  const a = (id, type, value) => `<attribute id="${id}" value="${value}" type="${type}" />`;
  const CAT = 'SM_ShadowSovereign';
  write(`${MODS}/Story/Journal/questcategory_prototypes.lsx`, lsx('QuestCategories',
    `                <node id="QuestCategory">\n                    ${a('CategoryID', 22, CAT)}\n                    <attribute id="Description" ${tstr('category', J.category[0])} />\n                    ${a('SortingPriority', 4, 0)}\n                </node>\n`));
  write(`${MODS}/Story/Journal/objective_prototypes.lsx`, lsx('Objectives', Object.entries(J.OBJECTIVES).map(([id, t]) =>
    `                <node id="Objective">\n                    <attribute id="Description" ${tstr('obj:' + id, t[0])} />\n                    ${a('ObjectiveID', 22, id)}\n                    ${a('Priority', 4, 5)}\n                </node>\n`).join('') +
    `                <node id="Objective">\n                    <attribute id="Description" value="" handle="${handleFrom('jrn:obj:COMPLETION')}" type="28" />\n                    ${a('ObjectiveID', 22, 'COMPLETION')}\n                    ${a('Priority', 4, 0)}\n                </node>\n`));
  const stateNode = (s, first) => `                        <node id="QuestState">\n` + [
    a('Achievement', 22, ''), a('Act', 4, first ? 1 : 0), `<attribute id="Description" ${tstr('state:' + s.id, s.text[0])} />`, a('DevComment', 22, ''),
    a('Gain', 4, 0),  // no journal XP: a state gave +7200 at level 6 (checked in game); the rewards are the story's own a('Mystery', 22, ''), a('MysteryAction', 1, 0),
    `<attribute id="MysteryDescription" value="" handle="${handleFrom('jrn:mystery')}" type="28" />`, a('Objective', 22, s.objective),
    a('QuestRewardCount', 4, 0), a('QuestRewardLevel', 4, 0), a('ReputationGain', 4, 0), a('StatTriggerGUID', 22, ''), a('Status', 22, s.id),
  ].map((x) => '                            ' + x + '\n').join('') + `                        </node>\n`;
  write(`${MODS}/Story/Journal/quest_prototypes.lsx`, lsx('Quests', J.QUESTS.map((q) =>
    `                <node id="Quest">\n                    ${a('CategoryID', 22, CAT)}\n                    ${a('MainQuest', 19, 0)}\n                    ${a('QuestBroadcastLevel', 1, 2)}\n                    ${a('QuestID', 22, q.id)}\n` +
    `                    <attribute id="QuestTitle" ${tstr('title:' + q.id, q.title[0])} />\n                    ${a('Shareable', 19, 1)}\n                    ${a('SortingPriority', 4, 10)}\n` +
    `                    <children>\n${q.states.map((s, i) => stateNode(s, i === 0)).join('')}                    </children>\n                </node>\n`).join('')));
}

const rtLsx =`<?xml version="1.0" encoding="utf-8"?>
<save>
	<version major="3" minor="6" revision="1" build="0" lslib_meta="v1,bswap_guids" />
	<region id="Templates">
		<node id="Templates">
			<children>
${templates}			</children>
		</node>
	</region>
</save>
`;
const rtTmp = write('_tmp/_merged.lsx', rtLsx);
fs.mkdirSync(path.join(STAGE, PUB, 'RootTemplates'), { recursive: true });
divine('-a', 'convert-resource', '-s', rtTmp, '-d', path.join(STAGE, PUB, 'RootTemplates', '_merged.lsf'));

// 4. Treasure tables used by Traders.lua. Goods open by the Monarch's level, like vanilla skillbooks:
//    tier N (books' 'act' column, gear's tier column) is sold from level TIER_LEVEL[N]. Books are cumulative; gear is this
//    tier's and the previous one's (so items don't vanish the moment a tier opens).
const TIER_LEVEL = GEAR.TIER_LEVEL;  // tools/gengear.js
const bookRow = (b) => `new subtable "1,1"\nobject category "I_${bookStat(b)}",1,0,0,0,0,0,0,0\n`;
// Gear rolls as Legendary: "Unique" items are generated only once per playthrough, so traders could never restock them.
const gearRow = (g) => `new subtable "1,1"\nobject category "I_${g}",1,0,0,0,0,1,0,0\n`;
let tt = 'treasure itemtypes "Common","Uncommon","Rare","Epic","Legendary","Divine","Unique"\n\n';
for (let tier = 1; tier <= 4; tier++) {
  const books = BOOKS.filter((x) => x.act <= tier).map(bookRow).join('');
  const gear = [...(GEAR[tier - 1] || []), ...GEAR[tier]].map(gearRow).join('');
  tt += `new treasuretable "ST_SM_Books_T${tier}"\n${books}\n`;
  tt += `new treasuretable "ST_SM_Gear_T${tier}"\n${gear}\n`;
  // Shadow merchant: books + gear of the tier + vanilla trader gold (to buy the player's loot).
  tt += `new treasuretable "ST_SM_Shop_T${tier}"\n${books}${gear}new subtable "1,1"\nobject category "Trader Gold",1,0,0,0,0,0,0,0\n\n`;
}
// Quest rewards (gengear tier 'Q'): one Legendary roll each, e.g. ST_SM_KaelSword (ShadowQuest.lua).
for (const id of GEAR.QUEST) tt += `new treasuretable "ST_SM_${id.replace(/^(WPN|ARM)_SM_/, '')}"
${gearRow(id)}
`;
// Lore books follow the story, not the level (the merchant tells it act by act): ST_SM_Lore_A<act>, cumulative,
// added by Traders.lua for the furthest act reached (Global SM_LoreAct_<n>). Book `tier` in lore.js = its act.
for (let act = 1; act <= 4; act++) {
  tt += `new treasuretable "ST_SM_Lore_A${act}"\n` + LORE.BOOKS.filter((x) => x.tier <= act)
    .map((x) => `new subtable "1,1"\nobject category "I_${loreStat(x)}",1,0,0,0,0,0,0,0\n`).join('') + '\n';
}
tt += 'new treasuretable "ST_SM_Guides"\n' + GUIDES.map((x) => `new subtable "1,1"\nobject category "I_${loreStat(x)}",1,0,0,0,0,0,0,0\n`).join('') + '\n';
write(path.join(PUB, 'Stats', 'Generated', 'TreasureTable.txt'), tt);

// 5. Stats localization: every DisplayName/Description/StatsDescription key gets a handle; the *Ref text is its content.
const keyGroups = {};
const dataDir = path.join(STAGE, PUB, 'Stats', 'Generated', 'Data');
for (const f of fs.readdirSync(dataDir)) {
  const group = f.replace(/^Skill_/, '').replace(/\.txt$/, '');
  for (const block of fs.readFileSync(path.join(dataDir, f), 'utf8').split(/\r?\n(?=new entry )/)) {
    for (const field of ['DisplayName', 'Description', 'StatsDescription']) {
      const key = block.match(new RegExp(`data "${field}" "([^"]+)"`));
      const ref = block.match(new RegExp(`data "${field}Ref" "((?:[^"\\n]|"(?!\\s*$))*)"\\s*$`, 'm'));
      if (key && ref) {
        const handle = handleFrom('stat:' + key[1]);
        (keyGroups[`${group}_${field}`] ||= []).push({ key: key[1], handle, text: ref[1] });
        strings.push({ handle, text: ref[1], key: key[1] });
      }
    }
  }
}
// Item names/descriptions (ItemProgressionNames) become keys too, so they follow the game language like the stats.
{
  const ipn = path.join(dataDir, 'ItemProgressionNames.txt');
  let t = fs.readFileSync(ipn, 'utf8');
  t = t.replace(/new namegroup "([^"]+)"(\r?\n)add name "([^"]*)","([^"]*)"/g, (m, group, nl, name, desc) => {
    const out = [];
    for (const [field, text] of [['Name', name], ['Desc', desc]]) {
      const key = `SMItem_${group}_${field}`;
      const handle = handleFrom('item:' + key);
      (keyGroups[`ItemProgressionNames_${field}`] ||= []).push({ key, handle, text });
      strings.push({ handle, text, key });
      out.push(key);
    }
    return `new namegroup "${group}"${nl}add name "${out[0]}","${out[1]}"`;
  });
  fs.writeFileSync(ipn, t, 'utf8');
}
for (const [group, keys] of Object.entries(keyGroups)) {
  const nodes = keys.map((k) => `				<node id="TranslatedStringKey">
					<attribute id="Content" type="28" handle="${k.handle}" value="${xmlEsc(k.text)}" />
					<attribute id="ExtraData" type="23" value="" />
					<attribute id="Speaker" type="22" value="" />
					<attribute id="Stub" type="19" value="True" />
					<attribute id="UUID" type="22" value="${k.key}" />
				</node>`).join('\n');
  const lsx = `<?xml version="1.0" encoding="utf-8"?>
<save>
	<version major="3" minor="6" revision="1" build="0" lslib_meta="v1,bswap_guids" />
	<region id="TranslatedStringKeys">
		<node id="root">
			<children>
${nodes}
			</children>
		</node>
	</region>
</save>
`;
  const tmp = write(`_tmp/${group}.lsx`, lsx);
  fs.mkdirSync(path.join(STAGE, PUB, 'Localization', 'Stats'), { recursive: true });
  divine('-a', 'convert-resource', '-s', tmp, '-d', path.join(STAGE, PUB, 'Localization', 'Stats', `${group}.lsb`));
}
// The code's window (ArmyMenu.lua: OpenMessageBox(h, "SM_CodeInfo_<code>")): a short key, not the text itself – the box
// hands its message back to Osiris on «Accept», and the game fell there with the whole text as the message
// (2026-10-29). The text: the code's name in gold + its rules, from LUA_TEXT / en.json code_title_* and code_info_*.
const CODE_BOX_GOLD = '#D9B15C';
const codeBox = (title, info) => `<font color='${CODE_BOX_GOLD}'>${title}</font><br>${info}`;
for (const m of ['strict', 'free']) {
  const key = 'SM_CodeInfo_' + m, handle = handleFrom('msg:' + key), text = codeBox(LUA_TEXT['code_title_' + m], LUA_TEXT['code_info_' + m]);
  strings.push({ handle, text, key: 'msg:' + key });
  loreKeys.push({ key, handle, text });
}
// Lore book texts: like vanilla Mods/<mod>/Localization/*_Books.lsb – the key (UUID) is the book's BookId.
{
  const nodes = loreKeys.map((k) => `				<node id="TranslatedStringKey">
					<attribute id="Content" type="28" handle="${k.handle}" value="${xmlEsc(k.text)}" />
					<attribute id="ExtraData" type="23" value="" />
					<attribute id="Speaker" type="22" value="" />
					<attribute id="Stub" type="19" value="False" />
					<attribute id="UUID" type="22" value="${k.key}" />
				</node>`).join('\n');
  const tmp = write('_tmp/SM_Books.lsx', `<?xml version="1.0" encoding="utf-8"?>
<save>
	<version major="3" minor="6" revision="1" build="0" lslib_meta="v1,bswap_guids" />
	<region id="TranslatedStringKeys">
		<node id="root">
			<children>
${nodes}
			</children>
		</node>
	</region>
</save>
`);
  fs.mkdirSync(path.join(STAGE, MODS, 'Localization'), { recursive: true });
  divine('-a', 'convert-resource', '-s', tmp, '-d', path.join(STAGE, MODS, 'Localization', 'SM_Books.lsb'));
}

// 6. Translation XML: Russian from the stats/books, English from src/i18n/en.json (falls back to Russian).
// English = gear and set texts from gengear.js + src/i18n/en.json + skill books named after the English skill names.
const EN_FILE = path.join(SRC, 'i18n', 'en.json');
const en = { ...GEAR.EN, ...(fs.existsSync(EN_FILE) ? JSON.parse(fs.readFileSync(EN_FILE, 'utf8')) : {}) };
for (const m of ['strict', 'free']) en['msg:SM_CodeInfo_' + m] = codeBox(en['lua:code_title_' + m], en['lua:code_info_' + m]);
// Lore (src/Lore/lore.js carries both languages).
en.loredesc = 'Read it to learn more.';
for (const b of LORE_READ) { en['lorename:' + b.id] = b.title[1]; en['lorebook:' + b.id] = b.text[1]; }
LORE.GREETINGS.forEach((g) => { en['dlg:greet_' + g.act] = g.en; });
for (const t of LORE.TALK) { en['dlg:lq_' + t.key] = t.q[1]; en['dlg:la_' + t.key] = t.a[1]; }
en['dlg:lq_relics'] = LORE.RELICS.TALK.q[1]; en['dlg:la_relics'] = LORE.RELICS.TALK.intro[1];
en['lua:rel_intro'] = LORE.RELICS.TALK.intro[1]; en['lua:rel_done'] = LORE.RELICS.TALK.done[1];
en['lua:rel_pages_now'] = LORE.RELICS.TALK.pagesNow[1];
for (const s of LORE.RELICS.SETS) for (const k of ['hint1', 'hint2', 'open1', 'open2', 'rest']) en['lua:rel_' + s.key + '_' + k] = s[k][1];
en['kael:name'] = 'Sir Kael Orven';
for (const [k, t] of Object.entries(LORE.ACT1.BARKS)) en['lua:' + k] = t[1];
Object.assign(en, DLG_EN);
for (const p of LORE.ACT1.PAGES) if (p.gift) { en['SM_PAGE_' + p.n + '_DisplayName'] = p.gift[1]; en['SM_PAGE_' + p.n + '_Description'] = p.gift[3]; }
en['lua:oddo'] = LORE.ACT1.ODDO.name[1];
Object.assign(en, {
  'lua:lantern_note': 'The shadow merchant listens: "Do you hear it? The scratch of a quill. A magister with a lantern wanders the shore by the fort. One of ours is inside"',
  'lua:unique_nobanish': '*%s will not leave: his story is not over.*',
  'lua:chron_empty': 'Chronicle of the army, volume one. Empty so far. Footnote: an army that has done nothing is just a crowd.',
  'lua:chron_head': 'Chronicle of the army. *Oddo turns the pages.* Recorded:', 'lua:chron_line': '%s – victories: %d',
  'lua:chron_foot_few': 'Footnote: not much. But the handwriting is already recognisable.', 'lua:chron_foot_many': 'Footnote: if this goes on, I will need a second volume.',
}); en['lua:korvin'] = LORE.ACT1.KORVIN.name[1]; en['lua:korvin_helper'] = 'Magister';
en['korvin:name'] = LORE.ACT1.KORVIN.name[1]; en['oddo:name'] = LORE.ACT1.ODDO.name[1];
for (const [k, t] of Object.entries(LORE.ACT2.BARKS)) en['lua:' + k] = t[1];
en['lua:nest_queen'] = LORE.ACT2.NAMES.queen[1]; en['lua:nest_larva'] = LORE.ACT2.NAMES.larva[1];
en['lua:nest_note'] = 'The shadow merchant wrinkles his nose: "Smell that? Corpses vanish here. Xar-Vokht ate the dead – and someone is finishing his meal. Look on the southern tip of the coast, by the sea"';
en['nestvoice:name'] = LORE.ACT2.VOICES.name[1];
en['SM_NEST_BURN_DisplayName'] = LORE.ACT2.GIFT[1]; en['SM_NEST_BURN_Description'] = LORE.ACT2.GIFT[3];
{
  const J = LORE.JOURNAL;
  en['jrn:category'] = J.category[1];
  for (const [id, t] of Object.entries(J.OBJECTIVES)) en['jrn:obj:' + id] = t[1];
  for (const q of J.QUESTS) { en['jrn:title:' + q.id] = q.title[1]; for (const s of q.states) en['jrn:state:' + s.id] = s.text[1]; }
}
{
  const R = LORE.RANKS;
  R.male.forEach(([, e], i) => { en['lua:rn_m_' + (i + 1)] = e; });
  R.female.forEach(([, e], i) => { en['lua:rn_f_' + (i + 1)] = e; });
  R.creature.forEach(([, e], i) => { en['lua:rn_c_' + (i + 1)] = e; });
  R.epithet.forEach(([, , e], i) => { en['lua:re_m_' + (i + 1)] = e; en['lua:re_f_' + (i + 1)] = e; });
}
en['dlg:k_greet_first'] = LORE.KAEL.GREET_FIRST[1]; en['dlg:k_greet'] = LORE.KAEL.GREET[1]; en['dlg:k_leave'] = LORE.KAEL.LEAVE[1];
for (const t of [...LORE.KAEL.TALK, ...LORE.KAEL.NAMELESS.TALK]) { en['dlg:k_q_' + t.key] = t.q[1]; en['dlg:k_a_' + t.key] = t.a[1]; }
{
  const K = LORE.KAEL, F = K.FREE;
  Object.assign(en, { 'dlg:k_greet2_first': K.NAME_FIRST[1], 'dlg:k_greet2': K.GREET[1], 'dlg:k_greet1_first': K.NAMELESS.GREET_FIRST[1],
    'dlg:k_greet1': K.NAMELESS.GREET[1], 'dlg:k_leave1': K.NAMELESS.LEAVE[1], 'dlg:k_q_free': F.q[1], 'dlg:k_a_free': F.a[1],
    'dlg:k_q_free_yes': F.yes[1], 'dlg:k_a_free_yes': F.yesA[1], 'dlg:k_q_free_no': F.no[1], 'dlg:k_a_free_no': F.noA[1] });
}
for (const x of LORE.SHARDS) {
  en['dlg:lq_shard_' + x.n] = 'Here is a shard of memory: "' + x.title[1].replace(/^[^:]+: /, '') + '".';
  en['dlg:la_shard_' + x.n] = x.reply[1] + (x.kael ? ' ' + x.kael[1] : '');
  en['SM_SHARD_' + x.n + '_DisplayName'] = x.reward[1];
  en['SM_SHARD_' + x.n + '_Description'] = x.reward[3];
}
for (const b of BOOKS) if (en[`${b.skill}_DisplayName`]) en[`book:${b.skill}`] = `Skillbook: ${en[`${b.skill}_DisplayName`]}`;
// Tooltip colours (Odinblade-style): effect names purple, physical gold, magic blue, numbers green – negative numbers
// (debuffs: «−20%») red, sign included.
const C = { name: '#B57DFF', phys: '#D9B15C', magic: '#6FA8FF', num: '#7FD97F', neg: '#E05A5A' };
const font = (c, s) => `<font color='${c}'>${s}</font>`;
const num = (pre, sign, n) => pre + (sign ? font(C.neg, sign + n) : font(C.num, n));
function colorize(text) {
  return text
    .replace(/(^|[\s(+])([−-]?)(\d+(?:[.,]\d+)?\s?(?:%|м)?)(?=[\s.,;:)!]|$)/g, (m, pre, sign, n) => num(pre, sign, n))
    .replace(/«[^»]+»/g, (m) => font(C.name, m))
    .replace(/(физическ[а-яё]*(?:\s(?:брон[а-яё]*|урон[а-яё]*|сопротивлени[а-яё]*))?)/gi, (m) => font(C.phys, m))
    .replace(/(магическ[а-яё]*(?:\s(?:брон[а-яё]*))?)/gi, (m) => font(C.magic, m));
}
function colorizeEn(text) {
  return text
    .replace(/(^|[\s(+])([−-]?)(\d+(?:[.,]\d+)?\s?(?:%|m)?)(?=[\s.,;:)!]|$)/g, (m, pre, sign, n) => num(pre, sign, n))
    .replace(/“[^”]+”/g, (m) => font(C.name, m))
    .replace(/\b(physical(?:\s(?:armour|damage|resistance))?)/gi, (m) => font(C.phys, m))
    .replace(/\b(magic(?:\s(?:armour))?)/gi, (m) => font(C.magic, m));
}
const isDesc = (s) => s.key && /_(Description|StatsDescription)$/.test(s.key);
const colored = (s) => (isDesc(s) ? colorize(s.text) : s.text);
const coloredEn = (s) => (s.key && en[s.key] ? (isDesc(s) ? colorizeEn(en[s.key]) : en[s.key]) : colored(s));
const toXml = (pick) => '<?xml version="1.0" encoding="utf-8"?>\n<contentList>\n' +
  strings.map((s) => `\t<content contentuid="${s.handle}">${xmlEsc(pick(s))}</content>`).join('\n') + '\n</contentList>\n';
write(`${MODS}/Localization/Russian/${MOD.name}.xml`, toXml(colored));
write(`${MODS}/Localization/English/${MOD.name}.xml`, toXml(coloredEn));
// Every other game language gets the English text: without its own file the game showed the Russian fallback, and a
// French player could not get the mod in English (Nexus bug, 1.5.1).
for (const lang of ['French', 'German', 'Italian', 'Spanish', 'Amlatspanish', 'Polish', 'Portuguesebrazil', 'Czech',
  'Chinese', 'Chinesetraditional', 'Japanese', 'Korean']) {
  write(`${MODS}/Localization/${lang}/${MOD.name}.xml`, toXml(coloredEn));
}
const missing = strings.filter((s) => s.key && !en[s.key]).map((s) => s.key);
fs.writeFileSync(path.join(ROOT, 'build', 'strings_ru.json'), JSON.stringify(Object.fromEntries(strings.filter((s) => s.key).map((s) => [s.key, s.text])), null, 1));
console.log(`english: ${missing.length} strings untranslated` + (missing.length ? ' (see build/strings_ru.json)' : ''));

// 7. Class preset, Script Extender config, Lua.
write(`${MODS}/CharacterCreation/ClassPresets/ShadowSovereign.lsx`, presetLsx);
write(`${MODS}/OsiToolsConfig.json`, JSON.stringify({ RequiredExtensionVersion: 55, ModTable: MOD.name, FeatureFlags: ['OsirisExtensions', 'Lua'] }, null, 2));
(function copyLua(dir, rel) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) copyLua(p, path.join(rel, e.name));
    else write(path.join(MODS, 'Story', 'RawFiles', 'Lua', rel, e.name), fs.readFileSync(p, 'utf8'));
  }
})(path.join(SRC, 'Lua'), '');
// Data the Lua needs from the build (template GUIDs are derived here).
write(path.join(MODS, 'Story', 'RawFiles', 'Lua', 'Server', 'Generated.lua'), '-- Generated by tools/build.js\nSM = SM or {}\n' +
  `SM.TierLevel = { ${Object.values(TIER_LEVEL).join(', ')} }  -- tier N of class goods opens at this Monarch level\n` +
  'SM.Texts = {\n' + Object.entries(LUA_TEXT).map(([k, t]) => `    ${k} = { "${handleFrom('lua:' + k)}", "${t}" },`).join('\n') + '\n}\n' +
  `SM.ArmyMenu = { Dialog = "${ARMY_DIALOG}", Greeting = "${handleFrom('dlg:army_menu')}", Slots = { ${Array.from({ length: ARMY_SLOTS }, (_, i) => '"' + handleFrom('dlg:army_slot_' + (i + 1)) + '"').join(', ')} } }\n` +
  `SM.KaelTemplate = "${KAEL_TEMPLATE}"\n` +
  `SM.KorvinTemplate = "${KORVIN_TEMPLATE}"\nSM.OddoTemplate = "${ODDO_TEMPLATE}"\n` +
  `SM.NestVoiceTemplate = "${NEST_VOICE_TEMPLATE}"\nSM.NestEggTemplate = "${NEST_EGG_TEMPLATE}"\nSM.CrownHeal = ${LORE.ACT2.CROWN_HEAL}  -- Act2.lua\n` +
  `SM.PageTemplates = { ${LORE.ACT1.PAGES.map((p) => '"' + uuidFrom('lore:Page' + p.n) + '"').join(', ')} }  -- act 1 quest items\n` +
  'SM.DlgHandles = {\n' + Object.entries(DLG_DYNAMIC).map(([k, h]) => `    ${k} = "${h}",`).join('\n') + '\n}\n' +
  // «Наследие» (Legacy.lua): its description handle and the gifts it lists (status, name and description handles).
  `SM.Legacy = { Desc = "${handleFrom('stat:SM_LEGACY_Description')}", Gifts = { ${[...LORE.SHARDS.map((x) => 'SM_SHARD_' + x.n), ...LORE.ACT1.PAGES.filter((p) => p.gift).map((p) => 'SM_PAGE_' + p.n), 'SM_NEST_BURN'].map((id) => `{ "${id}", "${handleFrom('stat:' + id + '_DisplayName')}", "${handleFrom('stat:' + id + '_Description')}" }`).join(', ')} } }
` +
  `SM.RankNames = { m = ${LORE.RANKS.male.length}, f = ${LORE.RANKS.female.length}, c = ${LORE.RANKS.creature.length}, e = ${LORE.RANKS.epithet.length} }  -- Ranks.lua
` +
  `SM.Loot = { KorvinBook = "${uuidFrom('lore:KorvinBook')}", OrderReport = "${uuidFrom('lore:OrderReport')}", Echoes = { ${LORE.ACT1.LOOT.echoes.map((e, i) => '"' + uuidFrom('lore:Echo' + (i + 1)) + '"').join(', ')} }, EchoChance = ${LORE.ACT1.LOOT.echoChance}, ReportChance = ${LORE.ACT1.LOOT.reportChance} }  -- Act1.lua, Shadows.lua\n` +
  `SM.Guides = { ${GUIDES.map((g) => `{ Id = "${g.id}", Template = "${uuidFrom('lore:' + g.id)}", Stats = "${loreStat(g)}" }`).join(', ')} }  -- Guides.lua, Traders.lua
` +
  `SM.ShardTemplates = { ${LORE.SHARDS.map((x) => '"' + uuidFrom('lore:Shard' + x.n) + '"').join(', ')} }  -- quest items (ShadowQuest.lua)\n` +
  // Class gear with its sales tier (in-game tests roll every item from its tier table).
  'SM.Gear = {\n' + [1, 2, 3, 4].flatMap((t) => GEAR[t].map((id) => `    { Id = "${id}", Tier = ${t} },`)).join('\n') + '\n}\n' +
  'SM.MerchantTemplates = {\n' +
  [1, 2, 3, 4].map((a) => `    [${a}] = "SM_ShadowMerchant_Act${a}_${uuidFrom('merchant:act' + a)}",`).join('\n') + '\n}\n' +
  // Gear sets (tools/gengear.js): pieces and, per piece count, which statuses exist and the Lua-only effects.
  // From/ShadowFrom: the fewest pieces with a SMSET_<KEY>_<count>[_S] status (one status per count, gengear SET_STATUSES).
  'SM.Sets = {\n' + GEAR.SETS.map((s) => {
    const counts = (shadow) => GEAR.SET_STATUSES.filter((x) => x.id.startsWith(`SMSET_${s.key}_`) && x.id.endsWith('_S') === shadow)
      .map((x) => +x.id.split('_')[2]);
    return `    { Key = "${s.key}", Pieces = { ${s.pieces.map((p) => `"${p}"`).join(', ')} }, From = ${Math.min(...counts(false))}, ` +
      `ShadowFrom = ${Math.min(99, ...counts(true))}, Bonus = {\n`; }).map((head, i) => [head, GEAR.SETS[i]]).map(([head, s]) => head +
    Object.entries(s.bonus).map(([n, b]) => `        [${n}] = { Monarch = ${!!(b.monarch || b.arise || b.army || b.aura)}, Shadow = ${!!b.shadow}, Arise = ${b.arise || 0}, Army = ${b.army || 0}, Aura = ${b.aura ? b.aura.radius : 0}, ` +
      `OnHit = { ${(b.onHit || []).map((h) => `{ Status = "${h.status}", Chance = ${h.chance}, Seconds = ${h.seconds} }`).join(', ')} } },`).join('\n') +
    '\n    } },').join('\n') + '\n}\n');

// 8. meta.lsx
write(`${MODS}/meta.lsx`, `<?xml version="1.0" encoding="UTF-8" ?>
<save>
    <header version="2" />
    <version major="3" minor="6" revision="6" build="0" />
    <region id="Config">
        <node id="root">
            <children>
                <node id="Dependencies">
                    <children>
                        <node id="ModuleShortDesc">
                            <attribute id="Folder" value="DivinityOrigins_1301db3d-1f54-4e98-9be5-5094030916e4" type="30" />
                            <attribute id="MD5" value="" type="23" />
                            <attribute id="Name" value="Divinity: Original Sin 2" type="22" />
                            <attribute id="UUID" value="1301db3d-1f54-4e98-9be5-5094030916e4" type="22" />
                            <attribute id="Version" value="373234071" type="4" />
                        </node>
                    </children>
                </node>
                <node id="ModuleInfo">
                    <attribute id="Author" value="${xmlEsc(MOD.author)}" type="30" />
                    <attribute id="CharacterCreationLevelName" value="" type="22" />
                    <attribute id="Description" value="${xmlEsc(MOD.description)}" type="30" />
                    <attribute id="Folder" value="${MOD.folder}" type="30" />
                    <attribute id="GMTemplate" value="" type="22" />
                    <attribute id="LobbyLevelName" value="" type="22" />
                    <attribute id="MD5" value="" type="23" />
                    <attribute id="MenuLevelName" value="" type="22" />
                    <attribute id="Name" value="${xmlEsc(MOD.title)}" type="22" />
                    <attribute id="NumPlayers" value="4" type="1" />
                    <attribute id="PhotoBooth" value="" type="22" />
                    <attribute id="StartupLevelName" value="" type="22" />
                    <attribute id="Tags" value="" type="30" />
                    <attribute id="Type" value="Add-on" type="22" />
                    <attribute id="UUID" value="${MOD.uuid}" type="22" />
                    <attribute id="Version" value="${MOD.version}" type="4" />
                    <children>
                        <node id="PublishVersion">
                            <attribute id="Version" value="${PUBLISH_VERSION}" type="4" />
                        </node>
                        <node id="TargetModes">
                            <children>
                                <node id="Target">
                                    <attribute id="Object" value="Story" type="22" />
                                </node>
                            </children>
                        </node>
                    </children>
                </node>
            </children>
        </node>
    </region>
</save>
`);

// 9. Pack.
fs.rmSync(path.join(STAGE, '_tmp'), { recursive: true, force: true });
divine('-a', 'create-package', '-s', STAGE, '-d', OUT_PAK);
console.log('built', OUT_PAK, (fs.statSync(OUT_PAK).size / 1024).toFixed(1) + ' KB');

if (!process.argv.includes('--no-install')) {
  const dest = path.join(GAME_MODS, `${MOD.name}.pak`);
  fs.copyFileSync(OUT_PAK, dest);
  // The mod was called ShadowMonarch before 2026-10-14; the old pak has the same UUID and must not stay next to it.
  const old = path.join(GAME_MODS, 'ShadowMonarch.pak');
  if (fs.existsSync(old)) { fs.rmSync(old); console.log('removed old', old); }
  console.log('installed', dest);
}
