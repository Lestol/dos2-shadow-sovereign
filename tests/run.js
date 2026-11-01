// Quick regression checks for the bugs we already hit. Run: node tests/run.js
// Needs the vanilla reference unpacked to C:/Users/Daniil/DOS2-ref (see MODLOG).
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const DATA = path.join(ROOT, 'src', 'Public', 'Stats', 'Generated', 'Data');
const LUA = path.join(ROOT, 'src', 'Lua');
const MODIFIERS = 'C:/Users/Daniil/DOS2-ref/Patch8/Public/Shared/Stats/Generated/Structure/Modifiers.txt';

let failed = 0;
const check = (name, problems) => {
  if (problems.length) { failed++; console.log(`FAIL ${name}\n  ` + problems.slice(0, 15).join('\n  ')); }
  else console.log(`ok   ${name}`);
};

// Stats entries: { name: { type, fields: {k: v} } }
const entries = {};
for (const f of fs.readdirSync(DATA).filter((f) => f.endsWith('.txt'))) {
  for (const b of fs.readFileSync(path.join(DATA, f), 'utf8').split(/\r?\n(?=new entry )/)) {
    const m = b.match(/^new entry "([^"]+)"\s*\r?\ntype "([^"]+)"/);
    if (!m) continue;
    const fields = {};
    for (const [, k, v] of b.matchAll(/data "([^"]+)" "([^"]*)"/g)) fields[k] = v;
    entries[m[1]] = { type: m[2], fields, file: f, using: (b.match(/^using "([^"]+)"/m) || [])[1] };
  }
}
const lua = fs.readdirSync(path.join(LUA, 'Server')).map((f) => fs.readFileSync(path.join(LUA, 'Server', f), 'utf8')).join('\n');

// 1. Every field exists in the game's Modifiers.txt (bug: "ShadowResistance" on a Potion crashed nothing but did nothing).
{
  const mods = {};
  let cur = null;
  for (const line of fs.readFileSync(MODIFIERS, 'utf8').split(/\r?\n/)) {
    const t = line.match(/^modifier type "([^"]+)"/);
    if (t) { cur = (mods[t[1]] = new Set()); continue; }
    const f = line.match(/^modifier "([^"]+)"/);
    if (f && cur) f && cur.add(f[1]);
  }
  const typeOf = { SkillData: 'SkillData', StatusData: 'StatusData', Potion: 'Potion', Weapon: 'Weapon', Armor: 'Armor', Object: 'Object' };
  const problems = [];
  for (const [n, e] of Object.entries(entries)) {
    const set = mods[typeOf[e.type]];
    if (!set) continue;
    for (const k of Object.keys(e.fields)) if (!set.has(k) && k !== 'SkillType' && k !== 'StatusType') problems.push(`${n}: unknown field "${k}" for ${e.type}`);
  }
  check('stats fields exist in Modifiers.txt', problems);
}

// 2. Every Monarch/shadow skill has an icon and visuals (cast animation + at least one effect).
check('every skill has icon, animation and an effect', Object.entries(entries)
  .filter(([n, e]) => e.type === 'SkillData' && /_SMS?_/.test(n) && !e.using)
  .flatMap(([n, e]) => {
    const p = [];
    if (!e.fields.Icon) p.push(`${n}: no Icon`);
    if (!e.fields.CastAnimation && !n.startsWith('Shout_SM_Stealth')) p.push(`${n}: no CastAnimation`);
    if (!e.fields.CastEffect) p.push(`${n}: no CastEffect`);
    if (/^(Target|Rush)_/.test(n) && !e.fields.TargetEffect) p.push(`${n}: no TargetEffect`);
    return p;
  }));

// 2b. Every skill the HERO can get has a painted icon (src/Icons/<key>.png): class skills (not enemy-only) and skills
// granted by our items – quest rewards and relics too (user note 2026-10-18: Kael's sword gives a skill, so does the
// Eye of the Watch...). Shadow-only skills (IsEnemySkill) are exempt: the player never sees them on a hotbar.
{
  const { skillKey } = require('../tools/iconprompts.js');
  const ICONS = path.join(__dirname, '..', 'src', 'Icons');
  const fromItems = new Set();
  for (const f of ['Weapon.txt', 'Armor.txt', 'Shield.txt']) {
    const p = path.join(DATA, f);
    if (fs.existsSync(p)) for (const [, list] of fs.readFileSync(p, 'utf8').matchAll(/data "Skills" "([^"]+)"/g)) list.split(';').forEach((s) => fromItems.add(s.trim()));
  }
  const heroSkills = Object.entries(entries)
    .filter(([n, e]) => e.type === 'SkillData' && /_SMS?_/.test(n) && !e.using && (e.fields.IsEnemySkill !== 'Yes' || fromItems.has(n)))
    .map(([n]) => n);
  for (const s of fromItems) if (/_SMS?_/.test(s) && !heroSkills.includes(s)) heroSkills.push(s);
  check('every skill the hero can get has a painted icon', heroSkills
    .filter((n) => !fs.existsSync(path.join(ICONS, skillKey(n) + '.png')))
    .map((n) => `${n}: no src/Icons/${skillKey(n)}.png (iconprompts.js + icongen, or SKILL_ICON_ALIAS)`));
}

