// Shadow Monarch effects: recolours vanilla .lsfx effects into the Monarch palette and writes them into the stage.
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
  deep: [0.32, 0.05, 0.62],  // darker, for hands and auras
  ghost: [0.72, 0.6, 1.0],   // pale spirits
  blood: [0.75, 0.08, 0.45], // magenta for debuffs
};

const EFFECTS = [
  ['SM_FX_Prepare_Root', 'RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Root_01', 'deep'],
  ['SM_FX_Prepare_Hand', 'RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Hand_01', 'void'],
  ['SM_FX_Cast_Root', 'RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Root_01', 'void'],
  ['SM_FX_Impact', 'RS3_FX_Skills_Voodoo_Curse_Impact_01', 'void'],
  ['SM_FX_Arise', 'RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'ghost'],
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

const divine = (...a) => execFileSync(DIVINE, ['-g', 'dos2de', ...a], { stdio: 'pipe' });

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

function recolour(xml, palette) {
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

module.exports = function forge(stage, modFolder) {
  const outDir = path.join(stage, 'Public', modFolder, 'Assets', 'Effects', 'Effects_Banks');
  const tmp = path.join(stage, '_fxtmp');
  fs.mkdirSync(outDir, { recursive: true });
  fs.mkdirSync(tmp, { recursive: true });
  const loops = vanillaLooping();
  const data = [];
  for (const [name, src, palette] of EFFECTS) {
    const xml = recolour(toXml(findVanilla(src), src), palette);
    const lsx = path.join(tmp, name + '.lsx');
    fs.writeFileSync(lsx, xml, 'utf8');
    divine('-a', 'convert-resource', '-s', lsx, '-d', path.join(outDir, name + '.lsfx'));
    const duration = (xml.match(/<node id="Effect">\s*<attribute id="Duration" type="6" value="([^"]+)"/) || [])[1] || '2';
    data.push(`\t\t\t\t<node id="EffectData">\n\t\t\t\t\t<attribute id="Duration" type="6" value="${duration}" />\n` +
      `\t\t\t\t\t<attribute id="Looping" type="19" value="${loops[src] ? 'True' : 'False'}" />\n` +
      `\t\t\t\t\t<attribute id="MapKey" type="22" value="${name}" />\n\t\t\t\t</node>`);
  }
  const bank = `<?xml version="1.0" encoding="utf-8"?>\n<save>\n\t<version major="3" minor="6" revision="6" build="0" lslib_meta="v1,bswap_guids" />\n` +
    `\t<region id="Effect">\n\t\t<node id="root">\n\t\t\t<children>\n${data.join('\n')}\n\t\t\t</children>\n\t\t</node>\n\t</region>\n</save>\n`;
  const bankLsx = path.join(tmp, 'effectsData.lsx');
  fs.writeFileSync(bankLsx, bank, 'utf8');
  divine('-a', 'convert-resource', '-s', bankLsx, '-d', path.join(stage, 'Public', modFolder, 'Assets', 'Effects', 'effectsData.lsb'));
  fs.rmSync(tmp, { recursive: true, force: true });
  return EFFECTS.map((e) => e[0]);
};
module.exports.EFFECTS = EFFECTS;
