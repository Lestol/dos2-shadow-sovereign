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
  dusk: [0.2, 0.04, 0.4],     // (was 0.16 0.05 0.28: read as brown dust on bright ground)
  crimson: [0.85, 0.05, 0.08], // «Алый рыцарь» set aura
  ink: [0.7, 0.4, 0.12],       // Oddo: dark brown ink (1.0/0.62/0.18 read as gold 2026-10-18; 0.8/0.58/0.25 was not seen)
  holy: [1.0, 0.92, 0.6],      // the Dusk Watch lantern: harsh white-gold
  venom: [0.3, 0.9, 0.08],     // «Король роя» set aura  // near-black violet: smoke textures are brownish, a dark tint turns them into shadow smoke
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
  ['SM_FX_Fortified', 'RS3_FX_GP_Status_Fortified_01', 'deep', ['OverlayMaterial']], // stone overlay made people brown statues
  ['SM_FX_Devotion', 'RS3_FX_GP_Status_VampiricHunger_01', 'blood', ['Billboard']],  // its billboard was a magenta blob over the head
  // Status auras on the body (the elite flames without their body overlay, which repainted the whole figure):
  ['SM_FX_ShatteredAura', 'RS3_FX_GP_Status_Marked_01', 'crimson'],  // red shell (dark flames could not be seen)
  ['SM_FX_DevotionAura', 'RS3_FX_GP_Status_DeathResist_01', 'blood'],  // «Вечная преданность» (vampiric hunger: a blob or nothing)  // «Расколотая броня» (Cursed was invisible)
  ['SM_FX_ArmorAura', 'RS3_FX_GP_Status_Marked_01', 'ghost'],  // «Теневая броня»: a pale glowing shell (the Marked overlay takes the tint)
  ['SM_FX_CommandAura', 'RS3_FX_GP_Status_Marked_01', 'void'],
  ['SM_FX_InkAura', 'RS3_FX_GP_Status_Marked_01', 'ink'],  // Oddo and his «Сноска»: a sepia shell  // «Приказ: В атаку!» (the DeathWish overlay did not show)
  ['SM_FX_Domain', 'RS3_FX_GP_Status_DeathResist_01', 'void'],
  // Full gear set auras (SMSET_<KEY>_FULL): the elite shadows' dark flames in each set's colour, without their body
  // overlay (it painted the whole hero one flat colour).
  ['SM_FX_SetDusk', 'RS3_FX_Char_ElementalDevil_Shadow_A_01', 'deep', ['OverlayMaterial']],
  ['SM_FX_SetCrimson', 'RS3_FX_Char_ElementalDevil_Shadow_A_01', 'crimson', ['OverlayMaterial']],
  ['SM_FX_SetSwarm', 'RS3_FX_Char_ElementalDevil_Shadow_A_01', 'venom', ['OverlayMaterial']],
  ['SM_FX_SetSovereign', 'RS3_FX_Char_ElementalDevil_Shadow_A_01', 'void', ['OverlayMaterial']],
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

