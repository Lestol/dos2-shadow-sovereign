// Generates src/Public/Stats/Generated/Data/Status_CONSUME.txt and Potion.txt from one table.
//   node tools/genstatus.js
const fs = require('fs');
const path = require('path');
const DATA = path.resolve(__dirname, '..', 'src', 'Public', 'Stats', 'Generated', 'Data');

// Our materials (tools/matforge.js); vanilla Necrofire/Ghost looked like lava / mint ghosts, not shadows.
const MAT = require('./matforge.js').id;
const SKIN = MAT('SM_Mat_ShadowSkin');
const SMOKE = MAT('SM_Mat_ShadowSmoke');

// id, name, description, icon, color, potion boosts, extra status fields
const STATUSES = [
  // Shadows
  ['SM_SHADOW', 'Тень Повелителя', 'Солдат новой Безмолвной рати. Помнит, как сражался, но не силу живого тела: удар тени слабее, чем был при жизни.', 'Skill_Summoning_ShadowInfusion', 'Purple',
    { PoisonResistance: 50, DamageBoost: -15, ArmorBoost: 10, MagicArmorBoost: 10 }, { MaterialType: 'Replacement', Material: SKIN, MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'Yes', MaterialApplyNormalMap: 'No' }],
  ['SM_SHADOW_ELITE', 'Элитная тень', 'Тень, пленённая из могучего врага: её воля не до конца растворилась во тьме.', 'Skill_Summoning_ShadowInfusion', 'Purple',
    { PoisonResistance: 50, DamageBoost: 25, VitalityBoost: 25, ArmorBoost: 25, MagicArmorBoost: 25 }, { StatusEffect: 'RS3_FX_Char_ElementalDevil_Shadow_A_01:Dummy_BodyFX', MaterialType: 'Overlay', Material: SMOKE, MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'Yes', MaterialApplyNormalMap: 'No' }],
  ['SMT_WARRIOR', 'Теневой воин', 'Тень человека. Раскалывает броню ударами оружия.', 'Skill_Warrior_CripplingBlow', 'Purple',
    { ArmorBoost: 40, MagicArmorBoost: 10 }, { Skills: 'Target_SMS_Cleave' }],
  ['SMT_HUNTER', 'Теневой охотник', 'Тень эльфа. Стреляет тёмными стрелами издалека.', 'Skill_Ranger_PiercingShot', 'Purple',
    { AccuracyBoost: 10, ArmorBoost: 15, MagicArmorBoost: 15 }, { Skills: 'Target_SMS_Arrow' }],
  ['SMT_GUARDIAN', 'Теневой страж', 'Тень гнома. Крепкий, укрывает союзников бронёй.', 'Skill_Warrior_Taunt', 'Purple',
    { VitalityBoost: 30, ArmorBoost: 60, MagicArmorBoost: 25 }, { Skills: 'Shout_SMS_Bulwark;Target_SMS_Cleave' }],
  ['SMT_WARLOCK', 'Теневой чернокнижник', 'Тень ящера. Проклятиями разъедает броню врагов.', 'Skill_Rogue_CorruptedBlade', 'Purple',
    { DamageBoost: 10, ArmorBoost: 5, MagicArmorBoost: 45 }, { Skills: 'Target_SMS_Corrode' }],
  ['SMT_NECRO', 'Теневой некромант', 'Тень нежити. Исцеляет союзников и Повелителя.', 'Skill_Water_Restoration', 'Purple',
    { ArmorBoost: 5, MagicArmorBoost: 50 }, { Skills: 'Target_SMS_Mend' }],
  ['SMT_SPAWN', 'Теневое отродье Пустоты', 'Тень порождения Пустоты. Пожирает врагов и пьёт их жизнь.', 'Skill_BonePile_DevourCorpse', 'Purple',
    { LifeSteal: 25, ArmorBoost: 25, MagicArmorBoost: 25 }, { Skills: 'Target_SMS_Devour' }],
  ['SMT_BEAST', 'Теневой зверь', 'Тень зверя. Быстр и бросается на жертву.', 'Skill_Polymorph_BullRush', 'Purple',
    { Movement: 150, ArmorBoost: 25, MagicArmorBoost: 10 }, { Skills: 'Rush_SMS_Pounce' }],
  ['SMT_KNIGHT', 'Теневой рыцарь', 'Тень неведомого создания. Бьётся в первых рядах.', 'Skill_Warrior_CripplingBlow', 'Purple',
    { ArmorBoost: 30, MagicArmorBoost: 20, DamageBoost: 10 }, { Skills: 'Target_SMS_Cleave' }],
  ['SM_MERCHANT', 'Теневой торговец', 'Тень, что торгует для Повелителя добытым во тьме.', 'Skill_Summoning_ShadowInfusion', 'Purple',
    {}, { StatusEffect: 'RS3_FX_Char_ElementalDevil_Shadow_A_01:Dummy_BodyFX', MaterialType: 'Replacement', Material: SKIN, MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'Yes', MaterialApplyNormalMap: 'No' }],
  // Monarch
  ['SM_MONARCH', 'Повелитель Теней', 'Повелитель теневого войска: на поле до 10 теней одновременно (уровень Призывания + бонусы комплектов, минимум одна).', 'Skill_Summoning_ShadowInfusion', 'Purple',
    { MaxSummons: 9 }, {}],
  // Buffs / debuffs
  ['SM_SHATTERED', 'Расколотая броня', 'Доспехи треснули под ударом тьмы – так же, как Семеро раскололи тень Первого Повелителя.', 'statIcons_Fortified', 'Red',
    { ArmorBoost: -20, PhysicalResistance: -20 }, { StatusEffect: 'SM_FX_ShatteredAura:Dummy_BodyFX' }],
  ['SM_MARKED', 'Метка Повелителя', 'Жертва, которую выбрало войско.', 'Skill_Rogue_GagOrder', 'Red',
    { PhysicalResistance: -20, DodgeBoost: -10 }, { StatusEffect: 'RS3_FX_GP_Status_Marked_01:Dummy_BodyFX' }],
  ['SM_COMMAND', 'Приказ: «В атаку!»', 'Приказ Повелителя гонит тени вперёд.', 'Skill_Warrior_Inspire', 'Green',
    { DamageBoost: 15, Movement: 200 }, { StatusEffect: 'SM_FX_CommandAura:Dummy_BodyFX' }],
  ['SM_ORDER_DEFEND', 'Войско: защита', 'Тени держатся рядом и бьют только тех, кто подошёл к Повелителю.', 'Skill_Warrior_Taunt', 'Green',
    {}, {}],
  ['SM_ORDER_HOLD', 'Войско: держать позицию', 'Тени не сходят с места и бьют только тех, кого достают.', 'Skill_Ranger_TacticalRetreat', 'Green',
    {}, {}],
  ['SM_HOLD', 'Держать позицию', 'Приказ Повелителя: не сходить с места.', 'Skill_Ranger_TacticalRetreat', 'Green',
    { Movement: -10000 }, {}],
  ['SM_ECLIPSE', 'Затмение', 'Тьма укрывает своих. Семеро принесли свет, от которого тени не отбрасывают теней. Это – ответ.', 'Skill_Air_Skillcrafting_SmokeCover', 'Green',
    { DamageBoost: 20, DodgeBoost: 15 }, { StatusEffect: 'SM_FX_SetSovereign:Dummy_BodyFX' }],  // flames only: the full shadow overlay hid the hero's gear
  ['SM_AWAKENED', 'Пробуждение', 'Войско пробуждено: тени бьют без устали.', 'Skill_Summoning_Supercharge', 'Green',
    { DamageBoost: 50, APRecovery: 2 }, { StatusEffect: 'RS3_FX_Char_ElementalDevil_Shadow_A_01:Dummy_BodyFX' }],
  ['SM_MONARCH_DOMAIN', 'Царство теней', 'Вокруг Повелителя сгущается его царство – такой же была тьма, в которой шла Безмолвная рать: тени и союзники бьют сильнее.', 'Skill_Summoning_PowerInfusion', 'Green',
    { DamageBoost: 20 }, { StatusEffect: 'RS3_FX_GP_Status_DeathResist_01:Dummy_BodyFX' }],
  ['SM_SHADOW_ARMOR', 'Теневая броня', 'Тьма ложится на тело плотной бронёй.', 'Skill_Warrior_DeflectiveBarrier', 'Green',
    { ArmorBoost: 30, PhysicalResistance: 15 }, { StatusEffect: 'SM_FX_ArmorAura:Dummy_BodyFX' }],
  ['SM_DEVOTION', 'Вечная преданность', 'Каждый удар возвращает частицу жизни – тени отдают её тому, за кем идут.', 'Skill_Summoning_SoulMate', 'Green',
    { LifeSteal: 25 }, { StatusEffect: 'SM_FX_DevotionAura:Dummy_BodyFX' }],
];
// Sir Kael Orven (quest reward): the only crimson shadow, with his own skills; his banner and oath in crimson too.
const CRIMSON = MAT('SM_Mat_CrimsonSkin');
STATUSES.push(
  ['SM_KAEL', 'Сир Каэл Орвен', 'Алый рыцарь, командир стражи Иссара. Единственная тень, которую можно вернуть к памяти.', 'Skill_Warrior_CripplingBlow', 'Red',
    { PoisonResistance: 50, DamageBoost: 25, VitalityBoost: 25, ArmorBoost: 60, MagicArmorBoost: 30 },
    { Skills: 'Target_SMS_KaelStrike', StatusEffect: 'SM_FX_ShatteredAura:Dummy_BodyFX',
      MaterialType: 'Replacement', Material: CRIMSON, MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'Yes', MaterialApplyNormalMap: 'No' }],
  ['SM_KAEL_BANNER', 'Знамя Иссара', 'Под алым знаменем павшего королевства.', 'Skill_Warrior_Inspire', 'Green',
    { DamageBoost: 15, ArmorBoost: 20 }, { StatusEffect: 'SM_FX_ShatteredAura:Dummy_BodyFX' }],
  ['SM_KAEL_OATH', 'Ни шагу назад', 'Клятва рыцаря: ни шагу назад.', 'Skill_Warrior_Taunt', 'Green',
    { ArmorBoost: 50, PhysicalResistance: 20 }, { StatusEffect: 'SM_FX_ShatteredAura:Dummy_BodyFX' }],
  // How much of himself Kael has got back (shards 2/3/4 handed over; ShadowQuest.lua SM.KaelStage). Shown on him only.
  ['SM_KAEL_MEMORY_1', 'Память Каэла: 1 из 3', 'Алый рыцарь почти ничего не помнит. Найдите следующий осколок памяти Даэрона – и он вспомнит своё имя.', 'Skill_Warrior_CripplingBlow', 'Red', {}, {}],
  ['SM_KAEL_MEMORY_2', 'Память Каэла: 2 из 3', 'Каэл вспомнил имя и Иссар. Последний осколок вернёт ему всё остальное.', 'Skill_Warrior_CripplingBlow', 'Red', {}, {}],
  ['SM_KAEL_MEMORY_3', 'Память Каэла: 3 из 3', 'Каэл помнит всё: Раскол, Илну и последний приказ.', 'Skill_Warrior_CripplingBlow', 'Red', {}, {}],
);
// Act 1 (src/Lore/act1.js): Oddo the Chronicler – ink-stained shadow with his own skills; his footnote on enemies;
// brother Korvin's lantern (it holds while his physical armour holds – break the armour, the lantern bursts).
const INK = MAT('SM_Mat_InkSkin');
STATUSES.push(
  ['SM_ODDO', 'Оддо, летописец рати', 'Летописец Безмолвной рати: записывает подвиги войска.', 'Skill_Water_Restoration', 'Purple',
    { PoisonResistance: 50, DamageBoost: 10, VitalityBoost: 15, ArmorBoost: 30, MagicArmorBoost: 40 },
    { Skills: 'Target_SMS_OddoFootnote;Target_SMS_OddoRewrite', StatusEffect: 'SM_FX_InkAura:Dummy_BodyFX',
      MaterialType: 'Replacement', Material: INK, MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'Yes', MaterialApplyNormalMap: 'No' }],
  ['SM_ODDO_LOOK', 'Облик «Летописец»', 'Чернила и старая бумага.', 'Skill_Water_Restoration', 'Purple', {},
    { MaterialType: 'Overlay', Material: MAT('SM_Mat_SetInk'), MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'No', MaterialApplyNormalMap: 'No' }],
  ['SM_FOOTNOTE', 'Сноска', 'Вписан в хронику мелким шрифтом.', 'Skill_Rogue_CorruptedBlade', 'Red',
    { AccuracyBoost: -15, DamageBoost: -10 }, { StatusEffect: 'SM_FX_InkAura:Dummy_BodyFX' }],
  ['SM_LANTERN', 'Фонарь дозора', 'Фонарь Сумеречного дозора: в такие орден Семерых сажал пойманные тени. Он каждый ход втягивает одну тень войска (не больше двух сразу). Расколите броню Корвина – фонарь вспыхнет, вернёт её и обожжёт тени и наследника рядом; на каждом ходу Корвина луч фонаря бьёт по наследнику; до следующего хода Корвина он вспыхивает лишь раз. На третий раз он лопнет.', 'Skill_Warrior_Inspire', 'Red',
    { ArmorBoost: 60, VitalityBoost: 100 }, { StatusEffect: 'RS3_FX_GP_Status_Blessed_01:Dummy_BodyFX;SM_FX_LanternHand:Dummy_L_HandFX' }],
  // Korvin's two magisters (Act1.lua StartFight): a real threat to the army, not two extra corpses
  ['SM_WATCH_ZEAL', 'Рвение дозора', 'Магистр стоит за фонарь Корвина как за святыню и бьётся без оглядки.', 'Skill_Warrior_Inspire', 'Red',
    { DamageBoost: 30, VitalityBoost: 60, ArmorBoost: 30, Initiative: 2 }, { Skills: 'Target_EnemyCripplingBlow;Shout_EnemyWhirlwind;Projectile_EnemyFireball' }],
);
// Act 2 (src/Lore/act2.js, Act2.lua): the Brood Mother of the Devourer's Nest; the gift of the burned nest (no icon,
// listed in «Наследие»).
STATUSES.push(
  ['SM_BROOD', 'Матка гнезда', 'Последняя дочь Ксар-Вохта, Короля роя. Каждый ход из яиц вылупляется личинка, а Матка хлещет хвостом тени рядом, кусает слабейшую тень и бьёт наследника хвостом или кислотой; павшие тени она пожирает и затягивает раны.', 'Skill_Rogue_CorruptedBlade', 'Red',
    { VitalityBoost: 260, ArmorBoost: 80, MagicArmorBoost: 60, DamageBoost: 40, PhysicalResistance: 20 },
    { Skills: 'Target_InsectCripplingBlow;ProjectileStrike_InsectHailStrike' }],
  // her chitin shell (Act2.lua Shell): after heavy losses in a round, until her next turn
  ['SM_BROOD_SHELL', 'Хитиновый панцирь', 'Матка свернулась в хитин: до её следующего хода удары соскальзывают с панциря.', 'Skill_Warrior_Taunt', 'Red',
    { PhysicalResistance: 60, FireResistance: 60, WaterResistance: 60, EarthResistance: 60, AirResistance: 60 }, {}],
  // the eggs survive a stray blast: they must live to hatch (Act2.lua SpawnNest)
  ['SM_NEST_EGG', 'Скорлупа гнезда', 'Толстая хитиновая скорлупа. Яйцо трудно разбить, пока личинка внутри не созрела.', 'Skill_Rogue_CorruptedBlade', 'Red',
    { VitalityBoost: 200, ArmorBoost: 100, MagicArmorBoost: 100, PhysicalResistance: 30, FireResistance: 50, WaterResistance: 50, EarthResistance: 50, AirResistance: 50 }, {}],
  // a larva of the Mother (Act2.lua Hatch): it lives to its turn and eats
  ['SM_BROODLING', 'Личинка гнезда', 'Голодная личинка Матки. Зарывается в песок и выныривает у трупов, чтобы их сожрать.', 'Skill_BonePile_DevourCorpse', 'Red',
    { VitalityBoost: 80, DamageBoost: 30, ArmorBoost: 40, MagicArmorBoost: 40 }, {}],
);
{ const g = require('../src/Lore/lore.js').ACT2.GIFT; STATUSES.push(['SM_NEST_BURN', g[0], g[2], '', 'Purple', g[4], {}]); }
// Ranks of shadows (Ranks.lua): veterans and named shadows.
STATUSES.push(
  ['SM_RANK_VETERAN', 'Ветеран', 'Тень пережила много боёв. Оддо уже завёл на неё отдельную страницу.', 'statIcons_Fortified', 'Green', { DamageBoost: 10, VitalityBoost: 10 }, {}],
  ['SM_RANK_NAMED', 'Именная тень', 'Тень вспомнила имя из прошлой жизни. Пока имя записано, тень не исчезнет.', 'Skill_Warrior_Inspire', 'Green', { DamageBoost: 20, VitalityBoost: 20, Initiative: 2 }, {}],
);
// Quest «Осколки Даэрона» (src/Lore/lore.js SHARDS): a permanent gift on the Sovereign for each returned shard.
for (const s of require('../src/Lore/lore.js').SHARDS) {
  // No icon: the gift works but is not shown at the portrait – the one visible icon is SM_LEGACY (Legacy.lua).
  STATUSES.push([`SM_SHARD_${s.n}`, s.reward[0], s.reward[2], '', 'Purple', s.reward[4], {}]);
}
// Torn pages of the Code (act1.js PAGES): gifts without icons, listed in «Наследие» like the shards.
for (const p of require('../src/Lore/lore.js').ACT1.PAGES) {
  if (p.gift) STATUSES.push([`SM_PAGE_${p.n}`, p.gift[0], p.gift[2], '', 'Purple', p.gift[4], {}]);
}
// «Наследие Первого Повелителя»: the single visible icon for all the heir's permanent gifts; Legacy.lua rewrites its
// description with the list of what has been gathered.
STATUSES.push(['SM_LEGACY', 'Наследие Первого Повелителя', 'Дары Первого Повелителя, собранные по осколкам.', 'Skill_Summoning_ShadowInfusion', 'Purple', {}, {}]);

