// Own 3D weapon models: src/Models/<Name>/<Name>.GR2 (made by tools/meshforge.js) + <Name>_basecolor.png.
// For each model it writes into the stage:
//   Public/<mod>/Assets/Items/Weapons/<Name>.GR2, Assets/Textures/Weapons/<Name>_{basecolor,normal,physical,mask}.dds
//   Content/Assets/Items/[PAK]_SM_Weapons/_merged.lsf: TextureBank (4), MaterialBank (clone of the vanilla weapon
//   material with our textures), VisualBank (clone of the vanilla visual with our GR2)
// and returns root templates (clone of the vanilla item template with our visual) for build.js to add.
// gengear.js points the item's rootgroup at MODELS[name].template.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { execFileSync } = require('child_process');

const DIVINE = path.resolve(__dirname, 'lslib', 'Packed', 'Tools', 'Divine.exe');
const SRC = path.resolve(__dirname, '..', 'src', 'Models');
const VANILLA_BANK = 'C:/Users/Daniil/DOS2-ref/vis/dwarves.lsx';  // Shared.pak Content/Assets/Items/Weapons/[PAK]_WPN_Dwarves

const uuid = (s) => { const h = crypto.createHash('md5').update('SMMODEL:' + s).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`; };

// name -> the vanilla visual, material and root template it is modelled on, and the item it dresses.
const MODELS = {
  SM_DuskBlade: { visual: '857bc6f8-0950-42c1-9bea-c047da383ff0', material: '31de37f5-0012-4d37-9d55-84c9fa01d125',
    template: '3e9b9eb5-b6c6-4f9b-9bd2-de84fec24a09', item: 'WPN_SM_DuskBlade',
    enabled: false },  // the GR2 does not render yet (MODLOG 2026-10-15): the item keeps its vanilla look
};
for (const [name, m] of Object.entries(MODELS)) m.ourTemplate = uuid('template:' + name);

function resource(bank, id) {
  const at = bank.indexOf(`<attribute id="ID" type="22" value="${id}" />`);
  if (at < 0) throw new Error('vanilla resource not found: ' + id);
  const start = bank.lastIndexOf('<node id="Resource">', at);
  const end = bank.indexOf('\n\t\t\t\t</node>', at) + '\n\t\t\t\t</node>'.length;
  return bank.slice(start, end);
}
const setAttr = (n, id, v) => {
  const re = new RegExp(`(<attribute id="${id}" type="\\d+") value="[^"]*"`);
  if (!re.test(n)) throw new Error('no attribute ' + id);
  return n.replace(re, `$1 value="${v}"`);
};

function pngToRgba(file) {
  // Decode with System.Drawing (no PNG decoder in node): raw BGRA bytes -> RGBA.
  const raw = file + '.raw';
  execFileSync('powershell', ['-NoProfile', '-Command',
    `Add-Type -AssemblyName System.Drawing; $b=[Drawing.Bitmap]::FromFile('${file}'); ` +
    `$d=$b.LockBits((New-Object Drawing.Rectangle 0,0,$b.Width,$b.Height),'ReadOnly','Format32bppArgb'); ` +
    `$a=New-Object byte[] ($d.Stride*$b.Height); [Runtime.InteropServices.Marshal]::Copy($d.Scan0,$a,0,$a.Length); ` +
    `$b.UnlockBits($d); [IO.File]::WriteAllBytes('${raw}',$a); "$($b.Width) $($b.Height)"`], { stdio: 'pipe' });
  const size = execFileSync('powershell', ['-NoProfile', '-Command',
    `Add-Type -AssemblyName System.Drawing; $b=[Drawing.Bitmap]::FromFile('${file}'); "$($b.Width) $($b.Height)"`]).toString().trim().split(' ').map(Number);
  const bgra = fs.readFileSync(raw); fs.rmSync(raw);
  const rgba = Buffer.alloc(bgra.length);
  for (let i = 0; i < bgra.length; i += 4) { rgba[i] = bgra[i + 2]; rgba[i + 1] = bgra[i + 1]; rgba[i + 2] = bgra[i]; rgba[i + 3] = bgra[i + 3]; }
  return { w: size[0], h: size[1], rgba };
}
const solid = (w, h, c) => { const b = Buffer.alloc(w * h * 4); for (let i = 0; i < w * h; i++) b.set(c, i * 4); return b; };