// 3. Names/statuses used by Lua exist (bug: renamed stats id left a stale status in old saves).
{
  const problems = [];
  for (const [, s] of lua.matchAll(/"((?:Target|Shout|Rush)_SMS?_[A-Za-z]+)"/g)) if (!entries[s]) problems.push(`Lua skill ${s} missing`);
  const VANILLA_STATUSES = new Set(['INVISIBLE', 'BLIND', 'INVULNERABLE', 'BLEEDING', 'SOURCE_MUTED', 'TAUNTED']);  // engine statuses the Lua may apply
  for (const [, s] of lua.matchAll(/ApplyStatus\([^,]+,\s*"([A-Z_0-9]+)"\s*,/g)) if (!entries[s] && !VANILLA_STATUSES.has(s)) problems.push(`Lua status ${s} missing`);
  check('Lua references existing skills/statuses', problems);
}

// 4. Lua must not change case of Russian text (bug: string.lower cut UTF-8 bytes).
check('no byte-level case changes in Lua', [...lua.matchAll(/string\.(lower|upper)\(/g)].map((m) => `string.${m[1]} used`));

// 5. Item names have no literal pipes (bug: "|Name|" showed the pipes in game).
check('item names without pipes', fs.readFileSync(path.join(DATA, 'ItemProgressionNames.txt'), 'utf8')
  .split(/\r?\n/).filter((l) => /add name "\|/.test(l)));

// 6. PublishVersion stays a DE value (bug: the game marked the mod as Classic Edition).
{
  const build = fs.readFileSync(path.join(ROOT, 'tools', 'build.js'), 'utf8');
  const v = +((build.match(/PUBLISH_VERSION = (\d+)/) || [])[1] || 0);
  check('meta PublishVersion >= 3.6', v >= 909321303 ? [] : [`PublishVersion ${v}`]);
}

// 7. Unique items never regenerate for traders (bug: gear vanished from shops).
check('class gear is not Unique', Object.entries(entries)
  .filter(([n, e]) => /^(WPN|ARM)_SM_/.test(n) && e.fields.Unique === '1').map(([n]) => `${n}: Unique 1`));

// 8. Every SM_FX_* name used anywhere is forged by fxforge, and fxforge writes the EffectBank resources
//    (bug: effects were packed but never played, because the engine looks them up via Content/Assets/Effects/*.lsf).
{
  const fx = require(path.join(ROOT, 'tools', 'fxforge.js'));
  const known = new Set(fx.EFFECTS.concat(fx.COMPOSITES).map((e) => e[0]));
  const used = new Set();
  const scan = (dir) => {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      const p = path.join(dir, e.name);
      if (e.isDirectory()) scan(p);
      else if (/\.(txt|lua|js|lsx)$/.test(e.name) && e.name !== 'fxforge.js') {
        for (const m of fs.readFileSync(p, 'utf8').matchAll(/SM_FX_\w+/g)) used.add(m[0]);
      }
    }
  };
  scan(path.join(ROOT, 'src'));
  scan(path.join(ROOT, 'tools'));
  const problems = [...used].filter((n) => !known.has(n)).map((n) => `${n} is not in fxforge EFFECTS`);
  if (!/EffectBank/.test(fs.readFileSync(path.join(ROOT, 'tools', 'fxforge.js'), 'utf8'))) problems.push('fxforge does not write EffectBank resources');
  check('shadow effects exist and are registered', problems);
}

// 9. Status materials exist: ours (tools/matforge.js) or vanilla FX bank (a wrong GUID silently shows nothing).
{
  const mat = require(path.join(ROOT, 'tools', 'matforge.js'));
  const ours = new Set(mat.MATERIALS.map((m) => mat.id(m[0])));
  const bank = fs.readFileSync('C:/Users/Daniil/DOS2-ref/Mats/rs3_fx_materials.lsx', 'utf8');
  check('status materials exist', Object.entries(entries)
    .filter(([, e]) => e.fields.Material && !ours.has(e.fields.Material) && !bank.includes(`value="${e.fields.Material}"`))
    .map(([n, e]) => `${n}: unknown material ${e.fields.Material}`));
}

// 10. Gear sets: every piece is class armour, every bonus has its status (SetBonuses.lua applies SMSET_* by name),
//     and class gear never asks for Intelligence/Strength/Finesse (bug: the Monarch could not wear his own gear).
{
  const problems = [];
  for (const s of require(path.join(ROOT, 'tools', 'gengear.js')).SETS) {
    for (const p of s.pieces) if (!entries[p] || entries[p].type !== 'Armor') problems.push(`${s.key}: ${p} is not class armour`);
    // one status per count of pieces (SetBonuses.lua keeps only the current one): every count from the first bonus
    // has a wearer status, every count from the first shadow bonus a shadow one; the look and the flame show no icon
    const tiers = Object.keys(s.bonus).map(Number).sort((a, b) => a - b);
    const shadowFrom = tiers.find((n) => s.bonus[n].shadow || s.bonus[n].onHit);
    for (let c = tiers[0]; c <= s.pieces.length; c++) {
      if (!entries[`SMSET_${s.key}_${c}`]) problems.push(`no status SMSET_${s.key}_${c}`);
      if (shadowFrom && c >= shadowFrom && !entries[`SMSET_${s.key}_${c}_S`]) problems.push(`no status SMSET_${s.key}_${c}_S`);
    }
    for (const n of tiers) if (!s.bonus[n].shadow && !s.bonus[n].onHit && n < (shadowFrom || 99) && entries[`SMSET_${s.key}_${n}_S`]) problems.push(`extra SMSET_${s.key}_${n}_S`);
    for (const x of ['LOOK', 'FULL']) {
      const e = entries[`SMSET_${s.key}_${x}`];
      if (e && e.fields.Icon) problems.push(`SMSET_${s.key}_${x} shows an icon (one set icon only)`);
    }
  }
  for (const [n, e] of Object.entries(entries)) {
    if (/^(WPN|ARM)_SM_/.test(n) && e.fields.Requirements !== 'Constitution 0') problems.push(`${n}: Requirements ${e.fields.Requirements}`);
  }
  check('gear sets and requirements', problems);
}

// 11. Worn armour looks like something on every race (bug: Rogue/Shadowblade templates have no per-race visuals in
//     Shared – the tier-3 set showed a bare lizard). Rings, amulets and belts have no body visuals.
{
  const rt = ['shared_merged', 'origins_merged'].map((f) => fs.readFileSync(`C:/Users/Daniil/DOS2-ref/RT/${f}.lsx`, 'utf8'));
  const visuals = fs.readFileSync(path.join(DATA, 'ItemProgressionVisuals.txt'), 'utf8');
  const problems = [];
  for (const [, id, guid] of visuals.matchAll(/new itemgroup "([^"]+)"[\s\S]*?add rootgroup "([^"]+)"/g)) {
    const e = entries[id];
    if (!e || e.type !== 'Armor' || /_(Rings|Amulets|Belts)$/.test(e.using || '')) continue;
    let best = 0;
    for (const x of rt) {
      const i = x.indexOf(`value="${guid}"`);
      if (i < 0) continue;
      const block = x.slice(x.lastIndexOf('<node id="GameObjects">', i), x.indexOf('<node id="GameObjects">', i + 1));
      const n = [...block.matchAll(/<node id="VisualResources">([\s\S]*?)<\/node>/g)].filter((m) => /value="[^"]+"/.test(m[1])).length;
      best = Math.max(best, n);
    }
    if (best < 8) problems.push(`${id}: root template ${guid} has ${best} race visuals`);
  }
  check('armour has visuals for every race', problems);
}

// 12. Generated DSH artifacts must not lag behind their sources: .dsh/bundle comes from .dsh/agents,
//     .dsh/skills is a mirror of .claude/skills (a stale copy means a session runs old rules).
{
  const { spawnSync } = require('child_process');
  const problems = [];
  for (const [label, tool] of [['dsh-агенты', 'tools/dshagents.js'], ['dsh-навыки', 'tools/dshskills.js']]) {
    const run = spawnSync(process.execPath, [path.join(ROOT, tool), 'check'], { cwd: ROOT, encoding: 'utf8' });
    if (run.status === 0) continue;
    const text = `${run.stdout || ''}${run.stderr || ''}`.trim().split(/\r?\n/).filter(Boolean).slice(-2).join(' ');
    problems.push(`${label}: ${text || (run.error && run.error.message) || 'check failed'}`);
  }
  check('DSH roles and skills are in sync', problems);
}

// User decision (2026-10-17): no long dashes anywhere in the mod's texts – only "–" or "-".
{
  const problems = [];
  const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
  const root = path.resolve(__dirname, '..');
  for (const f of [...walk(path.join(root, 'src')), ...walk(path.join(root, 'tools')).filter((x) => !/lslib|se-updater|fonts/.test(x)), ...walk(path.join(root, 'nexus'))]) {
    if (!/\.(js|json|lua|txt|lsx|md|bbcode)$/.test(f)) continue;
    if (fs.readFileSync(f, 'utf8').includes('—')) problems.push(path.relative(root, f) + ' has a long dash');
  }
  check('no long dashes in texts', problems);
}

console.log(failed ? `\n${failed} check(s) failed` : '\nall checks passed');
process.exit(failed ? 1 : 0);