// Set bonuses (tools/gengear.js SETS): SMSET_<KEY>_<n> on the wearer, SMSET_<KEY>_<n>_S on each of his shadows,
// SMSET_<KEY>_<n>_AURA on enemies near the wearer (SetBonuses.lua refreshes it; AuraEnemies on a scripted status
// never fired, not even the vanilla BLINDING_RADIANCE).
// One visible status per set and per count of pieces (gengear.js SET_STATUSES: the boosts of every bonus reached,
// SetBonuses.lua keeps only the one for the current count – user note 2026-10-23, equal icons in a row).
for (const st of require('./gengear.js').SET_STATUSES) {
  STATUSES.push([st.id, st.name[0], st.desc[0], 'Skill_Summoning_ShadowInfusion', 'Green', st.boosts, {}]);
}
for (const s of require('./gengear.js').SETS) {
  for (const [n, b] of Object.entries(s.bonus)) {
    if (b.aura) STATUSES.push([`SMSET_${s.key}_${n}_AURA`, b.aura.name, b.aura.text, 'Skill_Summoning_ShadowInfusion', 'Red', b.aura.boosts, {}]);
  }
}

// Each set's look (SetBonuses.lua RefreshLook): an overlay material on the wearer's armour, no boosts. The look and the
// full-set flame have no icon (like the shard gifts): the set shows one icon, SMSET_<KEY>_<count> (user note 2026-10-23).
const LOOKS = {
  DUSK: ['SM_Mat_SetDusk', 'Броня окутана сумеречной дымкой.'],
  CRIMSON: ['SM_Mat_SetCrimson', 'Броня тлеет алым туманом.'],
  SWARM: ['SM_Mat_SetSwarm', 'Броня сочится ядовитой дымкой роя.'],
  SOVEREIGN: ['SM_Mat_SetSovereign', 'Броня обращается в теневую материю.'],
};
const AURAS = { DUSK: ['SM_FX_SetDusk', 'тёмное пламя'], CRIMSON: ['SM_FX_SetCrimson', 'багровое пламя'],
  SWARM: ['SM_FX_SetSwarm', 'ядовитое пламя'], SOVEREIGN: ['SM_FX_SetSovereign', 'пламя Тени'] };
