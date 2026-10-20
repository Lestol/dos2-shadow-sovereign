// Shadow Sovereign materials: clones vanilla FX materials with new parameters (colours) into a MaterialBank of the mod.
//   require('./matforge.js')(stageDir, modFolder)   (called by build.js)
//   require('./matforge.js').id('SM_Mat_ShadowSkin') -> deterministic GUID (genstatus uses it for statuses)
// Each material: name, vanilla source GUID, { ParameterName: value } (setting a parameter also enables it).
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { execFileSync } = require('child_process');

const DIVINE = path.resolve(__dirname, 'lslib', 'Packed', 'Tools', 'Divine.exe');
const BANK = 'C:/Users/Daniil/DOS2-ref/Mats/rs3_fx_materials.lsx';

const MATERIALS = [
  // Sir Kael Orven (Replacement): the shadow shell with a crimson cube map – the only shadow in crimson.
  ['SM_Mat_CrimsonSkin', '2579fca6-ef03-45c5-ba41-1d978f234fdb', { CubeMap: '0.95 0.04 0.07', SecondaryCubeMapBrightness: 3 }],
  // Oddo the Chronicler (Replacement): the shadow shell with a sepia-ink cube map.
  ['SM_Mat_InkSkin', '2579fca6-ef03-45c5-ba41-1d978f234fdb', { CubeMap: '0.32 0.19 0.07', SecondaryCubeMapBrightness: 2 }],  // dark brown ink (was amber 0.75 0.52 0.22: read as gold, user 2026-10-18)
  // Every shadow (Replacement): the Void_01 shell with a violet cube map -> black silhouette with violet sheen.
  ['SM_Mat_ShadowSkin', '2579fca6-ef03-45c5-ba41-1d978f234fdb', { CubeMap: '0.35 0.08 0.9', SecondaryCubeMapBrightness: 3 }],
  // Elite shadows (Overlay on top of the skin): drifting violet smoke (vanilla "Deathfog" fog skin, recoloured).
  ['SM_Mat_ShadowSmoke', 'cf65b4c2-fd56-4772-a8a5-7c62fe666d10', { Color01: '0.004 0 0.012', Color02: '0.12 0.02 0.35', ColorBorder: '0.45 0.1 1' }],
  // Gear set looks (Overlay, SMSET_<KEY>_LOOK): the elite shadows' drifting fog in each set's colour. Status overlays
  // only take on part of the armour (vanilla gold plate helmets/breastplates ignore them); the vanilla "Enraged" and
  // "Cursed" overlays and the Void_01 shell did not show at all. The full set adds a particle aura (SMSET_<KEY>_AURA_FX).
  ['SM_Mat_SetDusk', 'cf65b4c2-fd56-4772-a8a5-7c62fe666d10', { Color01: '0.003 0 0.008', Color02: '0.08 0.015 0.22', ColorBorder: '0.35 0.08 0.8' }],
  ['SM_Mat_SetCrimson', 'cf65b4c2-fd56-4772-a8a5-7c62fe666d10', { Color01: '0.006 0 0.001', Color02: '0.18 0.005 0.025', ColorBorder: '0.9 0.06 0.1' }],
  // Oddo the Chronicler (Overlay): sepia ink haze with an amber rim.
  ['SM_Mat_SetInk', 'cf65b4c2-fd56-4772-a8a5-7c62fe666d10', { Color01: '0.004 0.002 0.001', Color02: '0.08 0.045 0.015', ColorBorder: '0.55 0.32 0.1' }],
  ['SM_Mat_SetSwarm', 'cf65b4c2-fd56-4772-a8a5-7c62fe666d10', { Color01: '0.001 0.003 0', Color02: '0.02 0.09 0.01', ColorBorder: '0.3 0.75 0.05' }],
  ['SM_Mat_SetSovereign', 'cf65b4c2-fd56-4772-a8a5-7c62fe666d10', { Color01: '0 0 0', Color02: '0.015 0 0.04', ColorBorder: '0.7 0.25 1' }],
];

const id = (name) => {
  const h = crypto.createHash('md5').update('SMMAT:' + name).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`;
};

let bankXml = null;
function vanillaResource(guid) {
  bankXml = bankXml || fs.readFileSync(BANK, 'utf8');
  const at = bankXml.indexOf(`<attribute id="ID" type="22" value="${guid}" />`);
  if (at < 0) throw new Error('material not found: ' + guid);
  const start = bankXml.lastIndexOf('<node id="Resource">', at);
  const end = bankXml.indexOf('\n\t\t\t\t</node>', at) + '\n\t\t\t\t</node>'.length;
  return bankXml.slice(start, end);
}

function clone(name, src, params) {
  let r = vanillaResource(src)
    .replace(/(<attribute id="ID" type="22" value=")[^"]+(")/, `$1${id(name)}$2`)
    .replace(/(<attribute id="MaterialName" type="22" value=")[^"]+(")/, `$1${name}$2`);
  const left = new Set(Object.keys(params));
  r = r.replace(/<node id="(\w+Parameters)">([\s\S]*?)<\/node>/g, (m, kind, body) => {
    const p = (body.match(/ParameterName" type="22" value="([^"]+)"/) || [])[1];
    if (!(p in params)) return m;
    left.delete(p);
    body = body.replace(/(id="Enabled" type="19" value=")\w+/, '$1True')
      .replace(/(<attribute id="Value" type="\d+" value=")[^"]*/, `$1${params[p]}`);
    return `<node id="${kind}">${body}</node>`;
  });
  if (left.size) throw new Error(`${name}: no parameter ${[...left].join(', ')}`);
  return r;
}

module.exports = function forge(stage, modFolder) {
  const dir = path.join(stage, 'Public', modFolder, 'Content', 'Assets', 'Materials', '[PAK]_SM_Materials');
  const tmp = path.join(stage, '_mattmp');
  fs.mkdirSync(dir, { recursive: true });
  fs.mkdirSync(tmp, { recursive: true });
  for (const [name, src, params] of MATERIALS) {
    const xml = `<?xml version="1.0" encoding="utf-8"?>\n<save>\n\t<version major="3" minor="5" revision="0" build="9" lslib_meta="v1,bswap_guids" />\n` +
      `\t<region id="MaterialBank">\n\t\t<node id="MaterialBank">\n\t\t\t<children>\n\t\t\t\t${clone(name, src, params)}\n\t\t\t</children>\n\t\t</node>\n\t</region>\n</save>\n`;
    const lsx = path.join(tmp, name + '.lsx');
    fs.writeFileSync(lsx, xml, 'utf8');
    execFileSync(DIVINE, ['-g', 'dos2de', '-a', 'convert-resource', '-s', lsx, '-d', path.join(dir, id(name) + '.lsf')], { stdio: 'pipe' });
  }
  fs.rmSync(tmp, { recursive: true, force: true });
  return MATERIALS.map((m) => m[0]);
};
module.exports.MATERIALS = MATERIALS;
module.exports.id = id;