// Our own effects, assembled from parts of several vanilla ones: [name, [[vanilla source, palette, start offset (s),
// component types to drop], ...]]. Each part's components keep their timing, shifted by the offset; the effect lasts
// until the last part ends. Palette 'keep' leaves a part's own colours (the shadow cloud is already dark).
const COMPOSITES = [
  // Shared by every class skill (they point at the vanilla voodoo prepare/cast effects, swapped to these names):
  // a dark haze gathers at the feet while aiming (keeps the vanilla intro/loop/outro phases)...
  ['SM_FX_Prepare_Root', [
    ['RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Root_01', 'deep', 0],
  ], { keepPhases: true, loop: true }],
  // ...and bursts into black smoke with a shadow pulse on the cast.
  ['SM_FX_Cast_Root', [
    ['RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Root_01', 'void', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.05],
  ]],
  // Generic hit of most target skills (also the shadows' own skills): curse, shadow pulse, a puff of black smoke.
  ['SM_FX_Impact', [
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0, ['Sound']],  // (the curse impact threw brown debris: coloured texture)
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.05],
  ]],
  // Shadows called, sent back or recalled (and the merchant's call): like «Пленение тени», without the green threads.
  ['SM_FX_Arise', [
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0.1, ['OverlayMaterial', 'Decal']],
  ]],
  // «Раскол брони»: two void strikes and a shadow pulse.
  ['SM_FX_Shatter', [
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0, ['Sound', 'CameraShake']],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0.2, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.2],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.25],
  ]],
  // «Теневой перенос»: both ends of the swap burst out of a void splash in smoke.
  ['SM_FX_Swap', [
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0.05, ['Sound']],
  ]],
  // «Царство теней»: a vortex of shadow spreads around the caster.
  ['SM_FX_Realm', [
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0.2, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.1],
  ]],
  // «Пробуждение войска»: the rift opens, the vortex and the void splash answer it.
  ['SM_FX_Awaken', [
    ['RS3_FX_Environment_Portal_02', 'keep', 0, ['Sound']],
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0.2],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0.5, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.4],
  ]],
  // «Теневой взрыв»: a void explosion around the caster.
  ['SM_FX_Burst', [
    ['RS3_FX_GP_Combat_Hit_Void_01_Large', 'keep', 0],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.05],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.1],
  ]],
  // «Жажда убийства»: an oppressive wave rolls out in darkness.
  ['SM_FX_Dread', [
    ['RS3_FX_Skills_Soul_Cast_Shout_Root_02', 'void', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.1],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_02', 'void', 0.15, ['Sound', 'CameraShake']],
  ]],
  // «Теневая завеса»: darkness pours out twice.
  ['SM_FX_Veil', [
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_02', 'void', 0.1, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.3],
  ]],
  // «Покров тени», «Теневой рывок»: the caster melts into shadow smoke.
  ['SM_FX_Fade', [
    ['RS3_FX_Skills_Void_Netherswap_Disappear_Overlay_01', 'void', 0, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_SubEffects_VoidDecal_01', 'void', 0, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
  ]],
  // «Пленение тени»: the corpse sinks into dark smoke, a void splash bursts out of the ground, souls rise.
  ['SM_FX_Rise', [
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0.1, ['Sound']],
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0.35, ['OverlayMaterial', 'Decal']],
  ]],
  // A shadow takes shape (army summon one by one, recall, return): played ON the shadow – souls swirl up around it,
  // its body materialises out of the void over a dark stain. No ground smoke and no kraken splash: ten of those flooded
  // the screen; a bare stain + overlay was too faint ("shadows appear without an effect").
  ['SM_FX_Emerge', [
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0, ['OverlayMaterial', 'Decal', 'Sound']],
    ['RS3_FX_GP_ScriptedEvent_DW_ArenaVoidwoken_Appear_Overlay_01', 'void', 0, ['Sound']],
    ['RS3_FX_SubEffects_VoidDecal_01', 'void', 0, ['Sound']],
  ]],
  // «Теневое войско»: a rift opens beside the caster and spills shadow smoke (the user likes this portal – keep it).
  ['SM_FX_Gate', [
    ['RS3_FX_Environment_Portal_02', 'keep', 0, ['Sound']],
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0.1],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.5],
  ]],
  // «Теневые когти»: three rending strikes of shadow on the target (single bursts last 0.1 s and read as nothing).
  // Warrior weapon impacts came out red-orange: their textures are coloured, the tint cannot change them.
  ['SM_FX_Claws', [
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0, ['Sound', 'CameraShake']],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0.22, ['Sound', 'CameraShake']],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0.44, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.44],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.5],
  ]],
  // «Казнь Повелителя»: a reaping blade, a void strike, the victim bursts into shadow (the recoloured corpse
  // explosion was hardly visible).
  ['SM_FX_Reap', [
    ['RS3_FX_Skills_Soul_LivingEdge_Impact_01', 'void', 0],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0.1, ['Sound']],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0.15, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.25],
  ]],
  // ---- Second pass (2026-10-14): own look for every remaining skill. ----
  // «Возвращение»: a void ring flashes around the Monarch and souls rise (each shadow arrives with SM_FX_Emerge).
  ['SM_FX_Recall', [
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0.1, ['OverlayMaterial', 'Decal']],
  ]],
  // «Вернуться в тень»: smoke and a dark stain at the feet, the void swallows (each shadow dissolves with SM_FX_Emerge).
  ['SM_FX_Dismiss', [
    ['RS3_FX_Skills_Void_Netherswap_Disappear_Overlay_01', 'void', 0, ['Sound']],
    ['RS3_FX_SubEffects_VoidDecal_01', 'void', 0, ['Sound']],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Burrow_VoidSplashDissappear_01', 'void', 0.05, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
  ]],
  // «Приказ: В атаку!»: a war cry of shadow – the void bursts at the Monarch's feet. (Supernova's core stayed pink-white.)
  ['SM_FX_Command', [
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0],
    ['RS3_FX_Skills_Soul_Cast_Shout_Root_02', 'void', 0],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_02', 'void', 0.05, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.05],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.1],
  ]],
  // «Жертва тени» (on the shadow): it bursts into the void, pale sparks fly to its master.
  ['SM_FX_Sacrifice', [
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Burrow_VoidSplashDissappear_01', 'void', 0, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Skills_Soul_Impact_ReplenishSource_01', 'ghost', 0.1],
  ]],
  // «Теневое восстановление»: a dark shout, souls rise around the allies.
  ['SM_FX_Restore', [
    ['RS3_FX_Skills_Soul_Cast_Shout_Root_02', 'void', 0],
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0],
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0.1, ['OverlayMaterial', 'Decal']],
  ]],
  // «Приказ войску»: a short sign – a small void puff over a dark stain.
  ['SM_FX_Order', [
    ['RS3_FX_Skills_Void_Cast_Attack_Stance_Root_01', 'void', 0, ['Sound']],
    ['RS3_FX_SubEffects_VoidDecal_01', 'void', 0, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
  ]],
  // «Зов теневого торговца»: a circle of shadow at the feet (the merchant himself rises with SM_FX_Rise).
  ['SM_FX_Call', [
    ['RS3_FX_SubEffects_VoidDecal_01', 'void', 0, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0.1, ['OverlayMaterial', 'Decal']],
  ]],
  // «Сокрушающая длань»: the dark hand clenches – two crushing void strikes and a burst of the void beneath.
  // (The soul impact came out cyan-white: its textures are coloured.)
  ['SM_FX_Grip', [
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Burrow_VoidSplashDissappear_01', 'void', 0, ['Sound']],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0, ['Sound', 'CameraShake']],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0.15, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.15],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_02', 'void', 0.2, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.2],
  ]],
  // «Незримая длань»: an unseen blow from above – the void bursts out under the target, a dark stain stays.
  ['SM_FX_Slam', [
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_01', 'void', 0, ['Sound']],
    ['RS3_FX_Char_Creatures_Head_Kraken_A_Spawn_VoidSplashEmerge_02', 'void', 0, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_SubEffects_VoidDecal_01', 'void', 0, ['Sound']],
  ]],
  // «Отбрасывание»: a ring of dark force bursts out of the target. (Supernova and the large void hit came out red.)
  ['SM_FX_Repel', [
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
  ]],
  // «Теневой рывок» (where it hits): a void slash tears the shadow open.
  ['SM_FX_RushHit', [
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
  ]],
  // «Метка Повелителя»: a burning sign flares on the victim.
  ['SM_FX_Mark', [
    ['RS3_FX_Skills_Divine_BlindingRadiance_Impact_01', 'blood', 0, ['Decal']],  // the decal read as blood splatter
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'void', 0, ['Sound']],
  ]],
  // «Теневая броня»: a shadow ward closes around the bodies.
  ['SM_FX_Armor', [
    ['RS3_FX_GP_Status_DeathResist_01', 'void', 0],
    ['RS3_FX_Skills_Soul_Cast_Shout_Root_02', 'deep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
  ]],
  // «Вечная преданность»: a soul shout binds the shadows to their master.
  ['SM_FX_Bond', [
    ['RS3_FX_Skills_Soul_Cast_Shout_Root_01', 'void', 0],
    ['RS3_FX_Skills_Soul_Cast_Ghosts_Root_01', 'void', 0.1, ['OverlayMaterial', 'Decal']],
    ['RS3_FX_GP_Status_VampiricHunger_01', 'blood', 0.1],
  ]],
  // «Теневой обвал» (ultimate): a vortex of darkness crashes down and tears the ground open.
  ['SM_FX_Collapse', [
    ['RS3_FX_Skills_Earth_Cast_Shout_Earthquake_Root_01', 'void', 0, ['Decal']],  // its decals left a flat beige plane
    ['RS3_FX_GP_Combat_Hit_Void_01_Large', 'keep', 0.1],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.2],
  ]],
  // «Затмение» (ultimate): a black sun swallows the light, night pours over the field.
  ['SM_FX_Eclipse', [
    ['RS3_FX_Skills_Divine_BlindingRadiance_Cast_Root_01', 'dusk', 0],
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'void', 0.1],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'deep', 0.3],
  ]],
  // Sir Kael Orven (quest «Осколки Даэрона»): his own skills in crimson, the colour of the Crimson Knight.
  ['SM_FX_KaelPrepare', [
    ['RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Root_01', 'crimson', 0],
  ], { keepPhases: true, loop: true }],
  ['SM_FX_KaelCast', [
    ['RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Root_01', 'crimson', 0],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.05],
  ]],
  // «Алый удар»: two crimson strikes.
  ['SM_FX_KaelStrike', [
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'crimson', 0, ['Sound', 'CameraShake']],
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'crimson', 0.2, ['Sound']],
    ['RS3_FX_GP_Impacts_Weapon_Shadow_01', 'keep', 0.2],
  ]],
  // Oddo the Chronicler (act 1): his skills in sepia ink.
  // Brother Korvin's lantern: a white-gold glow in his left hand while it burns.
  ['SM_FX_LanternHand', [
    ['RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Hand_01', 'holy', 0],
  ], { keepPhases: true, loop: true }],
  ['SM_FX_OddoPrepare', [
    ['RS3_FX_Skills_Voodoo_Prepare_Voodoo_Purple_Root_01', 'ink', 0],
  ], { keepPhases: true, loop: true }],
  ['SM_FX_OddoCast', [
    ['RS3_FX_Skills_Voodoo_Cast_Aoe_Voodoo_Purple_Root_01', 'ink', 0],
  ]],
  ['SM_FX_OddoStrike', [
    ['RS3_FX_GP_Impacts_Void_Dagger_01', 'ink', 0, ['Sound']],
    ['RS3_FX_Environment_Spooke_ShadowCloud', 'ink', 0.1],
  ]],
  // «Знамя Иссара» / «Ни шагу назад»: a crimson wave around the knight.
  ['SM_FX_KaelShout', [
    ['RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void', 'crimson', 0],
    ['RS3_FX_Skills_Soul_Cast_Shout_Root_02', 'crimson', 0.1],
  ]],
];

