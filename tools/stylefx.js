// Gives every Monarch/shadow skill the shadow-style visuals it is missing (idempotent; keeps hand-picked ones).
//   node tools/stylefx.js
const fs = require('fs');
const path = require('path');
const DATA = path.resolve(__dirname, '..', 'src', 'Public', 'Stats', 'Generated', 'Data');

const STYLE = {
  PrepareAnimationInit: 'skill_prepare_voodoo_01_start',
  PrepareAnimationLoop: 'skill_prepare_voodoo_01_loop',
  PrepareEffect: 'RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Root_01,KeepRot;RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Hand_01:Dummy_R_HandFX,Dummy_L_HandFX',
  CastEffect: 'RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Root_01:Dummy_Root;RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Hand_01:Dummy_CastFX',
  TargetEffect: 'RS3_FX_Skills_Voodoo_Curse_Impact_01:root:cast',
};
// Rushes keep their own run animations; melee keeps its swing.
const KEEP_ANIM = /^Rush_|_ShadowClaws$|_Cleave$|_Devour$/;

let changed = 0;
for (const f of fs.readdirSync(DATA).filter((f) => /^Skill_.*\.txt$/.test(f))) {
  const file = path.join(DATA, f);
  const blocks = fs.readFileSync(file, 'utf8').split(/\r?\n(?=new entry )/);
  const out = blocks.map((b) => {
    const name = (b.match(/^new entry "([^"]+)"/) || [])[1];
    if (!name || !/_SMS?_/.test(name) || /^using /m.test(b)) return b;
    const isTarget = /data "SkillType" "(Target|Rush)"/.test(b);
    const add = [];
    for (const [k, v] of Object.entries(STYLE)) {
      if (new RegExp(`data "${k}" "`).test(b)) continue;
      if (k.startsWith('PrepareAnimation') && KEEP_ANIM.test(name)) continue;
      if (k === 'TargetEffect' && !isTarget) continue;
      add.push(`data "${k}" "${v}"`);
    }
    if (!add.length) return b;
    changed++;
    return b.trimEnd() + '\n' + add.join('\n') + '\n';
  });
  fs.writeFileSync(file, out.join('\n').replace(/\n{3,}/g, '\n\n'), 'utf8');
}
console.log(`stylefx: ${changed} skills updated`);
