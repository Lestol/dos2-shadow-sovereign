// Shadow Sovereign effects: recolours vanilla .lsfx effects into the Monarch palette and writes them into the stage.
//   require('./fxforge.js')(stageDir, modFolder)   (called by build.js)
// Each effect: [new name, vanilla source, palette]. Stats/statuses reference the new names.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const DIVINE = path.resolve(__dirname, 'lslib', 'Packed', 'Tools', 'Divine.exe');
const VANILLA = 'C:/Users/Daniil/DOS2-ref/fxv/Public/Shared/Assets/Effects';
const CACHE = 'C:/Users/Daniil/DOS2-ref/fx/cache';

// Glow colours (multiplied by the original brightness). Additive particles need light colours to show at all.
const PALETTES = {
  void: [0.55, 0.18, 1.0],   // main Monarch violet
  deep: [0.45, 0.1, 0.9],    // darker violet, for hands and auras (additive: too dark disappears)
  ghost: [0.72, 0.6, 1.0],   // pale spirits
  blood: [0.75, 0.08, 0.45], // magenta for debuffs
};

const EFFECTS = [
  ['SM_FX_Prepare_Root', 'RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Root_01', 'deep'],
  ['SM_FX_Prepare_Hand', 'RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Hand_01', 'void'],
  ['SM_FX_Cast_Root', 'RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Root_01', 'void'],
  ['SM_FX_Impact', 'RS3_FX_Skills_Voodoo_Curse_Impact_01', 'void'],
  ['SM_FX_Arise', 'RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', ['OverlayMaterial', 'Decal']], // green textures ignore tint
  ['SM_FX_Army', 'RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void'],
  ['SM_FX_Execute', 'RS3_FX_Skills_Soul_LivingEdge_Impact_01', 'void'],
  ['SM_FX_Absorb', 'RS3_FX_Skills_Soul_Impact_ReplenishSource_01', 'ghost'],
  ['SM_FX_Shout', 'RS3_FX_Skills_Soul_Cast_Shout_Root_02', 'void'],
  ['SM_FX_SoulImpact', 'RS3_FX_Skills_Soul_Cast_Soul_Impact_Root_01', 'void'],
  ['SM_FX_ShadowAura', 'RS3_FX_Char_ElementalDevil_Shadow_A_01', 'deep'],
  ['SM_FX_Shattered', 'RS3_FX_GP_Status_Cursed_01', 'blood'],
  ['SM_FX_Marked', 'RS3_FX_GP_Status_Marked_01', 'blood'],
  ['SM_FX_Command', 'RS3_FX_GP_Status_DeathWish_01', 'void'],
  ['SM_FX_Fortified', 'RS3_FX_GP_Status_Fortified_01', 'deep'],
  ['SM_FX_Devotion', 'RS3_FX_GP_Status_VampiricHunger_01', 'blood'],
  ['SM_FX_Domain', 'RS3_FX_GP_Status_DeathResist_01', 'void'],
];

// Overlay materials whose texture has its own (non-violet) colour -> replacement material (GUID swap, incl. dependencies).
const MATERIAL_SWAP = {
  '30615386-2519-4b2e-ba3f-285adfa85506': '2579fca6-ef03-45c5-ba41-1d978f234fdb', // VoidWoken (greenish sheen) -> Void_01
};

const divine =(...a) => execFileSync(DIVINE, ['-g', 'dos2de', ...a], { stdio: 'pipe' });

function findVanilla(name) {
  const banks = path.join(VANILLA, 'Effects_Banks');
  const stack = [banks];
  while (stack.length) {
    const d = stack.pop();
    for (const e of fs.readdirSync(d, { withFileTypes: true })) {
      const p = path.join(d, e.name);
      if (e.isDirectory()) stack.push(p);
      else if (e.name === name + '.lsfx') return p;
    }
  }
  throw new Error('vanilla effect not found: ' + name);
}

function toXml(lsfx, tag) {
  fs.mkdirSync(CACHE, { recursive: true });
  const out = path.join(CACHE, tag + '.lsx');
  if (!fs.existsSync(out)) divine('-a', 'convert-resource', '-s', lsfx, '-d', out);
  return fs.readFileSync(out, 'utf8');
}