// One effect from parts: components are re-timed by the part's offset, put on their own tracks, given fresh ids;
// dependencies are merged. The first part supplies the rest of the file (inputs, header).
function compose(name, parts, opts = {}) {
  const crypto = require('crypto');
  const uuid = (s) => { const h = crypto.createHash('md5').update(s).digest('hex'); return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`; };
  const comps = [];
  const deps = new Set();
  let track = 0;
  let duration = 0;
  parts.forEach(({ xml, offset }, pi) => {
    for (const m of xml.matchAll(/<node id="DependentResource">\s*<attribute id="Object" type="22" value="([^"]+)" \/>/g)) deps.add(m[1]);
    const partDuration = +((xml.match(/<node id="Effect">\s*<attribute id="Duration" type="6" value="([^"]+)"/) || [])[1] || 0);
    duration = Math.max(duration, partDuration + offset);
    let maxTrack = 0;
    for (const m of xml.matchAll(/^(\t+)<node id="EffectComponent">[\s\S]*?^\1<\/node>\r?\n/gm)) {
      let c = m[0];
      const cut = c.indexOf('<children>');
      let head = cut < 0 ? c : c.slice(0, cut);
      const tail = cut < 0 ? '' : c.slice(cut);
      head = head.replace(/(id="(?:StartTime|EndTime)" type="6" value=")([^"]+)(")/g, (x, a, v, b) => a + +(+v + offset).toFixed(4) + b);
      head = head.replace(/(id="Track" type="5" value=")(\d+)(")/, (x, a, v, b) => { maxTrack = Math.max(maxTrack, +v); return a + (+v + track) + b; });
      head = head.replace(/(id="ID" type="31" value=")([^"]+)(")/, (x, a, v, b) => a + uuid(`${name}:${pi}:${v}`) + b);
      comps.push(head + tail);
    }
    track += maxTrack + 1;
  });
  let out = parts[0].xml.replace(/\r\n/g, '\n');
  // Replace the children of a node found by its id, matching the closing tag by indentation (inner nodes are deeper).
  const replaceChildren = (xml, nodeId, inner) => {
    const m = new RegExp(`^(\\t*)<node id="${nodeId}">\\n`, 'm').exec(xml);
    if (!m) throw new Error(`${name}: no ${nodeId}`);
    const ind = m[1];
    const open = xml.indexOf(`${ind}\t<children>\n`, m.index);
    const close = xml.indexOf(`\n${ind}\t</children>\n`, open);
    return xml.slice(0, open) + `${ind}\t<children>\n${inner}` + xml.slice(close + 1);
  };
  out = out.replace(/(<node id="Effect">\s*<attribute id="Duration" type="6" value=")[^"]+(")/, `$1${+duration.toFixed(4)}$2`);
  out = replaceChildren(out, 'EffectComponents', comps.map((c) => c.replace(/\r\n/g, '\n')).join(''));
  out = replaceChildren(out, 'Dependencies', [...deps].map((d) => `\t\t\t\t<node id="DependentResource">\n\t\t\t\t\t<attribute id="Object" type="22" value="${d}" />\n\t\t\t\t</node>\n`).join(''));
  // One phase that plays once: a part's own phases may loop forever (the shadow cloud is an ambient effect).
  if (!opts.keepPhases && /<node id="Phases">/.test(out)) {
    out = replaceChildren(out, 'Phases', `\t\t\t\t\t\t<node id="Phase">\n\t\t\t\t\t\t\t<attribute id="Duration" type="6" value="${+duration.toFixed(4)}" />\n` +
      `\t\t\t\t\t\t\t<attribute id="PlayCount" type="4" value="1" />\n\t\t\t\t\t\t</node>\n`);
  }
  return out;
}

// Effects made in the Divinity Engine 2 Effect Editor: src/Effects/Editor/<name>.lsfx (compiled there, Build menu) next to
// its editable source <name>.lsefx. They go into the pak unchanged and get the same EffectBank resource as forged ones.
const EDITOR_DIR = path.resolve(__dirname, '..', 'src', 'Effects', 'Editor');
const EDITOR_EFFECTS = fs.existsSync(EDITOR_DIR)
  ? fs.readdirSync(EDITOR_DIR).filter((n) => n.endsWith('.lsfx')).map((n) => [n.slice(0, -5), '@file:' + path.join(EDITOR_DIR, n), 'keep'])
  : [];

// Dev preview: FX_PREVIEW=vanillaA,vanillaB node tools/build.js forges them unchanged as SM_FX_P_<n> (see tools/fxpreview.ps1).
const PREVIEW = (process.env.FX_PREVIEW || '').split(',').filter(Boolean).map((s, i) => ['SM_FX_P_' + i, s.split('@')[0], s.split('@')[1] || 'keep']);  // src[@palette]

module.exports = function forge(stage, modFolder) {
  const outDir = path.join(stage, 'Public', modFolder, 'Assets', 'Effects', 'Effects_Banks');
  const tmp = path.join(stage, '_fxtmp');
  fs.mkdirSync(outDir, { recursive: true });
  fs.mkdirSync(tmp, { recursive: true });
  const loops = vanillaLooping();
  const data = [];
  // Particles can attach another effect by name ("Attached Fx"); those are forged too, as SM_FX_Sub_*, in the parent's palette.
  // A composite may replace a plain recolour of the same name (stats keep pointing at it through the vanilla swap).
  const compNames = new Set(COMPOSITES.map((c) => c[0]));
  const queue = EFFECTS.filter((e) => !compNames.has(e[0])).concat(PREVIEW, EDITOR_EFFECTS).map((e) => [...e])
    .concat(COMPOSITES.map(([name, parts, opts]) => [name, null, null, null, parts, opts || {}]));
  const forged = new Set(queue.map((e) => e[0]));
  // Components always dropped from some parts (visual bugs in game): the shadow cloud's big camera-facing Billboard showed
  // a hard-edged square ("a quarter without the effect"); the void ring's rising rock (Model) showed as a dark block
  // at the feet (without its Billboard the ring turned brown).
  const ALWAYS_STRIP = {
    RS3_FX_Environment_Spooke_ShadowCloud: ['Billboard'],
    RS3_FX_Skills_Earth_Cast_Aoe_Divine_Root_01_Void: ['Model', 'Decal'],  // keep its Billboard (the violet glow); the
    // decal left brown cracks
    RS3_FX_Skills_Voodoo_Curse_Impact_01: ['Decal'],  // dark-red splatter on the ground (generic hit of many skills)
  };
  const part = (src, palette, strip) => {
    // The shadow cloud's particles have a brown texture: tinted they still read as brown dust on bright ground. Every
    // use of it gets the violet smoke burst of the soul shout instead (same timing offset in the composite).
    if (src === 'RS3_FX_Environment_Spooke_ShadowCloud') { src = 'RS3_FX_Skills_Soul_Cast_Shout_Root_02'; palette = 'deep'; strip = ['Sound']; }
    if (ALWAYS_STRIP[src]) strip = (strip || []).concat(ALWAYS_STRIP[src]);
    if (src.startsWith('@file:')) {  // editor-made effect: as compiled, no recolour
      const out = path.join(tmp, path.basename(src) + '.lsx');
      divine('-a', 'convert-resource', '-s', src.slice(6), '-d', out);
      return fs.readFileSync(out, 'utf8');
    }
    let xml = recolour(stripComponents(toXml(findVanilla(src), src), strip), palette);
    for (const [from, to] of Object.entries(MATERIAL_SWAP)) xml = xml.split(from).join(to);
    return xml.replace(/(value="Attached Fx" \/>(?:(?!<node id="Property">)[\s\S])*?<attribute id="Value" type="22" value=")(RS3_FX_[^"]+)(")/g, (m, a, sub, b) => {
      const subName = 'SM_FX_Sub_' + sub.replace(/^RS3_FX_(SubEffects_)?/, '');
      if (!forged.has(subName)) { forged.add(subName); queue.push([subName, sub, palette]); }
      return a + subName + b;
    });
  };
  while (queue.length) {
    const [name, src, palette, strip, parts, opts] = queue.shift();
    const xml = parts ? compose(name, parts.map(([s, p, offset, st, scale]) => ({ xml: part(s, p, st), offset: offset || 0, scale })), opts) : part(src, palette, strip);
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
      `\t\t\t\t\t<attribute id="Looping" type="19" value="${loops[src] || (opts && opts.loop) || name.startsWith('SM_FX_P_') ? 'True' : 'False'}" />\n` +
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
module.exports.COMPOSITES = COMPOSITES;