module.exports = function forge(stage, modFolder) {
  const { encodeDDS } = require('./iconforge.js');
  const bank = fs.readFileSync(VANILLA_BANK, 'utf8');
  const pub = path.join(stage, 'Public', modFolder);
  const textures = [], materials = [], visuals = [], templates = [];
  for (const [name, m] of Object.entries(MODELS)) {
    const dir = path.join(SRC, name);
    const gr2Rel = `Public/${modFolder}/Assets/Items/Weapons/${name}.GR2`;
    fs.mkdirSync(path.join(pub, 'Assets', 'Items', 'Weapons'), { recursive: true });
    fs.copyFileSync(path.join(dir, name + '.GR2'), path.join(stage, gr2Rel));
    // Textures: our base colour; flat normal; mid metal/rough physical map; empty cloth mask.
    const tex = {};
    const base = pngToRgba(path.join(dir, name + '_basecolor.png'));
    const maps = {
      basecolor: [base.w, base.h, base.rgba, true],
      normalmap: [4, 4, solid(4, 4, [128, 128, 255, 128]), false],
      physicalmap: [4, 4, solid(4, 4, [150, 120, 255, 255]), false],
      MSKcloth: [4, 4, solid(4, 4, [0, 0, 0, 0]), false],
    };
    fs.mkdirSync(path.join(pub, 'Assets', 'Textures', 'Weapons'), { recursive: true });
    for (const [param, [w, h, px, srgb]] of Object.entries(maps)) {
      const rel = `Public/${modFolder}/Assets/Textures/Weapons/${name}_${param}.dds`;
      fs.writeFileSync(path.join(stage, rel), encodeDDS(w, h, px));
      const id = uuid(`tex:${name}:${param}`);
      tex[param] = id;
      textures.push(`\t\t\t\t<node id="Resource">\n\t\t\t\t\t<attribute id="ID" type="22" value="${id}" />\n\t\t\t\t\t<attribute id="Localized" type="19" value="False" />\n` +
        `\t\t\t\t\t<attribute id="Name" type="23" value="${name}_${param}" />\n\t\t\t\t\t<attribute id="SRGB" type="19" value="${srgb ? 'True' : 'False'}" />\n` +
        `\t\t\t\t\t<attribute id="SourceFile" type="30" value="${rel}" />\n\t\t\t\t\t<attribute id="Streaming" type="19" value="True" />\n` +
        `\t\t\t\t\t<attribute id="Template" type="22" value="${name}_${param}" />\n\t\t\t\t\t<attribute id="Type" type="4" value="0" />\n\t\t\t\t</node>`);
    }
    // Material: the vanilla weapon material with our four textures.
    const matId = uuid('mat:' + name);
    let mat = resource(bank, m.material);
    mat = setAttr(mat, 'ID', matId).replace(/(<attribute id="MaterialName" type="22") value="[^"]*"/, `$1 value="${name}_PBR"`);
    mat = mat.replace(/<node id="Texture2DParameters">([\s\S]*?)<\/node>/g, (all, body) => {
      const p = (body.match(/ParameterName" type="22" value="([^"]+)"/) || [])[1];
      return tex[p] ? all.replace(/(<attribute id="ID" type="22") value="[^"]*"/, `$1 value="${tex[p]}"`) : all;
    });
    for (const p of Object.keys(maps)) if (!mat.includes(tex[p])) throw new Error(`${name}: material has no ${p}`);
    materials.push(mat);
    // Visual: the vanilla visual with our GR2 (one-bone skeleton "Dummy_<name>" from meshforge) and material.
    const visId = uuid('vis:' + name);
    let vis = resource(bank, m.visual);
    vis = setAttr(vis, 'ID', visId);
    vis = setAttr(vis, 'Name', name);
    vis = setAttr(vis, 'SourceFile', gr2Rel);
    vis = setAttr(vis, 'Template', `${gr2Rel}.Dummy_${name}.0`);  // skeleton "Dummy_<name>", like vanilla weapons
    vis = vis.replace(/(<attribute id="MaterialID" type="22") value="[^"]*"/g, `$1 value="${matId}"`)
      .replace(/(<attribute id="ObjectID" type="22") value="[^"]*"/g, `$1 value="${name}.${name}.0"`);
    visuals.push(vis);
    m.visualId = visId;
  }
  const lsx = `<?xml version="1.0" encoding="utf-8"?>
<save>
	<version major="3" minor="6" revision="0" build="0" lslib_meta="v1,bswap_guids" />
	<region id="MaterialBank">
		<node id="MaterialBank">
			<children>
${materials.join('\n')}
			</children>
		</node>
	</region>
	<region id="TextureBank">
		<node id="TextureBank">
			<children>
${textures.join('\n')}
			</children>
		</node>
	</region>
	<region id="VisualBank">
		<node id="VisualBank">
			<children>
${visuals.join('\n')}
			</children>
		</node>
	</region>
</save>
`;
  const resDir = path.join(pub, 'Content', 'Assets', 'Items', '[PAK]_SM_Weapons');
  fs.mkdirSync(resDir, { recursive: true });
  const tmp = path.join(stage, '_weapons.lsx');
  fs.writeFileSync(tmp, lsx, 'utf8');
  execFileSync(DIVINE, ['-g', 'dos2de', '-a', 'convert-resource', '-s', tmp, '-d', path.join(resDir, '_merged.lsf')], { stdio: 'pipe' });
  fs.rmSync(tmp);
  return MODELS;
};
module.exports.MODELS = MODELS;