// Drops whole components whose texture is coloured (tinting cannot fix them). Optional 4th EFFECTS column.
function stripComponents(xml, types) {
  if (!types) return xml;
  return xml.replace(/^(\t+)<node id="EffectComponent">[\s\S]*?^\1<\/node>\r?\n/gm,
    (m) => (types.includes((m.match(/id="Type" type="23" value="([^"]+)"/) || [])[1]) ? '' : m));
}

function recolour(xml, palette) {
  if (palette === 'keep') return xml;  // preview / parts that keep their own colours
  const [pr, pg, pb] = PALETTES[palette];
  const tint = (vals) => {
    const [r, g, b] = vals.slice(0, 3).map(Number);
    const lum = Math.max(r, g, b);
    const out = [pr * lum, pg * lum, pb * lum].map((v) => +v.toFixed(4));
    return out.concat(vals.slice(3)).join(' ');
  };
  // Keyframed colours (RGBA) and plain colour properties (RGB / RGBA).
  xml = xml.replace(/(<attribute id="Color" type="1[23]" value=")([^"]+)(")/g, (m, a, v, b) => a + tint(v.split(' ')) + b);
  xml = xml.replace(/(<attribute id="AttributeName" type="22" value="[^"]*Colou?r[^"]*" \/>(?:(?!<node id="Property">|<\/node>)[\s\S])*?<attribute id="Value" type="1[23]" value=")([^"]+)(")/g,
    (m, a, v, b) => a + tint(v.split(' ')) + b);
  return xml;
}

let looping = null;
function vanillaLooping() {
  if (looping) return looping;
  const xml = toXml(path.join(VANILLA, 'effectsData.lsb'), '_effectsData');
  looping = {};
  for (const m of xml.matchAll(/<node id="EffectData">([\s\S]*?)<\/node>/g)) {
    const key = (m[1].match(/id="MapKey" type="22" value="([^"]+)"/) || [])[1];
    const loop = (m[1].match(/id="Looping" type="19" value="([^"]+)"/) || [])[1];
    if (key) looping[key] = loop === 'True';
  }
  return looping;
}

// Dev preview: FX_PREVIEW=vanillaA,vanillaB node tools/build.js forges them unchanged as SM_FX_P_<n> (see tools/fxpreview.ps1).
const PREVIEW = (process.env.FX_PREVIEW || '').split(',').filter(Boolean).map((src, i) => ['SM_FX_P_' + i, src, 'keep']);

module.exports = function forge(stage, modFolder) {
  const outDir = path.join(stage, 'Public', modFolder, 'Assets', 'Effects', 'Effects_Banks');
  const tmp = path.join(stage, '_fxtmp');
  fs.mkdirSync(outDir, { recursive: true });
  fs.mkdirSync(tmp, { recursive: true });
  const loops = vanillaLooping();
  const data = [];
  // Particles can attach another effect by name ("Attached Fx"); those are forged too, as SM_FX_Sub_*, in the parent's palette.
  const queue = EFFECTS.concat(PREVIEW).map((e) => [...e]);
  const forged = new Set(queue.map((e) => e[0]));
  while (queue.length) {
    const [name, src, palette, strip] = queue.shift();
    let xml = recolour(stripComponents(toXml(findVanilla(src), src), strip), palette);
    for (const [from, to] of Object.entries(MATERIAL_SWAP)) xml = xml.split(from).join(to);
    xml = xml.replace(/(value="Attached Fx" \/>(?:(?!<node id="Property">)[\s\S])*?<attribute id="Value" type="22" value=")(RS3_FX_[^"]+)(")/g, (m, a, sub, b) => {
      const subName = 'SM_FX_Sub_' + sub.replace(/^RS3_FX_(SubEffects_)?/, '');
      if (!forged.has(subName)) { forged.add(subName); queue.push([subName, sub, palette]); }
      return a + subName + b;
    });
    const lsx = path.join(tmp, name + '.lsx');
    fs.writeFileSync(lsx, xml, 'utf8');
    divine('-a', 'convert-resource', '-s', lsx, '-d', path.join(outDir, name + '.lsfx'));
    // The engine finds effects through an EffectBank resource (one .lsf per effect), not by file name alone.
    const crypto = require('crypto');
    const h = crypto.createHash('md5').update('SMFX:' + name).digest('hex');
    const id = `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`;
    const deps = [...xml.matchAll(/<node id="DependentResource">\s*<attribute id="Object" type="22" value="([^"]+)" \/>/g)]
      .map((m) => `\t\t\t\t\t\t\t\t<node id="DependentResource">\n\t\t\t\t\t\t\t\t\t<attribute id="Object" type="22" value="${m[1]}" />\n\t\t\t\t\t\t\t\t</node>`);
    const res = `<?xml version="1.0" encoding="utf-8"?>\n<save>\n\t<version major="3" minor="1" revision="8" build="0" lslib_meta="v1,bswap_guids" />\n` +
      `\t<region id="EffectBank">\n\t\t<node id="EffectBank">\n\t\t\t<children>\n\t\t\t\t<node id="Resource">\n` +
      `\t\t\t\t\t<attribute id="ID" type="22" value="${id}" />\n\t\t\t\t\t<attribute id="Localized" type="19" value="False" />\n` +
      `\t\t\t\t\t<attribute id="EffectName" type="22" value="${name}" />\n\t\t\t\t\t<attribute id="Name" type="23" value="${name}" />\n` +
      `\t\t\t\t\t<attribute id="SourceFile" type="30" value="Public/${modFolder}/Assets/Effects/Effects_Banks/${name}.lsfx" />\n` +
      `\t\t\t\t\t<children>\n\t\t\t\t\t\t<node id="Dependencies">\n\t\t\t\t\t\t\t<children>\n${deps.join('\n')}\n\t\t\t\t\t\t\t</children>\n\t\t\t\t\t\t</node>\n\t\t\t\t\t</children>\n` +
      `\t\t\t\t</node>\n\t\t\t</children>\n\t\t</node>\n\t</region>\n</save>\n`;
    const resDir = path.join(stage, 'Public', modFolder, 'Content', 'Assets', 'Effects', '[PAK]_SM_Effects');
    fs.mkdirSync(resDir, { recursive: true });
    const resLsx = path.join(tmp, name + '.res.lsx');
    fs.writeFileSync(resLsx, res, 'utf8');
    divine('-a', 'convert-resource', '-s', resLsx, '-d', path.join(resDir, id + '.lsf'));
    const duration = (xml.match(/<node id="Effect">\s*<attribute id="Duration" type="6" value="([^"]+)"/) || [])[1] || '2';
    data.push(`\t\t\t\t<node id="EffectData">\n\t\t\t\t\t<attribute id="Duration" type="6" value="${duration}" />\n` +
      `\t\t\t\t\t<attribute id="Looping" type="19" value="${loops[src] || name.startsWith('SM_FX_P_') ? 'True' : 'False'}" />\n` +
      `\t\t\t\t\t<attribute id="MapKey" type="22" value="${name}" />\n\t\t\t\t</node>`);
  }
  const bank = `<?xml version="1.0" encoding="utf-8"?>\n<save>\n\t<version major="3" minor="6" revision="6" build="0" lslib_meta="v1,bswap_guids" />\n` +
    `\t<region id="Effect">\n\t\t<node id="root">\n\t\t\t<children>\n${data.join('\n')}\n\t\t\t</children>\n\t\t</node>\n\t</region>\n</save>\n`;
  const bankLsx = path.join(tmp, 'effectsData.lsx');
  fs.writeFileSync(bankLsx, bank, 'utf8');
  divine('-a', 'convert-resource', '-s', bankLsx, '-d', path.join(stage, 'Public', modFolder, 'Assets', 'Effects', 'effectsData.lsb'));
  fs.rmSync(tmp, { recursive: true, force: true });
  return [...forged];
};
module.exports.EFFECTS = EFFECTS;