for (const s of require('./gengear.js').SETS) {
  const look = LOOKS[s.key];
  if (!look) continue;
  const aura = AURAS[s.key];
  if (aura) STATUSES.push([`SMSET_${s.key}_FULL`, `Полный комплект «${s.name}»`, `Владельца полного комплекта окутывает ${aura[1]}.`,
    '', 'Green', {}, { StatusEffect: aura[0] + ':Dummy_BodyFX' }]);
  STATUSES.push([`SMSET_${s.key}_LOOK`, `Облик «${s.name}»`, look[1], '', 'Green', {},
    { MaterialType: 'Overlay', Material: MAT(look[0]), MaterialApplyBody: 'Yes', MaterialApplyArmor: 'Yes', MaterialApplyWeapon: 'No', MaterialApplyNormalMap: 'No' }]);
}

const GIFT_ACT_PART = 13;
let status = '';
let potion = '';
for (const [id, name, desc, icon, color, boosts, extra] of STATUSES) {
  const statsId = 'Stats_' + id;
  status += `new entry "${id}"\ntype "StatusData"\ndata "StatusType" "CONSUME"\ndata "ForGameMaster" "No"\ndata "InitiateCombat" "No"\n` +
    `data "DisplayName" "${id}_DisplayName"\ndata "DisplayNameRef" "${name}"\ndata "Description" "${id}_Description"\ndata "DescriptionRef" "${desc}"\n` +
    `data "Icon" "${icon}"\ndata "FormatColor" "${color}"\n` +
    Object.entries(extra).map(([k, v]) => `data "${k}" "${v}"\n`).join('') +
    `data "StatsId" "${statsId}"\ndata "StackId" "Stack_${id}"\n\n`;
  // Permanent attribute gifts (shards, pages): the game scales a potion's attribute boost with the hero's level above
  // its "Act part" (Act part 0: Memory +1 became +2 from level 14 – checked in game). Vanilla permanent potions use 13.
  // Set statuses too: «+1 Память» of a set must stay +1 at any level (test set_one_icon).
  const actPart = /^SM_(SHARD|PAGE)_/.test(id) || /^SMSET_[A-Z]+_[0-9]+(_S)?$/.test(id) ? GIFT_ACT_PART : 0;
  potion += `new entry "${statsId}"\ntype "Potion"\ndata "Act" "1"\ndata "Act part" "${actPart}"\n` +
    Object.entries(boosts).map(([k, v]) => `data "${k}" "${v}"\n`).join('') + '\n';
}
fs.writeFileSync(path.join(DATA, 'Status_CONSUME.txt'), status, 'utf8');
fs.writeFileSync(path.join(DATA, 'Potion.txt'), potion, 'utf8');
console.log(`statuses: ${STATUSES.length}`);
